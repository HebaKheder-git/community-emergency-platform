// lib/widgets/emergency_status_widgets.dart
//
// NEW — small shared pieces used across the emergency dashboard + case
// detail/tracking screen: a status color/label mapping, a colored status
// pill, a row of status filter chips (New / In Progress / Capacity
// Reached / Finished / All), and a simple linear progress tracker.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../cubits/emergency_list/emergency_list_state.dart';
import '../core/server_time.dart' show parseServerDateTime;

/// Maps a raw backend `status` string to a display color.
///
/// CHANGED (revision 3) — `new` and `in_progress` swapped colors. `new`
/// (just reported, most urgent, nobody's on it yet) now gets the warm
/// amber/orange tone; `in_progress` (someone's actively handling it) gets
/// the blue that used to sit on `new`, matching the common "blue = active
/// work under way" convention (e.g. Jira-style boards). Blue read as a
/// neutral "info" color for the most urgent state, which didn't fit.
Color emergencyStatusColor(String status) {
  switch (status) {
    case 'new':
      return const Color(0xFFF2994A); // amber/orange — urgent, unclaimed
    case 'in_progress':
      return const Color(0xFF2F80ED); // blue — actively being handled
    case 'completed_quota':
      return const Color(0xFF9B51E0); // purple
    case 'resolved':
      return const Color(0xFF27AE60); // green
    case 'false':
      return const Color(0xFF828282); // grey
    default:
      return AppColors.textGrey;
  }
}

/// Maps a raw backend `status` string to a human-readable label.
String emergencyStatusLabel(String status) {
  switch (status) {
    case 'new':
      return 'New';
    case 'in_progress':
      return 'In Progress';
    case 'completed_quota':
      return 'Capacity Reached';
    case 'resolved':
      return 'Resolved';
    case 'false':
      return 'Cancelled by Admin'; // CHANGED — was 'False Alarm'
    default:
      return status.isEmpty ? 'Unknown' : status;
  }
}

/// Rough "x ago" formatting. Deliberately avoids the `intl` package since
/// we don't know whether it's already a project dependency.
String timeAgo(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final parsed = parseServerDateTime(iso);
  if (parsed == null) return iso;
  final diff = DateTime.now().difference(parsed);
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${parsed.day}/${parsed.month}/${parsed.year}';
}

/// Small colored pill showing a case's status, reused by the list tiles
/// and the case detail screen.
class EmergencyStatusBadge extends StatelessWidget {
  final String label;
  final String status;

  const EmergencyStatusBadge({super.key, required this.label, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = emergencyStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

/// NEW — a single grey-text-with-underline chip, turning
/// `AppColors.primaryRed` (text + underline) when selected. This is the
/// building block for [EmergencyFilterChips] below, and is also used
/// directly for two-option toggles like Received Requests' Pending/All,
/// so every secondary filter in the app looks the same.
class EmergencyUnderlineChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const EmergencyUnderlineChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primaryRed : AppColors.textGrey;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Container(height: 2, width: double.infinity, color: color.withOpacity(selected ? 1 : 0.4)),
          ],
        ),
      ),
    );
  }
}

/// Horizontal row of status filter chips backed directly by
/// [EmergencyStatusFilter] (All / New / In Progress / Capacity Reached /
/// Finished) — the same enum `EmergencyListCubit` already expects.
///
/// CHANGED (revision 2) — was a row of filled `ChoiceChip`s (pill
/// background + border). That read as heavier than a secondary filter
/// row needs to be, so this is now plain text with a thin underline —
/// grey by default, `AppColors.primaryRed` for both text and underline
/// when selected. (Revision 3: the per-chip visual moved out into
/// [EmergencyUnderlineChip] so the Received Requests Pending/All toggle
/// can reuse the exact same look.)
class EmergencyFilterChips extends StatelessWidget {
  final EmergencyStatusFilter selected;
  final ValueChanged<EmergencyStatusFilter> onChanged;

  const EmergencyFilterChips({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: EmergencyStatusFilter.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 20),
        itemBuilder: (context, index) {
          final filter = EmergencyStatusFilter.values[index];
          return EmergencyUnderlineChip(
            label: filter.label,
            selected: filter == selected,
            onTap: () => onChanged(filter),
          );
        },
      ),
    );
  }
}

/// Simple linear "New → In Progress → Capacity Reached → Resolved"
/// tracker for the case detail screen. Callers should show a dedicated
/// "False Alarm" banner instead of this widget when `status == 'false'`,
/// since that's a terminal branch rather than a step on this line.
class EmergencyProgressTracker extends StatelessWidget {
  final String status;

  const EmergencyProgressTracker({super.key, required this.status});

  static const _steps = ['new', 'in_progress', 'completed_quota', 'resolved'];
  static const _labels = ['Reported', 'In Progress', 'Capacity Reached', 'Resolved'];

  @override
  Widget build(BuildContext context) {
    final currentIndex = _steps.indexOf(status);
    final effectiveIndex = currentIndex == -1 ? 0 : currentIndex;

    return Row(
      children: List.generate(_steps.length * 2 - 1, (i) {
        if (i.isOdd) {
          final connectorDone = (i ~/ 2) < effectiveIndex;
          return Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.only(bottom: 20),
              color: connectorDone ? AppColors.primaryRed : AppColors.borderGrey,
            ),
          );
        }
        final stepIndex = i ~/ 2;
        final isDone = stepIndex <= effectiveIndex;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone ? AppColors.primaryRed : Colors.white,
                border: Border.all(
                  color: isDone ? AppColors.primaryRed : AppColors.borderGrey,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: isDone
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : Text('${stepIndex + 1}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 62,
              child: Text(
                _labels[stepIndex],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: isDone ? AppColors.textDark : AppColors.textGrey,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}