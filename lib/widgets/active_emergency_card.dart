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
//
// CHANGED (revision 2) — this used to be a small, fixed-280px-wide card
// with the two action buttons squeezed into one Row. It's now a full-width
// "hero" card (caller wraps it in horizontal padding) with a large status
// icon and stacked, full-width buttons, matching the visual weight the SOS
// button used to have instead of feeling like an afterthought next to it.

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

  /// Pass null (not just a no-op callback) to hide the Re-ping button
  /// entirely — e.g. once the retry limit has been reached.
  final VoidCallback? onRetry;
  final VoidCallback onViewDetails;

  /// NEW — true when this would be the user's last usable re-ping (see
  /// `EmergencyActionRules.isLastRetryAttempt`). Shows a light-red warning
  /// inside the Re-ping button instead of letting the limit be hit as a
  /// surprise.
  final bool isLastAttempt;

  const ActiveEmergencyCard({
    super.key,
    required this.caseDetail,
    required this.isCreator,
    required this.onViewDetails,
    this.isRetrying = false,
    this.isLoading = false,
    this.onRetry,
    this.isLastAttempt = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const SizedBox(
        height: 260,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final statusColor =
        caseDetail != null ? emergencyStatusColor(caseDetail!.status) : AppColors.primaryRed;
    final showRetry = isCreator && onRetry != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.primaryRed.withOpacity(0.2), width: 1.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: statusColor.withOpacity(0.12), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(Icons.warning_rounded, color: statusColor, size: 42),
          ),
          const SizedBox(height: 18),
          Text(
            isCreator ? 'Your emergency is active' : "You're helping with an emergency",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark),
          ),
          const SizedBox(height: 10),
          if (caseDetail != null) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  caseDetail!.caseType.isEmpty ? 'Emergency case' : caseDetail!.caseType,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.textGrey),
                ),
                EmergencyStatusBadge(
                  label: emergencyStatusLabel(caseDetail!.status),
                  status: caseDetail!.status,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Reported ${timeAgo(caseDetail!.createdAt)}',
              style: const TextStyle(fontSize: 13, color: AppColors.textGrey),
            ),
          ] else
            const Text(
              "We'll keep you updated as it progresses.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.textGrey, height: 1.5),
            ),
          const SizedBox(height: 26),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onViewDetails,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('View Details', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
            ),
          ),
          if (showRetry) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              // CHANGED — was OutlinedButton.icon (a fixed icon+label Row,
              // no room for a second line). This is a plain OutlinedButton
              // with a Column child instead, so the "last attempt" warning
              // can render as a second line *inside* the button, per the
              // request, rather than as a separate caption below it.
              child: OutlinedButton(
                onPressed: isRetrying ? null : onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryRed,
                  side: const BorderSide(color: AppColors.primaryRed, width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isRetrying)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          const Icon(Icons.campaign_outlined, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          isRetrying ? 'Re-pinging…' : 'Re-ping for help',
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    if (isLastAttempt && !isRetrying) ...[
                      const SizedBox(height: 3),
                      Text(
                        'You have one last attempt remaining.',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryRed.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small icon button for the Home header, next to the notification bell,
/// that opens the 4-tab emergency dashboard.
///
/// CHANGED (revision 2) — was a white circle with a grey border, which
/// didn't match the notification bell. Now uses the same light-grey-fill /
/// dark-icon look the bell uses elsewhere in this screen (the avatar
/// circle next to it is `Color(0xFFEDEDED)`, so this reuses that). The red
/// dot is kept as a status indicator (it means something — you have an
/// active emergency — not just a style choice) but everything else is
/// grey/black now.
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
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFFEDEDED),
        ),
        child: Stack(
          children: [
            const Center(
              child: Icon(Icons.shield_outlined, color: AppColors.textDark, size: 20),
            ),
            if (hasActive)
              Positioned(
                right: 9,
                top: 9,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primaryRed,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}