import 'package:equatable/equatable.dart';
import '../../models/emergency_case.dart';

abstract class EmergencyReportState extends Equatable {
  const EmergencyReportState();
  @override
  List<Object?> get props => [];
}

/// No active case (or the last one was just resolved) — show the SOS
/// button.
class EmergencyReportIdle extends EmergencyReportState {
  const EmergencyReportIdle();
}

class EmergencyReportSubmitting extends EmergencyReportState {
  const EmergencyReportSubmitting();
}

/// Loading `/emergency/my-case` on screen open.
class EmergencyReportLoading extends EmergencyReportState {
  const EmergencyReportLoading();
}

/// The user has an active (or just-created) case they reported themselves.
class EmergencyReportActive extends EmergencyReportState {
  final EmergencyCase myCase;
  final bool isRetrying;
  final bool isResolving;
  const EmergencyReportActive(this.myCase, {this.isRetrying = false, this.isResolving = false});

  EmergencyReportActive copyWith({EmergencyCase? myCase, bool? isRetrying, bool? isResolving}) =>
      EmergencyReportActive(
        myCase ?? this.myCase,
        isRetrying: isRetrying ?? this.isRetrying,
        isResolving: isResolving ?? this.isResolving,
      );

  @override
  List<Object?> get props => [myCase, isRetrying, isResolving];
}

/// Errors from submit / retry / resolve. [myCase] carries the last known
/// case (null only for a failed submit) so the UI doesn't lose context —
/// show it as a card + inline error, rather than replacing the whole
/// screen with an error state.
class EmergencyReportError extends EmergencyReportState {
  final String message;
  final String? errorCode;
  final EmergencyCase? myCase;
  const EmergencyReportError(this.message, {this.errorCode, this.myCase});
  @override
  List<Object?> get props => [message, errorCode, myCase];
}