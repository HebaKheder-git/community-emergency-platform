import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../models/sos_report_result.dart';

class EmergencyRepository {
  EmergencyRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// POST /emergency/sos
  Future<SosReportResult> sendSos({
    required String caseType,
    String? customText,
    String? severity,
    required double lat,
    required double lng,
  }) async {
    final body = <String, dynamic>{
      'case_type': caseType,
      'location_lat': lat,
      'location_lng': lng,
      if (customText != null && customText.trim().isNotEmpty)
        'custom_text': customText.trim(),
      if (severity != null) 'severity': severity,
    };

    final response = await _apiClient.post('/emergency/sos', body: body);
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Unexpected response from server.');
    }
    return SosReportResult.fromJson(data);
  }
}