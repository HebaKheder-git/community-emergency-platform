// lib/repositories/fcm_token_repository.dart
//
// Registers/unregisters this device's FCM token with the backend, per
// "دليل ربط Flutter — إشعارات FCM" (Yosef, 2026-07-31):
//   POST   /fcm-tokens   { token, platform }   — call after login
//   DELETE /fcm-tokens   { token }             — call before logout
//
// Both endpoints require auth (Bearer token) per the doc's "كل طلب مصادق"
// note — see the logout-ordering comment in FcmService.stop() / the
// updated AuthCubit.logout() for why the unregister call must happen
// BEFORE the auth token is cleared, not after.

import 'dart:io' show Platform;
import '../core/api_client.dart';

class FcmTokenRepository {
  FcmTokenRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  static String get _platform => Platform.isIOS ? 'ios' : 'android';

  Future<void> registerToken(String token) async {
    await _api.post('/fcm-tokens', body: {
      'token': token,
      'platform': _platform,
    });
  }

  /// Safe to call even if the token was never registered — the doc says
  /// the backend returns 404 in that case. Callers should still wrap this
  /// in a try/catch and treat any failure as non-fatal (see FcmService.stop()):
  /// logout must proceed either way, and a stray token left registered
  /// server-side isn't something the user can fix from the app.
  Future<void> unregisterToken(String token) async {
    await _api.delete('/fcm-tokens', body: {'token': token});
  }
}