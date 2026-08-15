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
      emit(state.copyWith(status: AvailabilityStatus.error, data: null, errorMessage: e.message));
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

  /// NEW — call on logout. AvailabilityCubit is a static, app-process-
  /// lifetime singleton (see main.dart) — unlike a screen-scoped cubit,
  /// it's never recreated between sessions, so without this its
  /// state.data from the PREVIOUS account just sits in memory and gets
  /// shown to whoever logs in next, until something happens to fetch
  /// fresh data. This is what your user1→user2 test exposed.
  void reset() => emit(const AvailabilityState());
}