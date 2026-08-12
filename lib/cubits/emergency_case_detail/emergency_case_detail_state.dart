import 'package:equatable/equatable.dart';
import '../../models/emergency_case.dart';

abstract class EmergencyCaseDetailState extends Equatable {
  const EmergencyCaseDetailState();
  @override
  List<Object?> get props => [];
}

class EmergencyCaseDetailLoading extends EmergencyCaseDetailState {
  const EmergencyCaseDetailLoading();
}

class EmergencyCaseDetailLoaded extends EmergencyCaseDetailState {
  final EmergencyCase caseDetail;
  final bool isResolving;
  final bool isRetrying; // NEW — backs the "Re-ping" action on the case
  // detail / tracking screen, for the reporter's own active case.

  /// NEW — 'accept' | 'reject' | null. Backs the Accept/Reject buttons
  /// shown when this case was opened from the Received Requests inbox and
  /// hasn't been responded to yet. A String (not a bool) so the UI can
  /// show the spinner on exactly the button that was tapped.
  final String? respondingAction;

  const EmergencyCaseDetailLoaded(
    this.caseDetail, {
    this.isResolving = false,
    this.isRetrying = false, // NEW
    this.respondingAction, // NEW
  });

  EmergencyCaseDetailLoaded copyWith({
    EmergencyCase? caseDetail,
    bool? isResolving,
    bool? isRetrying, // NEW
    String? respondingAction, // NEW
    bool clearRespondingAction = false, // NEW — see rescue_requests_state.dart's
    // `clearRespondingId` for the same pattern: `respondingAction: null` is
    // indistinguishable from "not passed" under `??`, so clearing it back
    // to null needs an explicit flag instead.
  }) =>
      EmergencyCaseDetailLoaded(
        caseDetail ?? this.caseDetail,
        isResolving: isResolving ?? this.isResolving,
        isRetrying: isRetrying ?? this.isRetrying, // NEW
        respondingAction: clearRespondingAction ? null : (respondingAction ?? this.respondingAction), // NEW
      );

  @override
  List<Object?> get props => [caseDetail, isResolving, isRetrying, respondingAction];
}

class EmergencyCaseDetailError extends EmergencyCaseDetailState {
  final String message;
  const EmergencyCaseDetailError(this.message);
  @override
  List<Object?> get props => [message];
}