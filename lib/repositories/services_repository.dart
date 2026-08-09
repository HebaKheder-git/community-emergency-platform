import 'package:flutter/foundation.dart' show debugPrint;
import '../core/api_client.dart';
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