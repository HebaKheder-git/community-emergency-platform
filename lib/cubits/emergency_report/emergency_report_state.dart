import '../../models/sos_report_result.dart';

enum EmergencyReportStatus {
  initial,
  submitting,
  success,
  activeCaseExists, // 422 — reporter already has an open emergency
  failure,
}

class EmergencyReportState {
  final EmergencyReportStatus status;
  final SosReportResult? result;
  final String? errorMessage;

  const EmergencyReportState._({required this.status, this.result, this.errorMessage});

  const EmergencyReportState.initial() : this._(status: EmergencyReportStatus.initial);
  const EmergencyReportState.submitting() : this._(status: EmergencyReportStatus.submitting);

  const EmergencyReportState.success(SosReportResult result)
      : this._(status: EmergencyReportStatus.success, result: result);

  const EmergencyReportState.activeCaseExists(String message)
      : this._(status: EmergencyReportStatus.activeCaseExists, errorMessage: message);

  const EmergencyReportState.failure(String message)
      : this._(status: EmergencyReportStatus.failure, errorMessage: message);
}