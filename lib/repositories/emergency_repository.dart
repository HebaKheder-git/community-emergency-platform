import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../models/emergency_active_status.dart';
import '../models/emergency_case.dart';
import '../models/emergency_paginated_response.dart';
import '../core/debug_log.dart';

class EmergencyRepository {
  EmergencyRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// POST /emergency/sos
  Future<EmergencyCase> submitSos({
    required String caseType,
    String? customText,
    String? severity,
    required double locationLat,
    required double locationLng,
  }) async {
    final body = <String, dynamic>{
      'case_type': caseType,
      'location_lat': locationLat,
      'location_lng': locationLng,
      if (customText != null && customText.trim().isNotEmpty)
        'custom_text': customText.trim(),
      if (severity != null) 'severity': severity,
    };

    final response = await _apiClient.post('/emergency/sos', body: body);
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Unexpected response from server.');
    }
    return EmergencyCase.fromJson(data);
  }

  Future<EmergencyCase?> getMyCase() async {
    try {
      final json = await _apiClient.get('/emergency/my-case');
      final data = json['data'];
      if (data == null) return null;
      return EmergencyCase.fromJson(data as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<EmergencyCase> retryMyCase() async {
    final json = await _apiClient.post('/emergency/my-case/retry');
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<EmergencyCase> resolveMyCase() async {
    final json = await _apiClient.post('/emergency/my-case/resolve');
    logJson('[EmergencyRepository] resolveMyCase -> json', json);
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// Shared detail endpoint — works no matter whether you created, joined,
  /// or were only invited to this case. Read-only, doesn't mark anything
  /// as read (unlike the rescue-requests detail endpoint below).
  Future<EmergencyCase> getCaseDetail(int emergencyId) async {
    final json = await _apiClient.get('/emergency/cases/$emergencyId');
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// Resolve as reporter (case closes immediately) OR as participant
  /// (marks *your* participation resolved only — the case fully closes once
  /// every participant has resolved). The backend decides which behavior
  /// applies based on who's calling; the client just hits the same URL.
  Future<EmergencyCase> resolveCase(int emergencyId) async {
    final json = await _apiClient.post('/emergency/cases/$emergencyId/resolve');
    logJson('[EmergencyRepository] resolveCase -> json', json);
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------
  // 02 — Active Status
  // ---------------------------------------------------------------------

  Future<EmergencyActiveStatus> getMyActiveStatus() async {
    final json = await _apiClient.get('/emergency/my-active-status');
    return EmergencyActiveStatus.fromJson(json['data'] as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------
  // 03 / 04 / 06 — My Reports / My Participations / Explore
  // (identical shape: paginated list + status / status_group filters)
  // ---------------------------------------------------------------------

  Future<EmergencyPaginatedResponse> getMyReports({
    String? status,
    String? statusGroup,
    int page = 1,
    int perPage = 15,
  }) =>
      _getList('/emergency/my-reports', status: status, statusGroup: statusGroup, page: page, perPage: perPage);

  Future<EmergencyPaginatedResponse> getMyParticipations({
    String? status,
    String? statusGroup,
    int page = 1,
    int perPage = 15,
  }) =>
      _getList('/emergency/my-participations',
          status: status, statusGroup: statusGroup, page: page, perPage: perPage);

  Future<EmergencyPaginatedResponse> getExplore({
    String? status,
    String? statusGroup,
    int page = 1,
    int perPage = 15,
  }) =>
      _getList('/emergency/explore', status: status, statusGroup: statusGroup, page: page, perPage: perPage);

  // ---------------------------------------------------------------------
  // 05 — Rescue Requests (inbox)
  // ---------------------------------------------------------------------

  Future<EmergencyPaginatedResponse> getRescueRequests({
    String? status,
    String? statusGroup,
    bool? pending,
    int page = 1,
    int perPage = 15,
  }) =>
      _getList(
        '/emergency/rescue-requests',
        status: status,
        statusGroup: statusGroup,
        page: page,
        perPage: perPage,
        extra: {if (pending != null) 'pending': pending ? 1 : 0},
      );

  /// Side effect (per Yosef): opening this marks the notification as read.
  Future<EmergencyCase> getRescueRequestDetail(int emergencyId) async {
    final json = await _apiClient.get('/emergency/rescue-requests/$emergencyId');
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<EmergencyCase> acceptRescueRequest(int emergencyId) async {
    final json = await _apiClient.post('/emergency/rescue-requests/$emergencyId/accept');
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<EmergencyCase> rejectRescueRequest(int emergencyId) async {
    final json = await _apiClient.post('/emergency/rescue-requests/$emergencyId/reject');
    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------
  // internals
  // ---------------------------------------------------------------------

  Future<EmergencyPaginatedResponse> _getList(
    String path, {
    String? status,
    String? statusGroup,
    int page = 1,
    int perPage = 15,
    Map<String, dynamic> extra = const {},
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'per_page': perPage,
      if (status != null) 'status': status,
      if (statusGroup != null) 'status_group': statusGroup,
      ...extra,
    };
    final json = await _apiClient.get('$path${_queryString(query)}');
    return EmergencyPaginatedResponse.fromJson(json);
  }

  String _queryString(Map<String, dynamic> params) {
    if (params.isEmpty) return '';
    final parts = params.entries
        .where((e) => e.value != null)
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}');
    return '?${parts.join('&')}';
  }

}
















/// Everything under `/emergency/*`.
///
/// NOTE: `submitSos()` almost certainly already exists in your project
/// since SOS submission is already wired up and working. Keep your
/// existing implementation and just copy the *new* methods below into your
/// current file (everything except `submitSos`). The version here is a
/// reasonable default in case you'd rather replace it / compare.
//class EmergencyRepository {
//  EmergencyRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();
//
//  final ApiClient _apiClient;
//
//  // ---------------------------------------------------------------------
//  // 01 — SOS / My Case
//  // ---------------------------------------------------------------------
//
//  //Future<EmergencyCase> submitSos({
//  //  required String caseType,
//    //required double locationLat,
//  //  required double locationLng,
//  //  String? severity,
//  //  String? customText,
//  //}) async {
//  //  final json = await _apiClient.post('/emergency/sos', body: {
//  //    'case_type': caseType,
//  //    'location_lat': locationLat,
//  //    'location_lng': locationLng,
//  //    if (severity != null) 'severity': severity,
//  //    if (customText != null) 'custom_text': customText,
//  //  });
//  //  return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  //}
//
//  /// Returns null when the user has no active case (backend responds 404
//  /// with `{ message, data: null }`, not an error_code).
//  Future<EmergencyCase?> getMyCase() async {
//    try {
//      final json = await _apiClient.get('/emergency/my-case');
//      final data = json['data'];
//      if (data == null) return null;
//      return EmergencyCase.fromJson(data as Map<String, dynamic>);
//    } on ApiException catch (e) {
//      if (e.statusCode == 404) return null;
//      rethrow;
//    }
//  }
//
//  Future<EmergencyCase> retryMyCase() async {
//    final json = await _apiClient.post('/emergency/my-case/retry');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  Future<EmergencyCase> resolveMyCase() async {
//    final json = await _apiClient.post('/emergency/my-case/resolve');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  /// Shared detail endpoint — works no matter whether you created, joined,
//  /// or were only invited to this case. Read-only, doesn't mark anything
//  /// as read (unlike the rescue-requests detail endpoint below).
//  Future<EmergencyCase> getCaseDetail(int emergencyId) async {
//    final json = await _apiClient.get('/emergency/cases/$emergencyId');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  /// Resolve as reporter (case closes immediately) OR as participant
//  /// (marks *your* participation resolved only — the case fully closes once
//  /// every participant has resolved). The backend decides which behavior
//  /// applies based on who's calling; the client just hits the same URL.
//  Future<EmergencyCase> resolveCase(int emergencyId) async {
//    final json = await _apiClient.post('/emergency/cases/$emergencyId/resolve');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  // ---------------------------------------------------------------------
//  // 02 — Active Status
//  // ---------------------------------------------------------------------
//
//  Future<EmergencyActiveStatus> getMyActiveStatus() async {
//    final json = await _apiClient.get('/emergency/my-active-status');
//    return EmergencyActiveStatus.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  // ---------------------------------------------------------------------
//  // 03 / 04 / 06 — My Reports / My Participations / Explore
//  // (identical shape: paginated list + status / status_group filters)
//  // ---------------------------------------------------------------------
//
//  Future<EmergencyPaginatedResponse> getMyReports({
//    String? status,
//    String? statusGroup,
//    int page = 1,
//    int perPage = 15,
//  }) =>
//      _getList('/emergency/my-reports', status: status, statusGroup: statusGroup, page: page, perPage: perPage);
//
//  Future<EmergencyPaginatedResponse> getMyParticipations({
//    String? status,
//    String? statusGroup,
//    int page = 1,
//    int perPage = 15,
//  }) =>
//      _getList('/emergency/my-participations',
//          status: status, statusGroup: statusGroup, page: page, perPage: perPage);
//
//  Future<EmergencyPaginatedResponse> getExplore({
//    String? status,
//    String? statusGroup,
//    int page = 1,
//    int perPage = 15,
//  }) =>
//      _getList('/emergency/explore', status: status, statusGroup: statusGroup, page: page, perPage: perPage);
//
//  // ---------------------------------------------------------------------
//  // 05 — Rescue Requests (inbox)
//  // ---------------------------------------------------------------------
//
//  Future<EmergencyPaginatedResponse> getRescueRequests({
//    String? status,
//    String? statusGroup,
//    bool? pending,
//    int page = 1,
//    int perPage = 15,
//  }) =>
//      _getList(
//        '/emergency/rescue-requests',
//        status: status,
//        statusGroup: statusGroup,
//        page: page,
//        perPage: perPage,
//        extra: {if (pending != null) 'pending': pending ? 1 : 0},
//      );
//
//  /// Side effect (per Yosef): opening this marks the notification as read.
//  Future<EmergencyCase> getRescueRequestDetail(int emergencyId) async {
//    final json = await _apiClient.get('/emergency/rescue-requests/$emergencyId');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  Future<EmergencyCase> acceptRescueRequest(int emergencyId) async {
//    final json = await _apiClient.post('/emergency/rescue-requests/$emergencyId/accept');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  Future<EmergencyCase> rejectRescueRequest(int emergencyId) async {
//    final json = await _apiClient.post('/emergency/rescue-requests/$emergencyId/reject');
//    return EmergencyCase.fromJson(json['data'] as Map<String, dynamic>);
//  }
//
//  // ---------------------------------------------------------------------
//  // internals
//  // ---------------------------------------------------------------------
//
//  Future<EmergencyPaginatedResponse> _getList(
//    String path, {
//    String? status,
//    String? statusGroup,
//    int page = 1,
//    int perPage = 15,
//    Map<String, dynamic> extra = const {},
//  }) async {
//    final query = <String, dynamic>{
//      'page': page,
//      'per_page': perPage,
//      if (status != null) 'status': status,
//      if (statusGroup != null) 'status_group': statusGroup,
//      ...extra,
//    };
//    final json = await _apiClient.get('$path${_queryString(query)}');
//    return EmergencyPaginatedResponse.fromJson(json);
//  }
//
//  String _queryString(Map<String, dynamic> params) {
//    if (params.isEmpty) return '';
//    final parts = params.entries
//        .where((e) => e.value != null)
//        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}');
//    return '?${parts.join('&')}';
//  }
//}