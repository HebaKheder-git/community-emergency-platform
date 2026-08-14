// lib/cubits/case_tracking/case_tracking_cubit.dart
//
// Backs the Case Details map. Two jobs bundled in one cubit since they
// serve the same screen/feature:
//   1. WATCH  — poll GET .../tracking every 15s + listen for
//      .rescuer.location.updated over WebSocket, recompute the OSRM route
//      when the relevant point has moved ≥75m.
//   2. REPORT — if I'm a participant on this case, send MY OWN GPS as a
//      ping every ~12s (below the documented 10–15s cadence, comfortably
//      above the 3s hard rate limit).
//
// One instance per Case Details screen visit — created once via `??=` in
// the screen's State (NOT inside build()/BlocProvider.create on every
// rebuild), same lesson as the EmergencyStatusCubit duplicate-instance
// bug from earlier: recreating this on every rebuild would restart the
// WebSocket subscription and ping timer repeatedly.

import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/api_exception.dart';
import '../../core/tracking/emergency_planned_route_service.dart';
import '../../core/websocket_service.dart';
import '../../models/tracking_snapshot.dart';
import '../../repositories/tracking_repository.dart';
import 'case_tracking_state.dart';

class CaseTrackingCubit extends Cubit<CaseTrackingState> {
  CaseTrackingCubit({TrackingRepository? repository, EmergencyPlannedRouteService? routeService})
      : _repository = repository ?? TrackingRepository(),
        _routeService = routeService ?? EmergencyPlannedRouteService(),
        super(const CaseTrackingState());

  final TrackingRepository _repository;
  final EmergencyPlannedRouteService _routeService;

  int? _emergencyId;
  RoutePoint? _destination;
  bool _isParticipant = false;
  LatLng? _lastRouteSource;

  Timer? _pollTimer;
  Timer? _pingTimer;
  StreamSubscription? _wsEventsSub;
  StreamSubscription? _wsChannelStatusSub;

  Future<void> start({
    required int emergencyId,
    required double destinationLat,
    required double destinationLng,
    required bool isCreator,
    required bool isParticipant,
  }) async {
    _emergencyId = emergencyId;
    _destination = RoutePoint(lat: destinationLat, lng: destinationLng);
    _isParticipant = isParticipant;

    emit(const CaseTrackingState(status: CaseTrackingStatus.loading));
    await _loadSnapshotAndRoute();

    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) => _loadSnapshotAndRoute());

    final channelName = 'private-emergency.$emergencyId';
    final sub = WebSocketService.instance.subscribeToPrivateChannel(channelName);
    _wsEventsSub = sub.events.listen(_onRealtimeEvent);
    _wsChannelStatusSub = WebSocketService.instance.channelStatus
        .where((s) => s.channel == channelName)
        .listen((s) => emit(state.copyWith(usingRealtime: s.subscribed)));

    if (isParticipant) _startSendingMyLocation(emergencyId);
  }

  Future<void> _loadSnapshotAndRoute() async {
    if (_emergencyId == null) return;
    try {
      final snapshot = await _repository.getSnapshot(_emergencyId!);
      emit(state.copyWith(status: CaseTrackingStatus.ready, snapshot: snapshot, errorMessage: null));
      await _maybeRecomputeRoute();
    } on ApiException catch (e) {
      emit(state.copyWith(status: CaseTrackingStatus.error, errorMessage: e.message));
    } catch (_) {
      emit(state.copyWith(status: CaseTrackingStatus.error, errorMessage: 'Could not load tracking info.'));
    }
  }

  // NOTE: websocket_service.dart's own doc comment confirms raw wire
  // events arrive WITHOUT the leading dot the guide writes them with
  // ('.rescuer.location.updated') — matching bare name, same convention
  // ChatCubit already uses for chat events.
  void _onRealtimeEvent(PusherEvent event) {
    if (event.event != 'rescuer.location.updated') return;
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    final userId = (event.data['user_id'] as num?)?.toInt();
    if (userId == null) return;
    final point = TrackingPoint.fromJson(event.data);

    final updated = snapshot.rescuers
        .map((r) => r.userId != userId
            ? r
            : RescuerTrackingInfo(
                userId: r.userId,
                name: r.name,
                isResolvedByUser: r.isResolvedByUser,
                trackingStatus: RescuerTrackingStatus.live,
                origin: r.origin,
                current: point,
                lastPingAgeSeconds: 0,
                isStale: false,
              ))
        .toList();

    emit(state.copyWith(
      snapshot: TrackingSnapshot(
        emergencyId: snapshot.emergencyId,
        status: snapshot.status,
        isClosed: snapshot.isClosed,
        locationLat: snapshot.locationLat,
        locationLng: snapshot.locationLng,
        trackingActive: snapshot.trackingActive,
        rescuers: updated,
        staleThresholdSeconds: snapshot.staleThresholdSeconds,
      ),
    ));
    _maybeRecomputeRoute();
  }

  /// Simplification: with multiple rescuers, only the first still-active
  /// one gets a drawn route (all rescuers still show as markers). Easy to
  /// extend to one route per rescuer later if needed — loop this per
  /// rescuer instead of picking one.
  Future<void> _maybeRecomputeRoute() async {
    if (_destination == null) return;
    RoutePoint? source;

    if (_isParticipant) {
      final position = await _tryGetCurrentPosition();
      if (position == null) return;
      source = RoutePoint(lat: position.latitude, lng: position.longitude);
    } else {
      final snapshot = state.snapshot;
      if (snapshot == null || snapshot.rescuers.isEmpty) return;
      final active = snapshot.rescuers.firstWhere(
        (r) => !r.isResolvedByUser,
        orElse: () => snapshot.rescuers.first,
      );
      source = EmergencyRouteCoords.fromRescuer(active);
    }
    if (source == null) return;

    final sourceLatLng = LatLng(source.lat, source.lng);
    if (!_routeService.shouldRecalculate(_lastRouteSource, sourceLatLng)) return;
    _lastRouteSource = sourceLatLng;

    try {
      final route = await _routeService.fetchPlannedRoute(source, _destination!);
      emit(state.copyWith(route: route, isRouteAvailable: true));
    } catch (_) {
      // OSRM unreachable / rate-limited / no drivable route — fall back to
      // markers-only, per "if we can't, just show current location".
      emit(state.copyWith(isRouteAvailable: false));
    }
  }

  void _startSendingMyLocation(int emergencyId) {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 12), (_) => _sendPing(emergencyId));
    _sendPing(emergencyId);
  }

  Future<void> _sendPing(int emergencyId) async {
    final position = await _tryGetCurrentPosition();
    if (position == null) return; // best-effort — skip this cycle silently
    try {
      await _repository.postPing(
        emergencyId,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyM: position.accuracy,
        heading: position.heading,
        speedMps: position.speed,
        clientPingId: _uuidV4(),
      );
    } on ApiException catch (e) {
      if (e.errorCode == 'ORIGIN_REQUIRED') {
        try {
          await _repository.postOrigin(emergencyId,
              latitude: position.latitude, longitude: position.longitude, accuracyM: position.accuracy);
        } catch (_) {}
      } else if (e.errorCode == 'EMERGENCY_CLOSED' || e.errorCode == 'TRACKING_NOT_ALLOWED') {
        _pingTimer?.cancel();
      }
      // RATE_LIMIT_EXCEEDED (429) — next tick is already >3s away, ignore.
    } catch (_) {
      // network hiccup — retry next cycle.
    }
  }

  Future<Position?> _tryGetCurrentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {
      return null;
    }
  }

  /// Not cryptographically strong — fine here, this only needs to be
  /// unique enough for the server's dedupe check, not security-sensitive.
  String _uuidV4() {
    final rnd = Random();
    final b = List<int>.generate(16, (_) => rnd.nextInt(256));
    b[6] = (b[6] & 0x0F) | 0x40;
    b[8] = (b[8] & 0x3F) | 0x80;
    String hex(int s, int e) => b.sublist(s, e).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    _pingTimer?.cancel();
    _wsEventsSub?.cancel();
    _wsChannelStatusSub?.cancel();
    if (_emergencyId != null) {
      WebSocketService.instance.unsubscribe('private-emergency.$_emergencyId');
    }
    _routeService.dispose();
    return super.close();
  }
}