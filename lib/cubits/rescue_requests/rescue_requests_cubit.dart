import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart'; // NEW
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
import '../../repositories/tracking_repository.dart'; // NEW
import '../emergency_list/emergency_list_state.dart'; // NEW
import 'rescue_requests_state.dart';

/// Inbox of requests sent *to* the current user
/// (`GET /emergency/rescue-requests`) plus the accept / reject actions.
/// This is the "requests I have received" piece — separate from the three
/// dashboard tabs (My Reports / My Participations / Explore), typically
/// reached from the Notifications bell since that's how the user is told a
/// request came in.
///
/// CHANGED — [load]/[refresh]/[loadMore] carry an [EmergencyStatusFilter],
/// the exact same New / In Progress / Capacity Reached / Finished / False
/// Alarm / All chips the other three tabs use, so this tab now filters and
/// behaves identically to My Reports / My Participations / Explore.
///
/// REMOVED — the standalone "awaiting my response only" (`pendingOnly`)
/// toggle. It never actually filtered anything server-side (the repository
/// call in [load] never sent it), so dropping it changes no real behavior —
/// it just removes dead state and the extra UI control.
///
/// CHANGED — [accept] now captures the device's current GPS position and
/// sends it as `origin` on the accept call (API 1 in the tracking guide),
/// then falls back to the recovery endpoint if the server didn't record it
/// with the accept response. This is what makes live tracking/the Case
/// Details map have real data for cases accepted from this screen. [accept]
/// and [reject] are now separate methods (previously both went through a
/// shared `_respond`) since only accept needs the GPS step.
class RescueRequestsCubit extends Cubit<RescueRequestsState> {
  RescueRequestsCubit({
    EmergencyRepository? repository,
    TrackingRepository? trackingRepository, // NEW
  })  : _repository = repository ?? EmergencyRepository(),
        _trackingRepository = trackingRepository ?? TrackingRepository(), // NEW
        super(const RescueRequestsInitial());

  final EmergencyRepository _repository;
  final TrackingRepository _trackingRepository; // NEW
  static const _perPage = 15;

  Future<void> load({EmergencyStatusFilter filter = EmergencyStatusFilter.all}) async {
    emit(const RescueRequestsLoading());
    try {
      final page = await _repository.getRescueRequests(
        status: filter.statusValue,
        statusGroup: filter.statusGroupValue,
        page: 1,
        perPage: _perPage,
      );
      emit(RescueRequestsLoaded(
        items: page.data,
        meta: page.meta,
        filter: filter,
      ));
    } on ApiException catch (e) {
      emit(RescueRequestsError(e.message));
    }
  }

  Future<void> refresh() {
    final current = state;
    final filter = current is RescueRequestsLoaded ? current.filter : EmergencyStatusFilter.all;
    return load(filter: filter);
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! RescueRequestsLoaded) return;
    if (current.isLoadingMore || !current.meta.hasMore) return;

    emit(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repository.getRescueRequests(
        status: current.filter.statusValue,
        statusGroup: current.filter.statusGroupValue,
        page: current.meta.currentPage + 1,
        perPage: _perPage,
      );
      emit(current.copyWith(items: [...current.items, ...page.data], meta: page.meta, isLoadingMore: false));
    } on ApiException {
      emit(current.copyWith(isLoadingMore: false));
    }
  }

  /// CHANGED — captures GPS and sends it as `origin` on accept (API 1),
  /// then uses the recovery endpoint (API 2) as a fallback if the server
  /// didn't record it with the accept response. GPS capture is
  /// best-effort: acceptance still succeeds even if location is denied or
  /// unavailable, matching the guide's "القبول لا يفشل إذا حذفت origin".
  Future<void> accept(int emergencyId) async {
    final current = state;
    if (current is! RescueRequestsLoaded) return;

    emit(current.copyWith(respondingId: emergencyId));
    try {
      final origin = await _tryGetCurrentPosition();
      final result = await _repository.acceptRescueRequestWithOrigin(
        emergencyId,
        originLat: origin?.latitude,
        originLng: origin?.longitude,
        originAccuracyM: origin?.accuracy,
      );

      if (!result.originRecorded && origin != null) {
        try {
          await _trackingRepository.postOrigin(
            emergencyId,
            latitude: origin.latitude,
            longitude: origin.longitude,
            accuracyM: origin.accuracy,
          );
        } catch (_) {
          // Non-fatal — CaseTrackingCubit retries this on ORIGIN_REQUIRED
          // once the map/ping loop starts, so this isn't the last chance.
        }
      }

      final items = current.items.map((c) => c.id == emergencyId ? result.case_ : c).toList();
      emit(current.copyWith(items: items, clearRespondingId: true));
    } on ApiException catch (e) {
      // USER_HAS_ACTIVE_EMERGENCY / EMERGENCY_QUOTA_COMPLETED /
      // EMERGENCY_ALREADY_CLOSED, or a plain "already responded" validation
      // error (e.errorCode is null in that case) — all surface here.
      final resetList = current.copyWith(clearRespondingId: true);
      emit(RescueRequestActionError(e.message, resetList, errorCode: e.errorCode));
      emit(resetList);
    }
  }

  Future<void> reject(int emergencyId) async {
    final current = state;
    if (current is! RescueRequestsLoaded) return;

    emit(current.copyWith(respondingId: emergencyId));
    try {
      final updated = await _repository.rejectRescueRequest(emergencyId);
      final items = current.items.map((c) => c.id == emergencyId ? updated : c).toList();
      emit(current.copyWith(items: items, clearRespondingId: true));
    } on ApiException catch (e) {
      final resetList = current.copyWith(clearRespondingId: true);
      emit(RescueRequestActionError(e.message, resetList, errorCode: e.errorCode));
      emit(resetList);
    }
  }

  /// Same pattern as location_map_picker.dart / EmergencyCaseDetailCubit —
  /// best-effort only, never throws, so accept() is never blocked by a
  /// GPS/permission problem.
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
}