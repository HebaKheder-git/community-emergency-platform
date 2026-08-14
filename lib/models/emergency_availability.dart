/// Response shape for GET/PATCH /emergency/my-availability.
class EmergencyAvailability {
  final bool availableForEmergency;
  final bool willReceiveEmergencyAlerts;
  final bool hasActiveEmergency;
  final String activeRole;
  final int? activeEmergencyId;
  final bool canJoinOtherEmergencies;

  const EmergencyAvailability({
    required this.availableForEmergency,
    required this.willReceiveEmergencyAlerts,
    required this.hasActiveEmergency,
    required this.activeRole,
    required this.activeEmergencyId,
    required this.canJoinOtherEmergencies,
  });

  factory EmergencyAvailability.fromJson(Map<String, dynamic> json) {
    return EmergencyAvailability(
      availableForEmergency: json['available_for_emergency'] as bool? ?? false,
      willReceiveEmergencyAlerts: json['will_receive_emergency_alerts'] as bool? ?? false,
      hasActiveEmergency: json['has_active_emergency'] as bool? ?? false,
      activeRole: json['active_role'] as String? ?? 'NONE',
      activeEmergencyId: json['active_emergency_id'] as int?,
      canJoinOtherEmergencies: json['can_join_other_emergencies'] as bool? ?? true,
    );
  }

  EmergencyAvailability copyWith({bool? availableForEmergency}) {
    return EmergencyAvailability(
      availableForEmergency: availableForEmergency ?? this.availableForEmergency,
      willReceiveEmergencyAlerts: willReceiveEmergencyAlerts,
      hasActiveEmergency: hasActiveEmergency,
      activeRole: activeRole,
      activeEmergencyId: activeEmergencyId,
      canJoinOtherEmergencies: canJoinOtherEmergencies,
    );
  }
}