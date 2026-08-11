import 'package:equatable/equatable.dart';
import '../../models/emergency_active_status.dart';

abstract class EmergencyStatusState extends Equatable {
  const EmergencyStatusState();
  @override
  List<Object?> get props => [];
}

class EmergencyStatusInitial extends EmergencyStatusState {
  const EmergencyStatusInitial();
}

class EmergencyStatusLoading extends EmergencyStatusState {
  const EmergencyStatusLoading();
}

class EmergencyStatusLoaded extends EmergencyStatusState {
  final EmergencyActiveStatus status;
  const EmergencyStatusLoaded(this.status);
  @override
  List<Object?> get props => [status];
}

class EmergencyStatusError extends EmergencyStatusState {
  final String message;
  const EmergencyStatusError(this.message);
  @override
  List<Object?> get props => [message];
}