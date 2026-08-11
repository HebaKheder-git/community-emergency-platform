import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
import 'rescue_requests_state.dart';

/// Inbox of requests sent *to* the current user
/// (`GET /emergency/rescue-requests`) plus the accept / reject actions.
/// This is the "requests I have received" piece — separate from the three
/// dashboard tabs (My Reports / My Participations / Explore), typically
/// reached from the Notifications bell since that's how the user is told a
/// request came in.
class RescueRequestsCubit extends Cubit<RescueRequestsState> {
  RescueRequestsCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const RescueRequestsInitial());

  final EmergencyRepository _repository;
  static const _perPage = 15;

  /// [pendingOnly] = true is the "awaiting my response" inbox filter Yosef
  /// recommends (`status_group=open&pending=1`).
  Future<void> load({bool pendingOnly = true}) async {
    emit(const RescueRequestsLoading());
    try {
      final page = await _repository.getRescueRequests(
        statusGroup: pendingOnly ? 'open' : null,
        pending: pendingOnly ? true : null,
        page: 1,
        perPage: _perPage,
      );
      emit(RescueRequestsLoaded(items: page.data, meta: page.meta, pendingOnly: pendingOnly));
    } on ApiException catch (e) {
      emit(RescueRequestsError(e.message));
    }
  }

  Future<void> refresh() {
    final current = state;
    final pendingOnly = current is RescueRequestsLoaded ? current.pendingOnly : true;
    return load(pendingOnly: pendingOnly);
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! RescueRequestsLoaded) return;
    if (current.isLoadingMore || !current.meta.hasMore) return;

    emit(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repository.getRescueRequests(
        statusGroup: current.pendingOnly ? 'open' : null,
        pending: current.pendingOnly ? true : null,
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