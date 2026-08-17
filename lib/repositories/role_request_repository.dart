// lib/repositories/role_request_repository.dart
//
// Talks to the "Role Requests (Trusted)" endpoints:
//   POST /role-requests       — submit a request for a new role
//   GET  /role-requests/my    — list the caller's own requests + status
//
// The backend endpoint accepts role_type: rescuer | group_admin |
// publisher | instructor | seller | provider, but the app currently only
// exposes the Rescuer flow (Settings → "Apply to become a rescuer"), so
// this repo is intentionally scoped to that — add a generic submitRequest
// if/when other role types get their own UI entry point.

import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../models/role_request.dart';

class RoleRequestRepository {
  RoleRequestRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  static const String rescuerRoleType = 'rescuer';

  /// Submits a rescuer role request. Throws [ApiException] on failure,
  /// including the backend's 422 "already have a pending request" case —
  /// callers should show `e.message` to the user.
  Future<RoleRequest> submitRescuerRequest({
    required String submittedDocs,
    int? yearsExperience,
    String? specialization,
  }) async {
    final metadata = <String, dynamic>{
      if (yearsExperience != null) 'years_experience': yearsExperience,
      if (specialization != null && specialization.isNotEmpty)
        'specialization': specialization,
    };

    final response = await _apiClient.post(
      '/role-requests',
      body: {
        'role_type': rescuerRoleType,
        'submitted_docs': submittedDocs,
        if (metadata.isNotEmpty) 'metadata': metadata,
      },
    );

    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return RoleRequest.fromJson(data);
    }
    throw const ApiException('Unexpected response from server.');
  }

  Future<List<RoleRequest>> getMyRoleRequests() async {
    final response = await _apiClient.get('/role-requests/my');
    final data = response['data'];
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(RoleRequest.fromJson)
          .toList();
    }
    return const [];
  }

  /// Convenience for callers that just need to know "do I already have a
  /// pending rescuer request?" without pulling in the full list.
  Future<RoleRequest?> getPendingRescuerRequest() async {
    final requests = await getMyRoleRequests();
    for (final request in requests) {
      if (request.roleType == rescuerRoleType && request.isPending) {
        return request;
      }
    }
    return null;
  }
}