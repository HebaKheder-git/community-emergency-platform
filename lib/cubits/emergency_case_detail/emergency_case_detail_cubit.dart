import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
import 'emergency_case_detail_state.dart';

/// Backs the shared "case details" / progress-tracking screen
/// (`GET /emergency/cases/{id}`), reachable from My Reports, My
/// Participations, Explore, or the rescue requests inbox alike — plus the
/// generic `POST /emergency/cases/{id}/resolve` action described by
/// Yosef:
///  - reporter calling it    → the whole case resolves immediately
///  - participant calling it → only *their* participation resolves
///
/// CHANGED — [load] now takes an optional [markAsRead]. When a case is
/// opened from the Received Requests inbox we hit
/// `GET /emergency/rescue-requests/{id}` instead of the plain case-detail
/// endpoint, because (per Yosef) only that endpoint has the side effect of
/// marking the underlying notification as read.
///
/// NEW — [retry] re-pings the group on the reporter's own active case
/// (`POST /emergency/my-case/retry`, same endpoint EmergencyReportCubit
/// uses). Only call this when `caseDetail.userRelation.isCreator` is true
/// and the case isn't closed — the UI is responsible for that guard,
/// mirroring `EmergencyActionRules.canRetry`.
class EmergencyCaseDetailCubit extends Cubit<EmergencyCaseDetailState> {
  EmergencyCaseDetailCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const EmergencyCaseDetailLoading());

  final EmergencyRepository _repository;

  Future<void> load(int emergencyId, {bool markAsRead = false}) async {
    emit(const EmergencyCaseDetailLoading());
    try {
      final caseDetail = markAsRead
          ? await _repository.getRescueRequestDetail(emergencyId) // NEW
          : await _repository.getCaseDetail(emergencyId);
      emit(EmergencyCaseDetailLoaded(caseDetail));
    } on ApiException catch (e) {
      emit(EmergencyCaseDetailError(e.message));
    }
  }

  Future<void> resolve() async {
    final current = state;
    if (current is! EmergencyCaseDetailLoaded) return;
    emit(current.copyWith(isResolving: true));
    try {
      final updated = await _repository.resolveCase(current.caseDetail.id);
      emit(current.copyWith(
        caseDetail: current.caseDetail.copyWith(
          status: updated.status,
          isClosed: updated.isClosed,
          closedAt: updated.closedAt,
        ),
        isResolving: false,
      ));
    } on ApiException {
      // EMERGENCY_ALREADY_CLOSED, most likely (double-tap race).
      emit(current.copyWith(isResolving: false));
    }
  }

  /// NEW
  Future<void> retry() async {
    final current = state;
    if (current is! EmergencyCaseDetailLoaded) return;
    emit(current.copyWith(isRetrying: true));
    try {
      final updated = await _repository.retryMyCase();
      emit(current.copyWith(
        caseDetail: current.caseDetail.copyWith(
          status: updated.status,
          retryCount: updated.retryCount,
        ),
        isRetrying: false,
      ));
    } on ApiException {
      // EMERGENCY_RETRY_LIMIT_REACHED / EMERGENCY_ALREADY_CLOSED — just
      // stop the spinner, the card above still shows the last known state.
      emit(current.copyWith(isRetrying: false));
    }
  }
}