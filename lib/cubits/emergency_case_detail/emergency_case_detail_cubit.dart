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

  /// CHANGED — a previous fix here tried to read `myParticipation` back
  /// off the resolve response to know when a participant's own part was
  /// done, so the button could hide itself. Confirmed against a real
  /// response that this doesn't work — `POST /emergency/cases/{id}/resolve`
  /// only ever returns `{ id, status, closed_at }`, nothing
  /// participation-specific. Reverted that attempt. What resolve() now
  /// does instead: on success, still update `status`/`isClosed`/
  /// `closedAt` as before (this is what correctly makes the button
  /// disappear on the CREATOR path, since their resolve closes the whole
  /// case). On failure, it now rethrows instead of swallowing the
  /// exception, so the caller — the case detail screen's `onPressed` — can
  /// show the backend's actual message. That was the real fix for
  /// "nothing happens": there was no failure feedback at all, silently or
  /// otherwise; the tap could have failed and the button would still just
  /// sit there unchanged with no indication why.
 // Future<void> resolve() async {
 //   final current = state;
 //   if (current is! EmergencyCaseDetailLoaded) return;
 //   emit(current.copyWith(isResolving: true));
 //   try {
 //     final updated = await _repository.resolveCase(current.caseDetail.id);
 //     emit(current.copyWith(
 //       caseDetail: current.caseDetail.copyWith(
 //         status: updated.status,
 //         isClosed: updated.isClosed,
 //         closedAt: updated.closedAt,
 //       ),
 //       isResolving: false,
 //     ));
 //   } on ApiException {
 //     emit(current.copyWith(isResolving: false));
 //     rethrow; // NEW — lets the UI show the real error instead of nothing.
 //   }
 // }


 /// للمُنشِئ – إغلاق الحالة نهائياً
Future<void> resolveMine() async {
  final current = state;
  if (current is! EmergencyCaseDetailLoaded) return;
  emit(current.copyWith(isResolving: true));
  try {
    final updated = await _repository.resolveMyCase();
    final mergedCase = current.caseDetail.copyWith(
      status: updated.status,
      isClosed: updated.isClosed,
      closedAt: updated.closedAt,
    );
    emit(current.copyWith(caseDetail: mergedCase, isResolving: false));
  } on ApiException catch (e) {
    emit(current.copyWith(isResolving: false));
    rethrow;
  }
}

Future<void> resolveAsParticipant() async {
  final current = state;
  if (current is! EmergencyCaseDetailLoaded) return;

  emit(current.copyWith(isResolving: true));
  try {
    final updated = await _repository.resolveCase(current.caseDetail.id);
    final mergedCase = current.caseDetail.copyWith(
      status: updated.status,           //'in_progress'
      isClosed: updated.isClosed,       // false
      closedAt: updated.closedAt,       // null
      myParticipation: updated.myParticipation, 
    );
    emit(current.copyWith(caseDetail: mergedCase, isResolving: false));
  } on ApiException catch (e) {
    emit(current.copyWith(isResolving: false));
    rethrow;
  }
}

  /// NEW
  ///
  /// CHANGED (revision 2) — on a known business-rule rejection
  /// (EMERGENCY_RETRY_LIMIT_REACHED / EMERGENCY_ALREADY_CLOSED) this now
  /// updates the case's own `canRetry` / `isClosed` flags locally instead
  /// of just stopping the spinner. `EmergencyActionRules.canRetry` reads
  /// those flags, so the Re-ping button disappears on its own the moment
  /// the limit is hit — no separate error toast needed for that case. Any
  /// other failure (network, etc.) just stops the spinner as before, since
  /// we don't have a case_ update to reflect for those.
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
          canRetry: updated.canRetry,
        ),
        isRetrying: false,
      ));
    } on ApiException catch (e) {
      if (e.errorCode == 'EMERGENCY_RETRY_LIMIT_REACHED') {
        emit(current.copyWith(
          caseDetail: current.caseDetail.copyWith(canRetry: false),
          isRetrying: false,
        ));
        return;
      }
      if (e.errorCode == 'EMERGENCY_ALREADY_CLOSED') {
        emit(current.copyWith(
          caseDetail: current.caseDetail.copyWith(isClosed: true),
          isRetrying: false,
        ));
        return;
      }
      emit(current.copyWith(isRetrying: false));
    }
  }

  /// NEW — Accept/Reject for a case opened from the Received Requests
  /// inbox that hasn't been responded to yet (`case_.notification` is
  /// present and `!isResponded`). Replaces the whole `caseDetail` with the
  /// fresh case the accept/reject endpoint returns, same as
  /// `RescueRequestsCubit._respond` does for the list.
  Future<void> accept() => _respond(accept: true);
  Future<void> reject() => _respond(accept: false);

  Future<void> _respond({required bool accept}) async {
    final current = state;
    if (current is! EmergencyCaseDetailLoaded) return;
    emit(current.copyWith(respondingAction: accept ? 'accept' : 'reject'));
    try {
      final updated = accept
          ? await _repository.acceptRescueRequest(current.caseDetail.id)
          : await _repository.rejectRescueRequest(current.caseDetail.id);
      emit(EmergencyCaseDetailLoaded(updated));
    } on ApiException {
      // USER_HAS_ACTIVE_EMERGENCY / EMERGENCY_QUOTA_COMPLETED /
      // EMERGENCY_ALREADY_CLOSED, or a plain "already responded" race —
      // just stop the spinner, same tolerance as resolve()/retry() above.
      emit(current.copyWith(clearRespondingAction: true));
    }
  }
}