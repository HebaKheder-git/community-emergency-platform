// lib/screens/emergency_case_detail_screen.dart
//
// NEW — "track the progress of an emergency case" screen. Reachable from
// any of the dashboard's four tabs and from the Home screen's active-case
// card. Shows a status tracker, the case's info, and — for whoever is
// allowed to act on this specific case — a Resolve button (and, for the
// reporter's own still-open case, a Re-ping/retry button too).

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../core/emergency_action_rules.dart';
import '../core/api_exception.dart';
import '../cubits/emergency_case_detail/emergency_case_detail_cubit.dart';
import '../cubits/emergency_case_detail/emergency_case_detail_state.dart';
import '../widgets/emergency_status_widgets.dart';
import '../widgets/primary_button.dart';
import '../cubits/emergency_status/emergency_status_cubit.dart';
import '../cubits/emergency_status/emergency_status_state.dart';
// Add imports:
import '../cubits/case_tracking/case_tracking_cubit.dart';
import '../widgets/case_tracking_map.dart';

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


class _CaseDetailView extends StatefulWidget {
  final int emergencyId;
  const _CaseDetailView({required this.emergencyId});

  @override
  State<_CaseDetailView> createState() => _CaseDetailViewState();
}
class _CaseDetailViewState extends State<_CaseDetailView> {
  CaseTrackingCubit? _trackingCubit; // NEW
  bool _hasResolvedAsParticipant = false;

  @override
  void dispose() {
    _trackingCubit?.close(); // NEW
    super.dispose();
  }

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
      body: BlocBuilder<EmergencyStatusCubit, EmergencyStatusState>(
        bloc: context.read<EmergencyStatusCubit>(),
        builder: (context, statusState) {
          // ✅ انتظر تحميل الحالة
          if (statusState is! EmergencyStatusLoaded) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                ],
              ),
            );
          }

          final activeStatus = statusState.status;

          // ✅ الآن اعرض تفاصيل الحالة
          return BlocBuilder<EmergencyCaseDetailCubit, EmergencyCaseDetailState>(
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
                          onPressed: () => context.read<EmergencyCaseDetailCubit>().load(widget.emergencyId),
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
              final isLastAttempt = canRetry && EmergencyActionRules.isLastRetryAttempt(case_);

              final canRespond = case_.notification != null &&
                  !case_.notification!.isResponded &&
                  EmergencyActionRules.canJoin(case_, activeStatus);
              // NEW — map only for cases where tracking is actually meaningful.
              final showTracking = !case_.isClosed &&
                  !case_.isFalseAlarm &&
                  (case_.userRelation.isCreator || case_.userRelation.isParticipant) &&
                  case_.locationLat != null &&
                  case_.locationLng != null;

              if (showTracking) {
                // Created once per screen visit, NOT on every rebuild — same class of
                // bug as the duplicate EmergencyStatusCubit instance from earlier.
                _trackingCubit ??= CaseTrackingCubit()
                  ..start(
                    emergencyId: case_.id,
                    destinationLat: case_.locationLat!,
                    destinationLng: case_.locationLng!,
                    isCreator: case_.userRelation.isCreator,
                    isParticipant: case_.userRelation.isParticipant,
                  );
              }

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

              if (showTracking) ...[
                const SizedBox(height: 20),
                BlocProvider.value(
                  value: _trackingCubit!,
                  child: const CaseTrackingMap(height: 260),
                ),
              ],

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

              if (canAct) ...[
                const SizedBox(height: 28),
                if (canRetry)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    // CHANGED — was OutlinedButton.icon (a single-line
                    // icon+label Row). This is a plain OutlinedButton with
                    // a Column child so the "last attempt" warning can sit
                    // as a second line *inside* the button.
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed:
                            loaded.isRetrying ? null : () => context.read<EmergencyCaseDetailCubit>().retry(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          foregroundColor: AppColors.primaryRed,
                          side: const BorderSide(color: AppColors.primaryRed),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (loaded.isRetrying)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                else
                                  const Icon(Icons.campaign_outlined, size: 20),
                                const SizedBox(width: 8),
                                Text(loaded.isRetrying ? 'Re-pinging…' : 'Re-ping for help'),
                              ],
                            ),
                            if (isLastAttempt && !loaded.isRetrying) ...[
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
                  ),
                // creator button
                if (case_.userRelation.isCreator)
                  PrimaryButton(
                    label: loaded.isResolving ? 'Resolving…' : 'Mark as Resolved',
                    enabled: !loaded.isResolving,
                    onPressed: () async {
                      try {
                        await context.read<EmergencyCaseDetailCubit>().resolveMine();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('The case has been resolved.')),
                          );
                          await context.read<EmergencyStatusCubit>().fetch();
                        }
                      } on ApiException catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      }
                    },
                  ),
              
                // participant button
                if (case_.userRelation.isParticipant && !_hasResolvedAsParticipant &&
                    case_.myParticipation?.isResolvedByUser != true) // do not show if participated 
                  PrimaryButton(
                    label: loaded.isResolving ? 'Resolving…' : 'Mark My Part as Done',
                    enabled: !loaded.isResolving,
                    onPressed: () async {
                      try {
                        await context.read<EmergencyCaseDetailCubit>().resolveAsParticipant();
                        if (context.mounted) {
                          await context.read<EmergencyStatusCubit>().fetch();
                        }
                      } on ApiException catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      }
                      if (mounted) {
                          setState(() {
                            _hasResolvedAsParticipant = true;
                          });
                      }
                    },
                  ),
              ],

              // NEW — Accept/Reject for a still-pending received request,
              // mirroring the buttons on the Received Requests list tile.
              if (canRespond) ...[
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loaded.respondingAction != null
                        ? null
                        : () async { 
                          await context.read<EmergencyCaseDetailCubit>().accept(); 
                          if (context.mounted) {
                            await context.read<EmergencyStatusCubit>().fetch();
                          }
                        },
                    icon: loaded.respondingAction == 'accept'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(loaded.respondingAction == 'accept' ? 'Accepting…' : 'Accept'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: const Color(0xFF27AE60),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: loaded.respondingAction != null
                    ? null
                    : () async {
                        await context.read<EmergencyCaseDetailCubit>().reject();
                        if (context.mounted) {
                          await context.read<EmergencyStatusCubit>().fetch();
                        }
                      },
                    icon: loaded.respondingAction == 'reject'
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.cancel_outlined),
                    label: Text(loaded.respondingAction == 'reject' ? 'Rejecting…' : 'Reject'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
              );
            },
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