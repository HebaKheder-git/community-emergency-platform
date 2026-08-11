import 'emergency_case.dart';

class EmergencyPaginatedResponse {
  final List<EmergencyCase> data;
  final PaginationMeta meta;
  const EmergencyPaginatedResponse({required this.data, required this.meta});

  factory EmergencyPaginatedResponse.fromJson(Map<String, dynamic> json) {
    final list = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => EmergencyCase.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = PaginationMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return EmergencyPaginatedResponse(data: list, meta: meta);
  }
}