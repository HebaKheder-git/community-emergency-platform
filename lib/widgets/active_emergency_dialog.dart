import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'primary_button.dart';

/// Shown when POST /emergency/sos returns 422 because the reporter already
/// has an open emergency case. Mirrors [EmergencySubmittedDialog]'s layout
/// so the two feel like the same design language, just warning-toned.
class ActiveEmergencyDialog extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const ActiveEmergencyDialog({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.primaryRed,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.priority_high, color: Colors.white, size: 38),
            ),
            const SizedBox(height: 22),
            const Text(
              'You already have an active emergency',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: AppColors.textDark, height: 1.4),
            ),
            const SizedBox(height: 26),
            PrimaryButton(label: 'Got it', onPressed: onDismiss),
          ],
        ),
      ),
    );
  }
}