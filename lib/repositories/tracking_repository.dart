// lib/repositories/tracking_repository.dart
//
// One method per endpoint in "٣. APIs" of emergency-live-tracking-client-guide.txt
// (excluding accept-with-origin, which stays in EmergencyRepository since
// it's the same endpoint the accept flow already calls).

import '../core/api_client.dart';
import '../models/tracking_snapshot.dart';
import '../core/debug_log.dart';

class TrackingRepository {
  TrackingRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();
  final ApiClient _apiClient;

  /// GET /emergency/cases/{id}/tracking — API 5.
  Future<TrackingSnapshot> getSnapshot(int emergencyId) async {
    final json = await _apiClient.get('/emergency/cases/$emergencyId/tracking');
    logJson('[ServicesRepository]  -> json', json);
    return TrackingSnapshot.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// POST /emergency/cases/{id}/tracking/origin — API 2, recovery path.
  /// Call this only if accept's `tracking.origin_recorded` came back false,
  /// or if a ping comes back with ORIGIN_REQUIRED.
  Future<void> postOrigin(
    int emergencyId, {
    required double latitude,
    required double longitude,
    double? accuracyM,
  }) {
    return _apiClient.post('/emergency/cases/$emergencyId/tracking/origin', body: {
      'latitude': latitude,
      'longitude': longitude,
      if (accuracyM != null) 'accuracy_m': accuracyM,
    });
  }

  /// POST /emergency/cases/{id}/tracking/ping — API 3.
  Future<void> postPing(
    int emergencyId, {
    required double latitude,
    required double longitude,
    double? accuracyM,
    double? heading,
    double? speedMps,
    required String clientPingId,
  }) {
    return _apiClient.post('/emergency/cases/$emergencyId/tracking/ping', body: {
      'latitude': latitude,
      'longitude': longitude,
      if (accuracyM != null) 'accuracy_m': accuracyM,
      if (heading != null) 'heading': heading,
      if (speedMps != null) 'speed_mps': speedMps,
      'client_ping_id': clientPingId,
    });
  }
}