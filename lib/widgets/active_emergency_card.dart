// lib/widgets/active_emergency_card.dart
//
// NEW — replaces the SOS button on the Home tab whenever the signed-in
// user already has an active emergency, per the "Active State Lock" rule
// (see EmergencyActionRules). Two flavors, picked by [isCreator]:
//   - creator flow: shows the case summary + a "Re-ping" retry button,
//     backed by EmergencyReportCubit (GET/POST /emergency/my-case[/retry]).
//   - participant flow: a lighter card, since there's no "my-case" style
//     endpoint for a case you only joined — full details are one tap away
//     via "View Details" (EmergencyCaseDetailScreen).

import 'package:flutter/material.dart';
import '../models/emergency_case.dart';
import '../theme/app_theme.dart';
import 'emergency_status_widgets.dart';

class ActiveEmergencyCard extends StatelessWidget {
  /// Full case details — only ever populated for the CREATOR flow. Null
  /// while that's still loading, or for the participant flow (where we
  /// intentionally don't fetch the full case just for this card).
  final EmergencyCase? caseDetail;
  final bool isCreator;
  final bool isRetrying;
  final bool isLoading;
  final VoidCallback? onRetry;
  final VoidCallback onViewDetails;

  const ActiveEmergencyCard({
    super.key,
    required this.caseDetail,
    required this.isCreator,
    required this.onViewDetails,
    this.isRetrying = false,
    this.isLoading = false,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const SizedBox(
        width: 230,
        height: 230,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Container(
      width: 280,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.primaryRed.withOpacity(0.25), width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primaryRed.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.warning_rounded, color: AppColors.primaryRed, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isCreator ? 'Your emergency is active' : "You're helping with an emergency",
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (caseDetail != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    caseDetail!.caseType.isEmpty ? 'Emergency case' : caseDetail!.caseType,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textDark),
                  ),
                ),
                EmergencyStatusBadge(
                  label: emergencyStatusLabel(caseDetail!.status),
                  status: caseDetail!.status,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Reported ${timeAgo(caseDetail!.createdAt)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
            ),
            const SizedBox(height: 18),
          ] else ...[
            const Text(
              "We'll keep you updated as it progresses.",
              style: TextStyle(fontSize: 13, color: AppColors.textGrey, height: 1.5),
            ),
            const SizedBox(height: 18),
          ],
          Row(
            children: [
              if (isCreator && onRetry != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isRetrying ? null : onRetry,
                    icon: isRetrying
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.campaign_outlined, size: 18),
                    label: Text(isRetrying ? 'Re-pinging…' : 'Re-ping'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryRed,
                      side: const BorderSide(color: AppColors.primaryRed),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: onViewDetails,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('View Details'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Small icon button for the Home header, next to the notification bell,
/// that opens the 4-tab emergency dashboard. Shows a red dot while the
/// user has an active emergency so it doubles as a status indicator.
class EmergencyStatusIconButton extends StatelessWidget {
  final bool hasActive;
  final VoidCallback onTap;

  const EmergencyStatusIconButton({super.key, required this.hasActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: AppColors.borderGrey, width: 1.5),
        ),
        child: Stack(
          children: [
            const Center(
              child: Icon(Icons.shield_outlined, color: AppColors.textDark, size: 20),
            ),
            if (hasActive)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.primaryRed),
                ),
              ),
          ],
        ),
      ),
    );
  }
}