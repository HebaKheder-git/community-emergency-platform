import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the user has ever completed the onboarding flow, so
/// OnboardingScreen only ever shows on the very first app launch. Every
/// launch after `setSeenOnboarding()` has been called skips straight to
/// the normal session-based routing in main.dart.
class OnboardingPreferences {
  static const _seenKey = 'has_seen_onboarding';

  static Future<bool> hasSeenOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seenKey) ?? false;
  }

  static Future<void> setSeenOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenKey, true);
  }
}