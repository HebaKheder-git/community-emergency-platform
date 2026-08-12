import '../models/emergency_active_status.dart';
import '../models/emergency_case.dart';

/// Implements the "Action Buttons Control" + "Active State Lock" rules from
/// the spec in one place, so every screen (rescue-requests inbox, explore,
/// case detail) enables/disables Join the same way and shows the same
/// warning text.
class EmergencyActionRules {
  EmergencyActionRules._();

  static bool canJoin(EmergencyCase case_, EmergencyActiveStatus? activeStatus) {
    if (case_.isClosed) return false; // FINISHED
    if (case_.isCompletedQuota) return false; // CAPACITY_REACHED
    if (case_.userRelation.isCreator || case_.userRelation.isParticipant) return false;
    if (activeStatus != null && !activeStatus.canJoinOtherEmergencies) return false;
    return true; // NEW / IN_PROGRESS and the user is free to join
  }

  /// Human-readable reason the Join button is disabled, or null if it's
  /// enabled. This is the "clear explanatory warning message" the spec
  /// asks for.
  static String? joinDisabledReason(EmergencyCase case_, EmergencyActiveStatus? activeStatus) {
    if (case_.isClosed) return 'This case is finished.';
    if (case_.isCompletedQuota) {
      return 'The required number of rescuers has already been reached.';
    }
    if (case_.userRelation.isCreator) return 'This is your own report.';
    if (case_.userRelation.isParticipant) return 'You already joined this case.';
    if (activeStatus != null && !activeStatus.canJoinOtherEmergencies) {
      return activeStatus.activeRole == ActiveRole.creator
          ? 'You already have an active emergency report. Resolve it before joining another.'
          : 'You are already participating in an active case. Finish it before joining another.';
    }
    return null;
  }

  /// Retry ("re-ping") is only for the reporter's own open case, under the
  /// MAX_RETRIES cap (3, per Yosef — used as a fallback if the backend
  /// hasn't sent `max_retries` yet, e.g. right after SOS submission).
  static bool canRetry(EmergencyCase case_) {
    if (case_.isClosed) return false;
    if (case_.canRetry != null) return case_.canRetry!;
    return (case_.retryCount ?? 0) < (case_.maxRetries ?? 3);
  }

  /// NEW — how many re-pings are left before the next attempt hits
  /// EMERGENCY_RETRY_LIMIT_REACHED, using the same default cap of 3 that
  /// [canRetry] falls back to.
  static int remainingRetries(EmergencyCase case_) {
    final max = case_.maxRetries ?? 3;
    final used = case_.retryCount ?? 0;
    final remaining = max - used;
    return remaining < 0 ? 0 : remaining;
  }

  /// NEW — true right before the user's last available re-ping, i.e. the
  /// Re-ping button is still enabled but this is the last tap that will
  /// work. Backs the in-button warning on the active-case card and the
  /// case detail screen.
  static bool isLastRetryAttempt(EmergencyCase case_) =>
      canRetry(case_) && remainingRetries(case_) == 1;
}