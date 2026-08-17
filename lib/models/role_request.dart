// lib/models/role_request.dart
//
// Maps a single item from the "Role Requests (Trusted)" endpoints
// (POST /role-requests, GET /role-requests/my).
//
// The backend endpoint is generic across role types (rescuer, group_admin,
// publisher, instructor, seller, provider) — this model just mirrors
// whatever role_type comes back, it doesn't restrict it.

class RoleRequest {
  final int id;
  final String roleType;
  final String status; // "pending" | "approved" | "rejected" (per backend)
  final String? rejectionReason;
  final String? reviewedAt;
  final String? createdAt;

  const RoleRequest({
    required this.id,
    required this.roleType,
    required this.status,
    this.rejectionReason,
    this.reviewedAt,
    this.createdAt,
  });

  bool get isPending => status == 'pending';

  factory RoleRequest.fromJson(Map<String, dynamic> json) {
    return RoleRequest(
      id: json['id'] as int,
      roleType: json['role_type'] as String,
      status: json['status'] as String,
      rejectionReason: json['rejection_reason'] as String?,
      reviewedAt: json['reviewed_at'] as String?,
      createdAt: json['created_at'] as String?,
    );
  }
}