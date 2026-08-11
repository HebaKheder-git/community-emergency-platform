// lib/screens/emergency_case_detail_screen.dart
//
// NEW — "track the progress of an emergency case" screen. Reachable from
// any of the dashboard's four tabs and from the Home screen's active-case
// card. Shows a status tracker, the case's info, a chat shortcut (when
// `chat_access` is true), and — for whoever is allowed to act on this
// specific case — a Resolve button (and, for the reporter's own still-open
// case, a Re-ping/retry button too).

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../core/emergency_action_rules.dart';
import '../cubits/emergency_case_detail/emergency_case_detail_cubit.dart';
import '../cubits/emergency_case_detail/emergency_case_detail_state.dart';
import '../widgets/emergency_status_widgets.dart';
import '../widgets/primary_button.dart';
import 'community_chat_screen.dart';

class EmergencyCaseDetailScreen extends StatelessWidget {
  final int emergencyId;

  /// Pass true when this case was opened from the Received Requests inbox
  /// — see EmergencyCaseDetailCubit.load for why that changes which
  /// endpoint gets hit.
  final bool markAsRead;

  const EmergencyCaseDetailScreen({
    super.key,
    required this.emergencyId,
    this.markAsRead = false,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => EmergencyCaseDetailCubit()..load(emergencyId, markAsRead: markAsRead),
      child: _CaseDetailView(emergencyId: emergencyId),
    );
  }
}

class _CaseDetailView extends StatelessWidget {
  final int emergencyId;
  const _CaseDetailView({required this.emergencyId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F0F0),
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textDark,
        title: const Text(
          'Case Details',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.textDark),
        ),
      ),
      body: BlocBuilder<EmergencyCaseDetailCubit, EmergencyCaseDetailState>(
        builder: (context, state) {
          if (state is EmergencyCaseDetailLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is EmergencyCaseDetailError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textGrey),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => context.read<EmergencyCaseDetailCubit>().load(emergencyId),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final loaded = state as EmergencyCaseDetailLoaded;
          final case_ = loaded.caseDetail;
          final canAct = !case_.isClosed &&
              (case_.userRelation.isCreator || case_.userRelation.isParticipant);
          final canRetry = case_.userRelation.isCreator && EmergencyActionRules.canRetry(case_);

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            children: [
              if (case_.isFalseAlarm)
                _Banner(
                  color: Colors.grey.shade600,
                  icon: Icons.info_outline,
                  text: 'This report was marked as a false alarm.',
                )
              else
                Center(child: EmergencyProgressTracker(status: case_.status)),

              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            case_.caseType.isEmpty ? 'Emergency Case' : case_.caseType,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark),
                          ),
                        ),
                        EmergencyStatusBadge(label: emergencyStatusLabel(case_.status), status: case_.status),
                      ],
                    ),
                    if (case_.customText != null && case_.customText!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        case_.customText!,
                        style: const TextStyle(color: AppColors.textGrey, fontSize: 14, height: 1.5),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Divider(color: AppColors.borderGrey, height: 1),
                    const SizedBox(height: 14),
                    _InfoRow(
                      icon: Icons.warning_amber_rounded,
                      label: 'Severity',
                      value: case_.severity.isEmpty ? 'N/A' : case_.severity,
                    ),
                    if (case_.reporter != null)
                      _InfoRow(icon: Icons.person_outline, label: 'Reported by', value: case_.reporter!.name),
                    if (case_.group != null)
                      _InfoRow(icon: Icons.groups_outlined, label: 'Group', value: case_.group!.name),
                    if (case_.locationLat != null && case_.locationLng != null)
                      _InfoRow(
                        icon: Icons.location_on_outlined,
                        label: 'Location',
                        value:
                            '${case_.locationLat!.toStringAsFixed(5)}, ${case_.locationLng!.toStringAsFixed(5)}',
                      ),
                    if (case_.requiredRescuers != null)
                      _InfoRow(
                        icon: Icons.groups_3_outlined,
                        label: 'Responders',
                        value: '${case_.participationsCount ?? 0} / ${case_.requiredRescuers}',
                      ),
                    if (case_.createdAt != null)
                      _InfoRow(icon: Icons.access_time, label: 'Reported', value: timeAgo(case_.createdAt)),
                    if ((case_.retryCount ?? 0) > 0)
                      _InfoRow(
                        icon: Icons.campaign_outlined,
                        label: 'Re-pinged',
                        value: '${case_.retryCount} time(s)',
                      ),
                  ],
                ),
              ),

              if (case_.chatAccess == true) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  // NOTE: this opens the general community chat since
                  // there isn't yet a case-scoped chat route in the
                  // screens we have — swap this out once one exists.
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CommunityChatScreen()),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text('Open Chat'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: AppColors.textDark,
                    side: const BorderSide(color: AppColors.borderGrey),
                  ),
                ),
              ],

              if (canAct) ...[
                const SizedBox(height: 28),
                if (canRetry)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton.icon(
                      onPressed: loaded.isRetrying ? null : () => context.read<EmergencyCaseDetailCubit>().retry(),
                      icon: loaded.isRetrying
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.campaign_outlined),
                      label: Text(loaded.isRetrying ? 'Re-pinging…' : 'Re-ping for help'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.primaryRed,
                        side: const BorderSide(color: AppColors.primaryRed),
                      ),
                    ),
                  ),
                PrimaryButton(
                  label: loaded.isResolving
                      ? 'Resolving…'
                      : (case_.userRelation.isCreator ? 'Mark as Resolved' : 'Mark My Part as Done'),
                  enabled: !loaded.isResolving,
                  onPressed: () => context.read<EmergencyCaseDetailCubit>().resolve(),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textGrey),
          const SizedBox(width: 10),
          SizedBox(
            width: 100,
            child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textGrey)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String text;
  const _Banner({required this.color, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}