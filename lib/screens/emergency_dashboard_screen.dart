// lib/screens/emergency_dashboard_screen.dart
//
// NEW — the emergency status button next to the Home screen's
// notification bell opens this. Four tabs, keyed off the signed-in user
// (the backend infers the user from the bearer token, so there's no
// user_id plumbing needed on the client):
//
//   1. My Reports        — EmergencyListCubit(source: myReports)
//   2. My Participations  — EmergencyListCubit(source: myParticipations)
//   3. Explore            — EmergencyListCubit(source: explore)
//   4. Received Requests  — RescueRequestsCubit (accept / reject inline)
//
// Tabs 1–3 share the exact same list shape (pagination + status filter
// chips), so they're all driven by the one private _EmergencyListView
// below, just pointed at a different EmergencyListCubit instance.
//
// NOTE on Bloc scoping: each tab gets its OWN BlocProvider wrapping just
// that tab's subtree (rather than one MultiBlocProvider up top with three
// same-type EmergencyListCubits side by side) — with three providers of
// the same type as siblings, `context.read<EmergencyListCubit>()` inside
// a tab can't tell which one it's supposed to talk to. Scoping each
// provider to its own tab's subtree makes the lookup unambiguous.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../core/emergency_action_rules.dart';
import '../cubits/emergency_list/emergency_list_cubit.dart';
import '../cubits/emergency_list/emergency_list_state.dart';
import '../cubits/rescue_requests/rescue_requests_cubit.dart';
import '../cubits/rescue_requests/rescue_requests_state.dart';
import '../widgets/emergency_case_tile.dart';
import '../widgets/emergency_status_widgets.dart';
import 'emergency_case_detail_screen.dart';

class EmergencyDashboardScreen extends StatelessWidget {
  const EmergencyDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: 3, // NEW — opens on Received Requests by default.
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F0F0),
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          foregroundColor: AppColors.textDark,
          title: const Text(
            'Emergency Status',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.textDark),
          ),
          bottom: TabBar(
            isScrollable: true,
            // CHANGED — a scrollable TabBar defaults to `TabAlignment.startOffset`
            // in current Material 3, which reserves a large leading gap (roughly
            // as if a back button were there). `TabAlignment.start` removes that
            // and left-aligns the first tab, then `labelPadding` below controls
            // the small, deliberate margin instead.
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.only(left: 4, right: 20),
            labelColor: AppColors.primaryRed,
            unselectedLabelColor: AppColors.textGrey,
            indicatorColor: AppColors.primaryRed,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            tabs: const [
              Tab(text: 'My Reports'),
              Tab(text: 'My Participations'),
              Tab(text: 'Explore'),
              Tab(text: 'Received Requests'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            BlocProvider(
              create: (_) => EmergencyListCubit(source: EmergencyListSource.myReports)..load(),
              child: const _EmergencyListView(),
            ),
            BlocProvider(
              create: (_) => EmergencyListCubit(source: EmergencyListSource.myParticipations)..load(),
              child: const _EmergencyListView(),
            ),
            BlocProvider(
              create: (_) => EmergencyListCubit(source: EmergencyListSource.explore)..load(),
              child: const _EmergencyListView(),
            ),
            BlocProvider(
              create: (_) => RescueRequestsCubit()..load(),
              child: const _ReceivedRequestsView(),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// My Reports / My Participations / Explore — shared list + status chips.
// ════════════════════════════════════════════════════════════════════════

class _EmergencyListView extends StatefulWidget {
  const _EmergencyListView();

  @override
  State<_EmergencyListView> createState() => _EmergencyListViewState();
}

class _EmergencyListViewState extends State<_EmergencyListView> {
  final _scrollController = ScrollController();
  EmergencyStatusFilter _filter = EmergencyStatusFilter.all;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      context.read<EmergencyListCubit>().loadMore();
    }
  }

  void _openDetail(int emergencyId) {
    final cubit = context.read<EmergencyListCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EmergencyCaseDetailScreen(emergencyId: emergencyId)),
    ).then((_) => cubit.refresh());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: EmergencyFilterChips(
            selected: _filter,
            onChanged: (f) {
              setState(() => _filter = f);
              context.read<EmergencyListCubit>().changeFilter(f);
            },
          ),
        ),
        Expanded(
          child: BlocBuilder<EmergencyListCubit, EmergencyListState>(
            builder: (context, state) {
              if (state is EmergencyListLoading || state is EmergencyListInitial) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state is EmergencyListError) {
                return _ErrorRetry(
                  message: state.message,
                  onRetry: () => context.read<EmergencyListCubit>().load(filter: _filter),
                );
              }
              final loaded = state as EmergencyListLoaded;
              if (loaded.items.isEmpty) {
                return const _EmptyState(message: 'Nothing to show here yet.');
              }
              return RefreshIndicator(
                onRefresh: () => context.read<EmergencyListCubit>().refresh(),
                child: ListView.separated(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: loaded.items.length + (loaded.meta.hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index >= loaded.items.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      );
                    }
                    final case_ = loaded.items[index];
                    return EmergencyCaseTile(
                      caseData: case_,
                      onTap: () => _openDetail(case_.id),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// Received Requests — RescueRequestsCubit, with inline Accept/Reject.
// ════════════════════════════════════════════════════════════════════════

class _ReceivedRequestsView extends StatefulWidget {
  const _ReceivedRequestsView();

  @override
  State<_ReceivedRequestsView> createState() => _ReceivedRequestsViewState();
}

class _ReceivedRequestsViewState extends State<_ReceivedRequestsView> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
        context.read<RescueRequestsCubit>().loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<RescueRequestsCubit, RescueRequestsState>(
      listenWhen: (prev, curr) => curr is RescueRequestActionError,
      listener: (context, state) {
        if (state is RescueRequestActionError) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(state.message)));
        }
      },
      child: BlocBuilder<RescueRequestsCubit, RescueRequestsState>(
        builder: (context, state) {
          // RescueRequestActionError is a transient state that's always
          // immediately followed by `previous` again (see the cubit), so
          // treat it the same as its wrapped list for rendering purposes.
          final effective = state is RescueRequestActionError ? state.previous : state;

          if (effective is RescueRequestsLoading || effective is RescueRequestsInitial) {
            return const Center(child: CircularProgressIndicator());
          }
          if (effective is RescueRequestsError) {
            return _ErrorRetry(
              message: effective.message,
              onRetry: () => context.read<RescueRequestsCubit>().load(),
            );
          }

          final loaded = effective as RescueRequestsLoaded;
          return Column(
            children: [
              // NEW — the same New / In Progress / Capacity Reached /
              // Finished / False Alarm / All chips the other three tabs
              // use, so Received Requests filters by case status the same
              // way instead of being limited to Pending/All only.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: EmergencyFilterChips(
                  selected: loaded.filter,
                  onChanged: (f) => context.read<RescueRequestsCubit>().load(
                        filter: f,
                        pendingOnly: loaded.pendingOnly,
                      ),
                ),
              ),
              // "Awaiting my response" stays a separate on/off toggle
              // rather than a chip choice — it's a different axis from
              // case status (a request can be pending on a case in any
              // status), so it can be combined with any filter above.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  children: [
                    Transform.scale(
                      scale: 0.85,
                      child: Switch(
                        value: loaded.pendingOnly,
                        onChanged: (val) => context.read<RescueRequestsCubit>().load(
                              filter: loaded.filter,
                              pendingOnly: val,
                            ),
                        activeColor: Colors.white,
                        activeTrackColor: AppColors.primaryRed,
                        inactiveThumbColor: Colors.white,
                        inactiveTrackColor: AppColors.borderGrey,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Awaiting my response only',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textGrey),
                    ),
                  ],
                ),
              ),
              if (loaded.items.isEmpty)
                const Expanded(child: _EmptyState(message: 'No requests right now.'))
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => context.read<RescueRequestsCubit>().refresh(),
                    child: ListView.separated(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: loaded.items.length + (loaded.meta.hasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index >= loaded.items.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                          );
                        }
                        final case_ = loaded.items[index];
                        final isResponding = loaded.respondingId == case_.id;
                        final notification = case_.notification;
                        final alreadyResponded = notification?.isResponded ?? false;
                        // CHANGED (bug fix) — this used to only check
                        // `isResponded`, so a request you never responded
                        // to but whose case has since resolved (or hit
                        // capacity) still showed live Accept/Reject
                        // buttons on a case that can no longer actually be
                        // joined. Reuses the same `canJoin` rule the rest
                        // of the app already uses for this — closed,
                        // capacity-reached, or (redundantly, but harmless)
                        // already-yours cases just fall through to the
                        // plain chevron instead.
                        final canRespond = !alreadyResponded && EmergencyActionRules.canJoin(case_, null);
                        return EmergencyCaseTile(
                          caseData: case_,
                          onTap: () {
                            final cubit = context.read<RescueRequestsCubit>();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EmergencyCaseDetailScreen(
                                  emergencyId: case_.id,
                                  markAsRead: true, // uses the rescue-requests
                                  // detail endpoint so opening it marks the
                                  // notification read, per Yosef's note.
                                ),
                              ),
                            ).then((_) => cubit.refresh());
                          },
                          trailing: isResponding
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : alreadyResponded
                                  ? _ResponseTag(response: notification!.response)
                                  : !canRespond
                                      ? null // falls back to EmergencyCaseTile's default chevron
                                      : SizedBox(
                                          width: 96,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: double.infinity,
                                                height: 32,
                                                child: ElevatedButton(
                                                  onPressed: () =>
                                                      context.read<RescueRequestsCubit>().accept(case_.id),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: const Color(0xFF27AE60),
                                                    foregroundColor: Colors.white,
                                                    elevation: 0,
                                                    padding: EdgeInsets.zero,
                                                    shape: RoundedRectangleBorder(
                                                        borderRadius: BorderRadius.circular(9)),
                                                    textStyle: const TextStyle(
                                                        fontSize: 12, fontWeight: FontWeight.w700),
                                                  ),
                                                  child: const Text('Accept'),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              SizedBox(
                                                width: double.infinity,
                                                height: 32,
                                                child: OutlinedButton(
                                                  onPressed: () =>
                                                      context.read<RescueRequestsCubit>().reject(case_.id),
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: Colors.redAccent,
                                                    side: const BorderSide(color: Colors.redAccent, width: 1.3),
                                                    padding: EdgeInsets.zero,
                                                    shape: RoundedRectangleBorder(
                                                        borderRadius: BorderRadius.circular(9)),
                                                    textStyle: const TextStyle(
                                                        fontSize: 12, fontWeight: FontWeight.w700),
                                                  ),
                                                  child: const Text('Reject'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ResponseTag extends StatelessWidget {
  final String? response; // 'accepted' | 'rejected'
  const _ResponseTag({required this.response});

  @override
  Widget build(BuildContext context) {
    final accepted = response == 'accepted';
    final color = accepted ? Colors.green : Colors.redAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(30)),
      child: Text(
        accepted ? 'Accepted' : 'Rejected',
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// Shared small states.
// ════════════════════════════════════════════════════════════════════════

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textGrey, fontSize: 14),
        ),
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textGrey)),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}