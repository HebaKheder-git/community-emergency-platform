import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_availability_repository.dart';
import 'availability_state.dart';

class AvailabilityCubit extends Cubit<AvailabilityState> {
  AvailabilityCubit({EmergencyAvailabilityRepository? repository})
      : _repository = repository ?? EmergencyAvailabilityRepository(),
        super(const AvailabilityState());

  final EmergencyAvailabilityRepository _repository;

  Future<void> loadAvailability() async {
    emit(state.copyWith(status: AvailabilityStatus.loading));
    try {
      final data = await _repository.getMyAvailability();
      emit(state.copyWith(status: AvailabilityStatus.loaded, data: data));
    } on ApiException catch (e) {
      emit(state.copyWith(status: AvailabilityStatus.error, errorMessage: e.message));
    }
  }

  Future<void> toggleAvailability() async {
    final previous = state.data;
    if (previous == null || state.isBusy) return;

    final optimistic = previous.copyWith(
      availableForEmergency: !previous.availableForEmergency,
    );
    emit(state.copyWith(status: AvailabilityStatus.updating, data: optimistic));

    try {
      final updated = await _repository.setAvailability(optimistic.availableForEmergency);
      emit(state.copyWith(status: AvailabilityStatus.loaded, data: updated));
    } on ApiException catch (e) {
      emit(state.copyWith(
        status: AvailabilityStatus.error,
        data: previous, // revert
        errorMessage: e.message,
      ));
    }
  }
}