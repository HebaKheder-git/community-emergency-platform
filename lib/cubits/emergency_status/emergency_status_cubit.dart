import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../models/emergency_active_status.dart';
import '../../repositories/emergency_repository.dart';
import 'emergency_status_state.dart';

/// Call `fetch()` once when the Home screen (or the Emergency button)
/// opens — before allowing SOS / Join actions — and again after any action
/// that could change the user's active case (submit SOS, accept, resolve,
/// reject). Widgets across the app (SOS button, Join buttons, the
/// Emergency dashboard) should watch this cubit to decide what's enabled,
/// via [EmergencyActionRules].
class EmergencyStatusCubit extends Cubit<EmergencyStatusState> {
  EmergencyStatusCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const EmergencyStatusInitial());

  final EmergencyRepository _repository;

  Future<void> fetch() async {
    emit(const EmergencyStatusLoading());
    try {
      final status = await _repository.getMyActiveStatus();
      emit(EmergencyStatusLoaded(status));
    } on ApiException catch (e) {
      emit(EmergencyStatusError(e.message));
    } catch (_) {
      emit(const EmergencyStatusError('Could not check your emergency status.'));
    }
  }

  /// Convenience getter so other cubits/widgets don't have to pattern-match
  /// the state themselves.
  EmergencyActiveStatus? get currentOrNull {
    final s = state;
    return s is EmergencyStatusLoaded ? s.status : null;
  }
}