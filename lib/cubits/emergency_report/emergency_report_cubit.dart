import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/emergency_repository.dart';
import 'emergency_report_state.dart';

class EmergencyReportCubit extends Cubit<EmergencyReportState> {
  EmergencyReportCubit({EmergencyRepository? repository})
      : _repository = repository ?? EmergencyRepository(),
        super(const EmergencyReportState.initial());

  final EmergencyRepository _repository;

  Future<void> submit({
    required String caseType,
    String? customText,
    String? severity,
    required double lat,
    required double lng,
  }) async {
    emit(const EmergencyReportState.submitting());
    try {
      final result = await _repository.sendSos(
        caseType: caseType,
        customText: customText,
        severity: severity,
        lat: lat,
        lng: lng,
      );
      emit(EmergencyReportState.success(result));
    } on ApiException catch (e) {
      if (e.statusCode == 422) {
        emit(EmergencyReportState.activeCaseExists(e.message));
      } else {
        emit(EmergencyReportState.failure(e.message));
      }
    } catch (_) {
      emit(const EmergencyReportState.failure('Something went wrong. Please try again.'));
    }
  }

  /// Reset back to initial after the user dismisses an error, so the
  /// Submit button becomes tappable again without a stale error state.
  void reset() => emit(const EmergencyReportState.initial());
}