import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
import 'emergency_report_state.dart';

/// Handles the reporter's own SOS lifecycle: submit → view active case →
/// retry (re-ping the group) → resolve.
///
/// You already have `submitSos` wired up and working — keep your existing
/// implementation of that method and just add `loadMyCase`, `retry`, and
/// `resolve` below to your current cubit (merge state classes accordingly).
class EmergencyReportCubit extends Cubit<EmergencyReportState> {
  EmergencyReportCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const EmergencyReportIdle());

  final EmergencyRepository _repository;

  /// Call on screen open to restore an already-active case (e.g. the app
  /// was killed mid-emergency, or the user re-opens the report screen).
  Future<void> loadMyCase() async {
    emit(const EmergencyReportLoading());
    try {
      final myCase = await _repository.getMyCase();
      emit(myCase == null ? const EmergencyReportIdle() : EmergencyReportActive(myCase));
    } on ApiException catch (e) {
      emit(EmergencyReportError(e.message, errorCode: e.errorCode));
    }
  }

  Future<void> submitSos({
    required String caseType,
    required double locationLat,
    required double locationLng,
    String? severity,
    String? customText,
  }) async {
    emit(const EmergencyReportSubmitting());
    try {
      final myCase = await _repository.submitSos(
        caseType: caseType,
        locationLat: locationLat,
        locationLng: locationLng,
        severity: severity,
        customText: customText,
      );
      emit(EmergencyReportActive(myCase));
    } on ApiException catch (e) {
      // USER_HAS_ACTIVE_EMERGENCY lands here with e.errorCode set — show
      // Yosef's message and route the user to their existing case instead
      // of letting them retry blindly.
      emit(EmergencyReportError(e.message, errorCode: e.errorCode));
    }
  }

  /// CHANGED (revision 2) — on a known business-rule rejection
  /// (EMERGENCY_RETRY_LIMIT_REACHED / EMERGENCY_ALREADY_CLOSED) this now
  /// updates `myCase`'s own `canRetry` / `isClosed` flags locally and
  /// stays in `EmergencyReportActive`, instead of emitting
  /// `EmergencyReportError`. That's what makes the Re-ping button on the
  /// Home screen's active-case card disappear on its own the moment the
  /// limit is hit — `ActiveEmergencyCard` hides it whenever `onRetry` is
  /// null, and the Home screen only passes a non-null `onRetry` when
  /// `EmergencyActionRules.canRetry(myCase)` is true. Any other failure
  /// (network, etc.) still goes to `EmergencyReportError` so it surfaces
  /// as a toast, since there's no case update to reflect for those.
  Future<void> retry() async {
    final current = state;
    if (current is! EmergencyReportActive) return;
    emit(current.copyWith(isRetrying: true));
    try {
      final updated = await _repository.retryMyCase();
      emit(current.copyWith(
        myCase: current.myCase.copyWith(retryCount: updated.retryCount, status: updated.status),
        isRetrying: false,
      ));
    } on ApiException catch (e) {
      if (e.errorCode == 'EMERGENCY_RETRY_LIMIT_REACHED') {
        emit(current.copyWith(
          myCase: current.myCase.copyWith(canRetry: false),
          isRetrying: false,
        ));
        return;
      }
      if (e.errorCode == 'EMERGENCY_ALREADY_CLOSED') {
        emit(current.copyWith(
          myCase: current.myCase.copyWith(isClosed: true),
          isRetrying: false,
        ));
        return;
      }
      emit(EmergencyReportError(e.message, errorCode: e.errorCode, myCase: current.myCase));
    }
  }

  Future<void> resolve() async {
    final current = state;
    if (current is! EmergencyReportActive) return;
    emit(current.copyWith(isResolving: true));
    try {
      await _repository.resolveMyCase();
      emit(const EmergencyReportIdle());
    } on ApiException catch (e) {
      // NO_ACTIVE_EMERGENCY, most likely (double-tap race).
      emit(EmergencyReportError(e.message, errorCode: e.errorCode, myCase: current.myCase));
    }
  }

  void reset() => emit(const EmergencyReportIdle());
}