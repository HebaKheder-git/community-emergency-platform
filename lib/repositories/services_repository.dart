import 'dart:convert'; // NEW — jsonEncode for the availability field
import 'package:dio/dio.dart' show FormData; // NEW
import 'package:flutter/foundation.dart' show debugPrint;
import '../core/api_client.dart';
import '../core/api_exception.dart'; // NEW
import '../models/service.dart';
import '../core/debug_log.dart';

class ServicesRepository {
  ServicesRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<List<ServiceCategoryModel>> getCategories() async {
    const path = '/services/categories';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final result = _parseCategoryList(json);
    debugPrint('[ServicesRepository] GET $path -> parsed ${result.length} categories');
    return result;
  }

  Future<List<String>> getCities() async {
    const path = '/services/cities';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final raw = json['data'];
    final result = raw is List
        ? raw
            .map((e) {
              if (e is String) return e;
              if (e is Map && e['city'] != null) return e['city'].toString();
              return e.toString();
            })
            .where((c) => c.isNotEmpty)
            .toList()
        : <String>[];
    debugPrint('[ServicesRepository] GET $path -> parsed cities: $result');
    return result;
  }

  Future<ServicesListResult> getServicesByCity(String city) async {
    final path = '/services/cities/${Uri.encodeComponent(city)}/services';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final result = _parseServiceListResult(json);
    debugPrint(
        '[ServicesRepository] GET $path -> ${result.services.length} service(s), meta.context=${result.meta.context}');
    return result;
  }

  Future<ServicesListResult> getHomeGroupServices() async {
    const path = '/services/home';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final result = _parseServiceListResult(json);
    debugPrint(
        '[ServicesRepository] GET $path -> ${result.services.length} service(s), meta.context=${result.meta.context}, meta.groupName=${result.meta.groupName}');
    return result;
  }

  Future<ServicesListResult> getNearbyServices({
    required double latitude,
    required double longitude,
  }) async {
    final path = '/services?latitude=$latitude&longitude=$longitude';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final result = _parseServiceListResult(json);
    debugPrint(
        '[ServicesRepository] GET $path -> ${result.services.length} service(s), meta.context=${result.meta.context}');
    return result;
  }

  Future<ServicesListResult> getMyServices() async {
    const path = '/services/my';
    debugPrint('[ServicesRepository] GET $path');
    final json = await _api.get(path);
    logJson('[ServicesRepository] GET $path -> raw', json);
    final result = _parseServiceListResult(json);
    debugPrint('[ServicesRepository] GET $path -> ${result.services.length} service(s)');
    return result;
  }

  // NEW ────────────────────────────────────────────────────────────────
  // Submit / Update service (the flow that used to redirect to the
  // website). Both endpoints take multipart/form-data per the Postman
  // collection ("Submit Service (Pending)" / "Update / Resubmit Service"),
  // with `availability` sent as a single JSON-encoded string field, e.g.
  // [{"day":"sunday","from":"10:00","to":"18:00"}].

  String _encodeAvailability(List<AvailabilitySlot> slots) => jsonEncode(
        slots.map((s) => {'day': s.day, 'from': s.from, 'to': s.to}).toList(),
      );

  /// POST /services — submits a new service. Starts out `pending` review
  /// (enforced server-side; any trusted user may call this).
  Future<ServiceModel> submitService({
    required int categoryId,
    required String name,
    required double latitude,
    required double longitude,
    required String city,
    required String contactPhone,
    required List<AvailabilitySlot> availability,
  }) async {
    const path = '/services';
    final formData = FormData.fromMap({
      'category_id': categoryId.toString(),
      'name': name,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'city': city,
      'contact_phone': contactPhone,
      'availability': _encodeAvailability(availability),
    });
    debugPrint('[ServicesRepository] POST $path (multipart)');
    final json = await _api.postMultipart(path, formData);
    logJson('[ServicesRepository] POST $path -> raw', json);
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      final result = ServiceModel.fromJson(data);
      debugPrint('[ServicesRepository] POST $path -> id=${result.id} status=${result.status}');
      return result;
    }
    debugPrint('[ServicesRepository] POST $path -> unexpected response shape: $json');
    throw const ApiException('Unexpected response from server.');
  }

  /// PATCH /services/{id} — updates and resubmits a service for review.
  /// All fields are optional; only what changed needs to be sent.
  ///
  /// ASSUMPTION: sent as POST + `_method=PATCH` field spoofing, i.e. via
  /// [ApiClient.patchMultipart] — the same Laravel multipart-with-PATCH
  /// convention already used for "Edit Profile" (see the note on
  /// ApiClient.patchMultipart). Please confirm with Yosef; if the backend
  /// actually parses multipart on a literal PATCH request, switch
  /// ApiClient.patchMultipart itself to `_dio.patch` (one line) and both
  /// callers — this one and Edit Profile — pick that up automatically.
  Future<ServiceModel> updateService({
    required int serviceId,
    int? categoryId,
    String? name,
    double? latitude,
    double? longitude,
    String? city,
    String? contactPhone,
    List<AvailabilitySlot>? availability,
  }) async {
    final path = '/services/$serviceId';
    final fields = <String, dynamic>{
      if (categoryId != null) 'category_id': categoryId.toString(),
      if (name != null) 'name': name,
      if (latitude != null) 'latitude': latitude.toString(),
      if (longitude != null) 'longitude': longitude.toString(),
      if (city != null) 'city': city,
      if (contactPhone != null) 'contact_phone': contactPhone,
      if (availability != null) 'availability': _encodeAvailability(availability),
    };
    final formData = FormData.fromMap(fields);
    debugPrint('[ServicesRepository] PATCH $path (multipart) fields=${fields.keys}');
    final json = await _api.patchMultipart(path, formData);
    logJson('[ServicesRepository] PATCH $path -> raw', json);
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      final result = ServiceModel.fromJson(data);
      debugPrint('[ServicesRepository] PATCH $path -> id=${result.id} status=${result.status}');
      return result;
    }
    debugPrint('[ServicesRepository] PATCH $path -> unexpected response shape: $json');
    throw const ApiException('Unexpected response from server.');
  }
  // ────────────────────────────────────────────────────────────────────

  List<ServiceCategoryModel> _parseCategoryList(Map<String, dynamic> json) {
    final raw = json['data'];
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().map(ServiceCategoryModel.fromJson).toList();
    }
    debugPrint('[ServicesRepository] _parseCategoryList: unexpected shape, defaulting to []');
    return const [];
  }

  ServicesListResult _parseServiceListResult(Map<String, dynamic> json) {
    var raw = json['data'];
    if (raw is Map && raw['data'] is List) raw = raw['data']; // paginated shape
    final services = raw is List
        ? raw.whereType<Map<String, dynamic>>().map(ServiceModel.fromJson).toList()
        : <ServiceModel>[];
    if (raw is! List) {
      debugPrint('[ServicesRepository] _parseServiceListResult: unexpected data shape, defaulting to []');
    }
    final meta = ServicesListMeta.fromJson(json['meta'] as Map<String, dynamic>?);
    return ServicesListResult(services: services, meta: meta);
  }
}