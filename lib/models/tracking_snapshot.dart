// lib/models/tracking_snapshot.dart
//
// Mirrors GET /emergency/cases/{id}/tracking (API 5 in the client guide),
// plus the shared point shape used by both the snapshot's origin/current
// and the `.rescuer.location.updated` WebSocket payload.

import 'package:equatable/equatable.dart';
import '../core/json_parsing.dart';

class TrackingPoint extends Equatable {
  final double latitude;
  final double longitude;
  final double? accuracyM;
  final double? heading;
  final double? speedMps;
  final String? recordedAt;
  final String? serverReceivedAt;

  const TrackingPoint({
    required this.latitude,
    required this.longitude,
    this.accuracyM,
    this.heading,
    this.speedMps,
    this.recordedAt,
    this.serverReceivedAt,
  });

  factory TrackingPoint.fromJson(Map<String, dynamic> json) => TrackingPoint(
        latitude: _toDouble(json['latitude']) ?? 0,
        longitude: _toDouble(json['longitude']) ?? 0,
        accuracyM: _toDouble(json['accuracy_m']),
        heading: _toDouble(json['heading']),
        speedMps: _toDouble(json['speed_mps']),
        recordedAt: json['recorded_at'] as String?,
        serverReceivedAt: json['server_received_at'] as String?,
      );

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  @override
  List<Object?> get props =>
      [latitude, longitude, accuracyM, heading, speedMps, recordedAt, serverReceivedAt];
}

enum RescuerTrackingStatus { live, stale, offline, noOrigin, finished, unknown }

RescuerTrackingStatus _statusFromString(String? value) {
  switch (value) {
    case 'live':
      return RescuerTrackingStatus.live;
    case 'stale':
      return RescuerTrackingStatus.stale;
    case 'offline':
      return RescuerTrackingStatus.offline;
    case 'no_origin':
      return RescuerTrackingStatus.noOrigin;
    case 'finished':
      return RescuerTrackingStatus.finished;
    default:
      return RescuerTrackingStatus.unknown;
  }
}

/// One entry in `rescuers[]` — always a participant who accepted, never a
/// plain notified-but-not-joined user.
class RescuerTrackingInfo extends Equatable {
  final int userId;
  final String? name;
  final bool isResolvedByUser;
  final RescuerTrackingStatus trackingStatus;
  final TrackingPoint? origin;
  final TrackingPoint? current;
  final int? lastPingAgeSeconds;
  final bool isStale;

  const RescuerTrackingInfo({
    required this.userId,
    this.name,
    this.isResolvedByUser = false,
    this.trackingStatus = RescuerTrackingStatus.unknown,
    this.origin,
    this.current,
    this.lastPingAgeSeconds,
    this.isStale = false,
  });

  /// Best point to actually plot — live position if we have one, else
  /// where they started. Same priority as Dashboard: `current ?? origin`.
  TrackingPoint? get bestPoint => current ?? origin;

  static  double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

static int? _toInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

  factory RescuerTrackingInfo.fromJson(Map<String, dynamic> json) {
  final participation = json['participation'] as Map<String, dynamic>?;
  return RescuerTrackingInfo(
    userId: _toInt(json['user_id']) ?? 0, // was: (json['user_id'] as num).toInt() — threw on a String or null
    name: json['name'] as String?,
    isResolvedByUser: participation?['is_resolved_by_user'] as bool? ?? false,
    trackingStatus: _statusFromString(json['tracking_status'] as String?),
    origin: json['origin'] != null
        ? TrackingPoint.fromJson(json['origin'] as Map<String, dynamic>)
        : null,
    current: json['current'] != null
        ? TrackingPoint.fromJson(json['current'] as Map<String, dynamic>)
        : null,
    lastPingAgeSeconds: _toInt(json['last_ping_age_seconds']),
    isStale: json['is_stale'] as bool? ?? false,
  );
}

  @override
  List<Object?> get props =>
      [userId, name, isResolvedByUser, trackingStatus, origin, current, lastPingAgeSeconds, isStale];
}

class TrackingSnapshot extends Equatable {
  final int emergencyId;
  final String status;
  final bool isClosed;
  final double locationLat;
  final double locationLng;
  final bool trackingActive;
  final List<RescuerTrackingInfo> rescuers;
  final int staleThresholdSeconds;

  const TrackingSnapshot({
    required this.emergencyId,
    required this.status,
    required this.isClosed,
    required this.locationLat,
    required this.locationLng,
    required this.trackingActive,
    required this.rescuers,
    this.staleThresholdSeconds = 60,
  });

  static double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

static int? _toInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}
  /// [json] is the already-unwrapped `data` object (same convention as
  /// EmergencyCase.fromJson — the repository strips `data` before calling this).
  factory TrackingSnapshot.fromJson(Map<String, dynamic> json) {
  final emergency = json['emergency'] as Map<String, dynamic>? ?? const {};
  final meta = json['meta'] as Map<String, dynamic>? ?? const {};
  return TrackingSnapshot(
    emergencyId: _toInt(emergency['id']) ?? 0,
    status: emergency['status'] as String? ?? '',
    isClosed: emergency['is_closed'] as bool? ?? false,
    locationLat: _toDouble(emergency['location_lat']) ?? 0, // was: as num? — threw if this is a string
    locationLng: _toDouble(emergency['location_lng']) ?? 0,
    trackingActive: json['tracking_active'] as bool? ?? false,
    rescuers: (json['rescuers'] as List? ?? [])
        .map((e) => RescuerTrackingInfo.fromJson(e as Map<String, dynamic>))
        .toList(),
    staleThresholdSeconds: _toInt(meta['stale_threshold_seconds']) ?? 60,
  );
}

  @override
  List<Object?> get props =>
      [emergencyId, status, isClosed, locationLat, locationLng, trackingActive, rescuers, staleThresholdSeconds];
}