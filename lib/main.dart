import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/token_storage.dart';
import 'core/chat_notification_listener.dart';
import 'core/onboarding_preferences.dart';
import 'cubits/auth/auth_cubit.dart';
import 'cubits/auth/auth_state.dart';
import 'cubits/trust_verification/trust_verification_cubit.dart';
import 'screens/sign_up_screen.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/onboarding_screen.dart';
import 'theme/app_theme.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/fcm_service.dart';
import 'cubits/theme/theme_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  runApp(const EmergencyAuthApp());
}

// CHANGED: StatelessWidget -> StatefulWidget so it can host a
// WidgetsBindingObserver (see _EmergencyAuthAppState below). The static
// cubit instances stay exactly as they were — they're app-wide singletons,
// unrelated to whether the widget itself is stateful.
class EmergencyAuthApp extends StatefulWidget {
  const EmergencyAuthApp({super.key});

  // Single shared instances for the whole app lifetime. Every screen that
  // reads AuthCubit or TrustVerificationCubit (Settings, Edit Profile, Home,
  // Notifications, Service Providers, VerificationPromptCard) now sees the
  // SAME state instead of each independently fetching, or reading a
  // never-provided cubit and crashing.
  static final TrustVerificationCubit trustVerificationCubit =
      TrustVerificationCubit();
  static final AuthCubit authCubit = AuthCubit();
  static final ThemeCubit themeCubit = ThemeCubit();

  @override
  State<EmergencyAuthApp> createState() => _EmergencyAuthAppState();
}

class _EmergencyAuthAppState extends State<EmergencyAuthApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // NEW — this is the actual fix for "verification status / roles don't
  // update until I fully close and reopen the app". AuthCubit and
  // TrustVerificationCubit only ever got fetched once, at cold start or at
  // login, and nothing refreshed them after that. Re-fetching here every
  // time the app comes back to the foreground means both cubits emit
  // fresh state, and — because every screen already reads them via the
  // SAME shared instances above — everything currently on screen
  // re-renders with the update automatically. No other file needs to
  // change for this part.
  //
  // Covers all three ways a session can start (cold-start restore, login,
  // registration) uniformly, since it checks the actual saved token rather
  // than tracking "did _hasValidSession() run" — so it also covers the
  // fresh-registration gap from earlier for anything that happens AFTER
  // that first session's first background/foreground cycle. It does not
  // retroactively start ChatNotificationListener though — that's a
  // separate, one-time subscription, not something to redo on every
  // resume; see chat_notification_listener.dart for that specific gap.
  Future<void> _refreshSessionIfLoggedIn() async {
    final hasToken = await TokenStorage().isLoggedIn;
    if (!hasToken) return; // sitting on SignUp/Login — nothing to refresh

    await EmergencyAuthApp.authCubit.fetchMe();
    await EmergencyAuthApp.trustVerificationCubit.loadMine();

    // KNOWN LIMITATION: if fetchMe() comes back with AuthStatus.failure
    // here (token was revoked server-side while backgrounded), we don't
    // currently force a navigation back to SignUpScreen — HomeScreen was
    // already built once by _hasValidSession() and won't swap itself out
    // just because AuthState changes later. Handling that properly needs
    // a global auth-guard (e.g. a navigatorKey the whole app routes
    // through) rather than a one-line fix — flag if you want that built.
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshSessionIfLoggedIn();
    }
  }

  Future<bool> _hasValidSession() async {
    final hasLocalToken = await TokenStorage().isLoggedIn;
    if (!hasLocalToken) return false;

    // authCubit.fetchMe() both confirms the token is still accepted by the
    // backend AND populates authCubit.state.roles (needed for isTrusted),
    // replacing the old throwaway AuthRepository().getMe() call so we
    // don't hit /me twice for the same purpose.
    await EmergencyAuthApp.authCubit.fetchMe();
    if (EmergencyAuthApp.authCubit.state.status == AuthStatus.failure) {
      // Token expired/revoked server-side — clear it and send to sign up.
      await TokenStorage().clearAll();
      return false;
    }

    // Only worth hitting /trust-verification/me once we know we're
    // actually authenticated.
    await EmergencyAuthApp.trustVerificationCubit.loadMine();

    // Cold-start path for chat notifications: the user already has a
    // valid session (e.g. reopened the app after being fully closed), so
    // start listening for home-group chat messages now rather than only
    // after their next explicit login. Best-effort — see
    // chat_notification_listener.dart if this needs to be revisited.
    ChatNotificationListener.instance.start();
    FcmService.instance.start();

    return true;
  }

  // NEW — this is what SplashScreen awaits. First launch ever (per
  // OnboardingPreferences, backed by shared_preferences) goes to
  // OnboardingScreen. Every launch after the user taps through
  // onboarding skips it entirely and falls back to the exact same
  // _hasValidSession() check that used to drive the FutureBuilder below,
  // so Home-vs-SignUp behavior for logged-in/logged-out users is
  // unchanged.
  Future<Widget> _resolveInitialScreen() async {
    final seenOnboarding = await OnboardingPreferences.hasSeenOnboarding();
    if (!seenOnboarding) {
      return const OnboardingScreen();
    }

    final isLoggedIn = await _hasValidSession();
    return isLoggedIn ? const HomeScreen() : const SignUpScreen();
  }

 @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
         BlocProvider<ThemeCubit>.value(
           value: EmergencyAuthApp.themeCubit,
         ),
         BlocProvider<AuthCubit>.value(
           value: EmergencyAuthApp.authCubit,
         ),
         BlocProvider<TrustVerificationCubit>.value(
           value: EmergencyAuthApp.trustVerificationCubit,
         ),
       ],
       child: BlocBuilder<ThemeCubit, ThemeMode>(
         builder: (context, themeMode) {
           return MaterialApp(
              title: 'Soteria – Emergency Response',
              debugShowCheckedModeBanner: false,
  
              theme: lightTheme,
              darkTheme: darkTheme,
              themeMode: themeMode,
  
              home: SplashScreen(
                minDuration: const Duration(seconds: 3),
                onReady: _resolveInitialScreen,
              ),
            );
        },
      ),
    );
  }
}