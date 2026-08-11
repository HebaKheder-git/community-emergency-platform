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
  const EmergencyCaseDetailLoaded(
    this.caseDetail, {
    this.isResolving = false,
    this.isRetrying = false, // NEW
  });

  EmergencyCaseDetailLoaded copyWith({
    EmergencyCase? caseDetail,
    bool? isResolving,
    bool? isRetrying, // NEW
  }) =>
      EmergencyCaseDetailLoaded(
        caseDetail ?? this.caseDetail,
        isResolving: isResolving ?? this.isResolving,
        isRetrying: isRetrying ?? this.isRetrying, // NEW
      );

  @override
  List<Object?> get props => [caseDetail, isResolving, isRetrying];
}

class EmergencyCaseDetailError extends EmergencyCaseDetailState {
  final String message;
  const EmergencyCaseDetailError(this.message);
  @override
  List<Object?> get props => [message];
}