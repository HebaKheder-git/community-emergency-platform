import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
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
class RescueRequestsCubit extends Cubit<RescueRequestsState> {
  RescueRequestsCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const RescueRequestsInitial());

  final EmergencyRepository _repository;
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

  Future<void> accept(int emergencyId) => _respond(emergencyId, accept: true);

  Future<void> reject(int emergencyId) => _respond(emergencyId, accept: false);

  Future<void> _respond(int emergencyId, {required bool accept}) async {
    final current = state;
    if (current is! RescueRequestsLoaded) return;

    emit(current.copyWith(respondingId: emergencyId));
    try {
      final updated = accept
          ? await _repository.acceptRescueRequest(emergencyId)
          : await _repository.rejectRescueRequest(emergencyId);

      final items = current.items.map((c) => c.id == emergencyId ? updated : c).toList();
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
}