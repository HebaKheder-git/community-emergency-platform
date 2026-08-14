// lib/core/tracking/emergency_planned_route_service.dart
//
// Ported from Yosef's emergency_planned_route.dart so the app draws the
// SAME suggested route his dashboard does for the same two points.
// Logic unchanged; swapped `http` for `Dio` (already a dependency here)
// so no new package is needed.

import 'dart:math' show atan2, cos, pi, pow, sin, sqrt;
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';
import '../../models/tracking_snapshot.dart';

class EmergencyPlannedRouteConfig {
  static const defaultOsrmBase = 'https://router.project-osrm.org';
  static const profile = 'driving';
  static const significantMoveMeters = 75.0;
  static const maxCacheEntries = 50;

  static const plannedStrokeWeight = 4.0;
  static const plannedStrokeOpacity = 0.55;
  static const plannedDashPattern = <double>[8, 8];
}

class RoutePoint {
  const RoutePoint({required this.lat, required this.lng, this.userId, this.name});
  final double lat;
  final double lng;
  final int? userId;
  final String? name;
}

class PlannedRouteResult {
  const PlannedRouteResult({
    required this.polyline,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final List<LatLng> polyline;
  final double distanceMeters;
  final double durationSeconds;

  String get distanceLabel => '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  String get durationLabel => '${(durationSeconds / 60).round().clamp(1, 9999)} min';
  String get combinedLabel => '$distanceLabel · $durationLabel';
}

class EmergencyRouteGeo {
  static const _earthRadiusM = 6371000.0;

  static double distanceMeters(LatLng a, LatLng b) {
    final lat1 = a.latitude * pi / 180;
    final lat2 = b.latitude * pi / 180;
    final dLat = lat2 - lat1;
    final dLng = (b.longitude - a.longitude) * pi / 180;
    final x = pow(sin(dLat / 2), 2) + cos(lat1) * cos(lat2) * pow(sin(dLng / 2), 2);
    return 2 * _earthRadiusM * atan2(sqrt(x), sqrt(1 - x));
  }

  static bool hasMovedSignificantly(LatLng? prev, LatLng next,
      {double thresholdM = EmergencyPlannedRouteConfig.significantMoveMeters}) {
    if (prev == null) return true;
    return distanceMeters(prev, next) >= thresholdM;
  }

  static bool isValidCoord(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
  }

  static double roundCoord(double v) => (v * 1e4).round() / 1e4;
}

/// Adapters from our typed models to [RoutePoint] — same role as Yosef's
/// raw-JSON `EmergencyRouteCoords`, just typed since we've already parsed
/// the response.
class EmergencyRouteCoords {
  static RoutePoint? fromRescuer(RescuerTrackingInfo rescuer) {
    final p = rescuer.bestPoint;
    if (p == null || !EmergencyRouteGeo.isValidCoord(p.latitude, p.longitude)) return null;
    return RoutePoint(lat: p.latitude, lng: p.longitude, userId: rescuer.userId, name: rescuer.name);
  }
}

class EmergencyPlannedRouteService {
  EmergencyPlannedRouteService({this.baseUrl = EmergencyPlannedRouteConfig.defaultOsrmBase, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
            ));

  final String baseUrl;
  final Dio _dio;
  final _cache = <String, PlannedRouteResult>{};

  String get _normalizedBase => baseUrl.replaceAll(RegExp(r'/+$'), '');

  String _cacheKey(RoutePoint from, RoutePoint to) =>
      '${EmergencyRouteGeo.roundCoord(from.lat)},${EmergencyRouteGeo.roundCoord(from.lng)}'
      '->${EmergencyRouteGeo.roundCoord(to.lat)},${EmergencyRouteGeo.roundCoord(to.lng)}';

  Future<PlannedRouteResult> fetchPlannedRoute(RoutePoint from, RoutePoint to,
      {bool skipCache = false}) async {
    if (!EmergencyRouteGeo.isValidCoord(from.lat, from.lng) ||
        !EmergencyRouteGeo.isValidCoord(to.lat, to.lng)) {
      throw Exception('Invalid coordinates for planned route');
    }

    final key = _cacheKey(from, to);
    if (!skipCache && _cache.containsKey(key)) return _cache[key]!;

    final coords = '${from.lng},${from.lat};${to.lng},${to.lat}';
    final response = await _dio.get(
      '$_normalizedBase/route/v1/${EmergencyPlannedRouteConfig.profile}/$coords',
      queryParameters: {'overview': 'full', 'geometries': 'geojson'},
    );

    final json = response.data as Map<String, dynamic>;
    if (json['code'] != 'Ok' || (json['routes'] as List?)?.isEmpty != false) {
      throw Exception(json['message']?.toString() ?? 'OSRM route not found');
    }

    final route = (json['routes'] as List).first as Map<String, dynamic>;
    final coordinates = (route['geometry'] as Map<String, dynamic>)['coordinates'] as List;
    final polyline =
        coordinates.map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())).toList();

    final result = PlannedRouteResult(
      polyline: polyline,
      distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
    );

    if (!skipCache) {
      while (_cache.length >= EmergencyPlannedRouteConfig.maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[key] = result;
    }
    return result;
  }

  bool shouldRecalculate(LatLng? lastPosition, LatLng next) =>
      EmergencyRouteGeo.hasMovedSignificantly(lastPosition, next);

  void dispose() => _dio.close();
}