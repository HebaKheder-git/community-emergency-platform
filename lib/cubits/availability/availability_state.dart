import 'package:equatable/equatable.dart';
import '../../models/emergency_availability.dart';

enum AvailabilityStatus { initial, loading, loaded, updating, error }

class AvailabilityState extends Equatable {
  final AvailabilityStatus status;
  final EmergencyAvailability? data;
  final String? errorMessage;

  const AvailabilityState({
    this.status = AvailabilityStatus.initial,
    this.data,
    this.errorMessage,
  });

  bool get isAvailable => data?.availableForEmergency ?? false;
  bool get isUnknown => data == null && status != AvailabilityStatus.loading; // NEW
  bool get isBusy =>
      status == AvailabilityStatus.loading || status == AvailabilityStatus.updating;

  AvailabilityState copyWith({
    AvailabilityStatus? status,
    EmergencyAvailability? data,
    String? errorMessage,
  }) {
    return AvailabilityState(
      status: status ?? this.status,
      data: data ?? this.data,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, data, errorMessage];
}