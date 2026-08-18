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
import 'theme/app_theme.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/fcm_service.dart';
import 'core/notification_service.dart';
import 'cubits/emergency_status/emergency_status_cubit.dart';
import 'cubits/availability/availability_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // NEW — must run before any push can arrive, not lazily on first show().
  // Background/killed-state notifications are displayed by Android itself
  // using the channel_id Backend sends in the FCM payload; if that channel
  // doesn't exist on the device yet (e.g. fresh install, app never
  // foregrounded), Android can't route it and silently falls back to a
  // generic channel/sound. Registering here at cold start closes that gap.
  await NotificationService.instance.initialize();
  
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
  static final AuthCubit authCubit = AuthCubit(
    onSessionStarted: () {
    availabilityCubit.loadAvailability();
    trustVerificationCubit.loadMine();
    emergencyStatusCubit.fetch();
  },
    onSessionEnded: ()  {
    availabilityCubit.reset();
    trustVerificationCubit.reset();
    emergencyStatusCubit.reset();
  },
  );
  static final EmergencyStatusCubit emergencyStatusCubit = EmergencyStatusCubit();
  static final AvailabilityCubit availabilityCubit = AvailabilityCubit(); // NEW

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

    // CHANGED — now that fetchMe() only lands on AuthStatus.failure for a
    // confirmed 401, it's safe to trust here too. We still don't force a
    // navigation (HomeScreen was already built — see KNOWN LIMITATION
    // below), but we do clear the now-invalid token so the NEXT cold start
    // sends the user to SignUp instead of sitting on a dead token.
    if (EmergencyAuthApp.authCubit.state.status == AuthStatus.failure) {
      await TokenStorage().clearAll();
    }
    
    await EmergencyAuthApp.trustVerificationCubit.loadMine();
    await EmergencyAuthApp.emergencyStatusCubit.fetch();
    await EmergencyAuthApp.availabilityCubit.loadAvailability();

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
      // CHANGED — fetchMe() now only reaches AuthStatus.failure on a
      // confirmed 401 (network errors/timeouts/5xx fall back to the previous
      // AuthState instead — see AuthCubit.fetchMe()). So getting here means
      // the token really was rejected, not just "couldn't reach the server."
      await TokenStorage().clearAll();
      return false;
    }

    // Only worth hitting /trust-verification/me once we know we're
    // actually authenticated.
    await EmergencyAuthApp.trustVerificationCubit.loadMine();

    await EmergencyAuthApp.emergencyStatusCubit.fetch();

    await EmergencyAuthApp.availabilityCubit.loadAvailability(); 

    // Cold-start path for chat notifications: the user already has a
    // valid session (e.g. reopened the app after being fully closed), so
    // start listening for home-group chat messages now rather than only
    // after their next explicit login. Best-effort — see
    // chat_notification_listener.dart if this needs to be revisited.
    ChatNotificationListener.instance.start();
    FcmService.instance.start();

    return true;
  }


 @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
         BlocProvider<AuthCubit>.value(
           value: EmergencyAuthApp.authCubit,
         ),
         BlocProvider<TrustVerificationCubit>.value(
           value: EmergencyAuthApp.trustVerificationCubit,
         ),
         BlocProvider<EmergencyStatusCubit>.value(
          value: EmergencyAuthApp.emergencyStatusCubit,
        ),
        BlocProvider<AvailabilityCubit>.value( // NEW
          value: EmergencyAuthApp.availabilityCubit,
        ),
       ],
       child: MaterialApp( 
              title: 'Soteria – Emergency Response',
              debugShowCheckedModeBanner: false,
  
              theme: appTheme,
  
               // CHANGED: SplashScreen used to show on every launch. Now it's
               // page 1 of a two-screen onboarding flow that only ever runs
               // ONCE, on the user's very first launch: SplashScreen (4s) ->
               // OnboardingScreen -> (tap >>) -> SignUpScreen. This
               // FutureBuilder makes that decision by reading the onboarding
               // flag (a fast local check) before choosing between that flow
               // and _SessionGate. _SessionGate itself is untouched — same
               // spinner-until-ready behavior as before, for every launch
               // after the first.
              home: FutureBuilder<bool>(
                future: OnboardingPreferences.hasSeenOnboarding(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    // Local prefs read only — effectively instant. Blank
                    // white just avoids a flash of unrelated UI while we
                    // wait the few milliseconds this takes.
                    return const Scaffold(backgroundColor: Colors.white);
                  }
                  final seenOnboarding = snapshot.data ?? false;
                  if (!seenOnboarding) {
                    return const SplashScreen(duration: Duration(seconds: 4));
                  }
                  return _SessionGate(hasValidSession: _hasValidSession);
               },
              ),
        ),
    );
  }
}


// Restores the app's ORIGINAL startup behavior exactly as it was
// before onboarding/splash were added: show a centered loading spinner
// for however long hasValidSession() takes — no cutoff — then land on
// Home or SignUp once it resolves. Reached directly on every launch
// after the user's first (SplashScreen + OnboardingScreen only run
// once, ever — see the FutureBuilder in build() above).
class _SessionGate extends StatelessWidget {
  const _SessionGate({required this.hasValidSession});
 
  final Future<bool> Function() hasValidSession;
 
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: hasValidSession(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final isLoggedIn = snapshot.data ?? false;
        return isLoggedIn ? const HomeScreen() : const SignUpScreen();
      },
    );
  }
}