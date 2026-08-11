// lib/widgets/emergency_case_tile.dart
//
// NEW — reusable list row for any screen that shows a list of
// EmergencyCase objects (My Reports / My Participations / Explore /
// Received Requests). Keeps that list styling consistent in one place.
// [trailing] lets the Received Requests tab swap the chevron for
// Accept/Reject buttons without needing its own tile widget.

import 'package:flutter/material.dart';
import '../models/emergency_case.dart';
import '../theme/app_theme.dart';
import 'emergency_status_widgets.dart';

class EmergencyCaseTile extends StatelessWidget {
  final EmergencyCase caseData;
  final VoidCallback? onTap;
  final Widget? trailing;

  const EmergencyCaseTile({
    super.key,
    required this.caseData,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            caseData.caseType.isEmpty ? 'Emergency case' : caseData.caseType,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        EmergencyStatusBadge(
                          label: emergencyStatusLabel(caseData.status),
                          status: caseData.status,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.access_time, size: 14, color: AppColors.textGrey),
                        const SizedBox(width: 4),
                        Text(
                          timeAgo(caseData.createdAt),
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                        ),
                        if (caseData.reporter != null) ...[
                          const SizedBox(width: 10),
                          const Icon(Icons.person_outline, size: 14, color: AppColors.textGrey),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              caseData.reporter!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ?? const Icon(Icons.chevron_right, color: AppColors.textGrey),
            ],
          ),
        ),
      ),
    );
  }
}