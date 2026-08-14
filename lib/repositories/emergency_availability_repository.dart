import '../core/api_client.dart';
import '../models/emergency_availability.dart';

class EmergencyAvailabilityRepository {
  EmergencyAvailabilityRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  static const _path = '/emergency/my-availability';

  Future<EmergencyAvailability> getMyAvailability() async {
    final json = await _apiClient.get(_path);
    return EmergencyAvailability.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// Same endpoint handles both enable/disable — just send the new value.
  Future<EmergencyAvailability> setAvailability(bool value) async {
    final json = await _apiClient.patch(
      _path,
      body: {'available_for_emergency': value},
    );
    return EmergencyAvailability.fromJson(json['data'] as Map<String, dynamic>);
  }
}