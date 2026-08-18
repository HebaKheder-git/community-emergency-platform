import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../core/chat_notification_listener.dart'; // NEW
import '../../core/fcm_service.dart'; // NEW
import '../../repositories/auth_repository.dart';
import '../../repositories/profile_repository.dart';
import 'auth_state.dart';
import '../availability/availability_cubit.dart';

/// Drives SignUpScreen, OtpVerificationScreen (register flow), LoginScreen
/// and the "Log out" action in SettingsScreen.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    AuthRepository? repository,
    ProfileRepository? profileRepository,
    this.onSessionStarted, // NEW
    this.onSessionEnded, // NEW
  })  : _repository = repository ?? AuthRepository(),
        _profileRepository = profileRepository ?? ProfileRepository(),
        super(const AuthState());

  final AuthRepository _repository;
  final ProfileRepository _profileRepository;

  // NEW — lets main.dart hook other app-lifetime singletons (currently:
  // AvailabilityCubit) into login/logout without AuthCubit needing to know
  // those cubits exist. Same account-isolation bug class as
  // ChatNotificationListener.stop() already guards against below — see
  // AvailabilityCubit.reset()'s doc comment for the full story.
  final void Function()? onSessionStarted;
  final void Function()? onSessionEnded;

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final tempToken = await _repository.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
      );
      emit(state.copyWith(
        status: AuthStatus.registerAwaitingOtp,
        tempToken: tempToken,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessage: e.message,
        fieldErrors: e.fieldErrors,
      ));
    }
  }

  /// [tempToken] is passed in explicitly (from OtpVerificationScreen, which
  /// received it from SignUpScreen) rather than read off `state`, so this
  /// works even if OtpVerificationScreen owns a fresh AuthCubit instance.
  Future<void> verifyRegistrationOtp({
    required String code,
    required String tempToken,
  }) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      await _repository.verifyRegistrationCode(
        verificationCode: code,
        tempToken: tempToken,
      );

      // There is no "create profile" screen in this app, and a profile can
      // never be fully deleted — so every account gets an (empty) profile
      // the instant it's created here. Failure is non-fatal: ProfileCubit
      // .loadProfile() creates one on-demand later if this silently failed
      // (e.g. the user lost connection at exactly this moment).
      try {
        await _profileRepository.createProfile();
      } catch (_) {}

      emit(state.copyWith(status: AuthStatus.registerVerified));

      // NOTE: like login() below, this screen
      // navigate straight to HomeScreen  it
      // does skip a subsequent login, so we added the same  
      // `ChatNotificationListener.instance.start();` call at whatever
      // point after this that the user actually lands on HomeScreen.
      ChatNotificationListener.instance.start(); // NEW
      FcmService.instance.start(); // NEW
      onSessionStarted?.call(); // NEW — loads THIS account's availability, not a leftover one
    } on ApiException catch (e) {
      emit(state.copyWith(status: AuthStatus.failure, errorMessage: e.message));
    }
  }

  Future<void> resendOtp(String tempToken) async {
    try {
      await _repository.resendOtp(tempToken: tempToken);
      emit(state.copyWith(status: AuthStatus.otpResent));
    } on ApiException catch (e) {
      emit(state.copyWith(status: AuthStatus.failure, errorMessage: e.message));
    }
  }

  Future<void> login({required String email, required String password}) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      await _repository.login(email: email, password: password);

      // NEW — pull roles immediately so `isTrusted` gating (chat, SOS, etc.)
      // is correct right after login, instead of depending on some screen
      // remembering to call fetchMe() later. Non-fatal: login itself already
      // succeeded, so a failure here shouldn't block the user out of the app.
      var roles = const <String>[];
      var permissions = const <String>[];
      try {
        final me = await _repository.getMe();
        roles = me.roles;
        permissions = me.permissions;
      } catch (_) {
        // swallow — chat/SOS screens can call fetchMe() again to retry.
      }

      emit(state.copyWith(
          status: AuthStatus.loggedIn,
          roles: roles,
          permissions: permissions,
        ));

      // NEW — start listening for home-group chat messages right after
      // login, so a notification can fire even while the user is
      // browsing other tabs, not only while CommunityChatScreen itself is
      // open. Deliberately not awaited: it does its own network call
      // (listMyChats) and login() shouldn't be held up by it — screens
      // awaiting login() should still navigate away immediately.
      ChatNotificationListener.instance.start();
      FcmService.instance.start();
      onSessionStarted?.call(); // NEW — loads THIS account's availability, not a leftover one
      } on ApiException catch (e) {
        emit(state.copyWith(
          status: AuthStatus.failure,
          errorMessage: e.message,
          fieldErrors: e.fieldErrors,
        ));
    }
  }

  Future<void> logout() async {
    emit(state.copyWith(status: AuthStatus.loading));

    // CHANGED — stop (and unregister) FCM FIRST, while the auth token is
    // still valid. DELETE /fcm-tokens requires auth per Yosef's doc; if this
    // ran after _repository.logout() clears the token, it would 401 and the
    // backend would keep pushing to a token this device no longer holds.
    await FcmService.instance.stop();
    try {
      await _repository.logout();
    } on ApiException {
      // Local session is cleared regardless — see AuthRepository.logout.
    } finally {
      // NEW — stop listening so a different user logging in on this same
      // device afterwards can't receive notifications meant for this
      // account (and so we're not left subscribed to a channel we no
      // longer have a valid token for).
      ChatNotificationListener.instance.stop();
      onSessionEnded?.call();
      emit(const AuthState(status: AuthStatus.loggedOut));
    }
  }

  Future<void> fetchMe() async {
    final previousState = state; // CHANGED — fall back to this on a non-401 failure
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final me = await _repository.getMe();
      emit(state.copyWith(
        status: AuthStatus.profileLoaded,
        roles: me.roles,
        permissions: me.permissions,
      ));
    } on ApiException catch (e) {
      // CHANGED — only a confirmed 401 means the backend actually rejected
      // the token (expired/revoked). Everything else an ApiException can
      // carry here — no connection, timeout, 5xx — says nothing about
      // whether the token is still good, and was wrongly forcing a logout
      // while offline. Only emit `failure` (which main.dart reads as "log
      // out") for a real 401; otherwise restore the AuthState we had before
      // this call, i.e. keep using the session we already have.
      if (e.statusCode == 401) {
        emit(state.copyWith(status: AuthStatus.failure, errorMessage: e.message));
      } else {
        emit(previousState);
      }
    }
  }
}