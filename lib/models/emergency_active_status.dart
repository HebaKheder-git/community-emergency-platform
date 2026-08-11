import 'package:equatable/equatable.dart';

enum ActiveRole { creator, participant, none }

ActiveRole activeRoleFromString(String? value) {
  switch (value) {
    case 'CREATOR':
      return ActiveRole.creator;
    case 'PARTICIPANT':
      return ActiveRole.participant;
    default:
      return ActiveRole.none;
  }
}

/// `GET /emergency/my-active-status` — call this first, before showing the
/// SOS button or loading any of the three tabs, so the UI never offers an
/// action the backend will reject with USER_HAS_ACTIVE_EMERGENCY.
class EmergencyActiveStatus extends Equatable {
  final bool hasActiveEmergency;
  final ActiveRole activeRole;
  final int? activeEmergencyId;
  final bool canJoinOtherEmergencies;

  const EmergencyActiveStatus({
    required this.hasActiveEmergency,
    required this.activeRole,
    required this.canJoinOtherEmergencies,
    this.activeEmergencyId,
  });

  factory EmergencyActiveStatus.fromJson(Map<String, dynamic> json) => EmergencyActiveStatus(
        hasActiveEmergency: json['has_active_emergency'] as bool? ?? false,
        activeRole: activeRoleFromString(json['active_role'] as String?),
        activeEmergencyId:
            json['active_emergency_id'] == null ? null : (json['active_emergency_id'] as num).toInt(),
        canJoinOtherEmergencies: json['can_join_other_emergencies'] as bool? ?? true,
      );

  factory EmergencyActiveStatus.none() => const EmergencyActiveStatus(
        hasActiveEmergency: false,
        activeRole: ActiveRole.none,
        canJoinOtherEmergencies: true,
      );

  @override
  List<Object?> get props => [hasActiveEmergency, activeRole, activeEmergencyId, canJoinOtherEmergencies];
}