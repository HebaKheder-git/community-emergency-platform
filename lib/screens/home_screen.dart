import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav_bar.dart';
import 'report_emergency_screen.dart';
import 'notifications_screen.dart';
import 'community_chat_screen.dart';
import 'marketplaces_screen.dart';
import 'service_providers_screen.dart';
import 'settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../widgets/home_unverified_content.dart';
import 'home_location_search_screen.dart';
import '../cubits/emergency_group/emergency_group_cubit.dart';
import '../cubits/emergency_group/emergency_group_state.dart';
import '../widgets/home_not_joined_group_content.dart';
import '../core/chat_notification_listener.dart';
import '../cubits/notification/notification_cubit.dart';
import '../core/token_storage.dart';
import '../widgets/notification_bell_icon.dart';
import 'edit_profile_screen.dart';
import '../cubits/profile/profile_cubit.dart';
import '../cubits/profile/profile_state.dart';
import '../models/profile.dart';
// NEW — everything below this line supports the emergency status
// button + the "you already have an active emergency" card that
// replaces the SOS button.
import '../cubits/emergency_status/emergency_status_cubit.dart';
import '../cubits/emergency_status/emergency_status_state.dart';
import '../cubits/emergency_report/emergency_report_cubit.dart';
import '../cubits/emergency_report/emergency_report_state.dart';
import '../models/emergency_active_status.dart';
import '../widgets/active_emergency_card.dart';
import 'emergency_dashboard_screen.dart';
import 'emergency_case_detail_screen.dart';
import '../core/emergency_action_rules.dart';
import '../cubits/bookings/bookings_cubit.dart';
import '../cubits/availability/availability_cubit.dart';
import '../cubits/availability/availability_state.dart';


// ════════════════════════════════════════════════════════════════════════════
// HomeScreen — the persistent bottom-tab "shell" for the whole app.
//
// CHANGED (this whole file): every bottom-nav tab used to be pushed as its
// own full-screen route via Navigator.push, each with its OWN Scaffold +
// bottom nav bar. That's the wrong pattern for a bottom-tab UI —
// Navigator.push doesn't dispose the screen underneath, it just covers it,
// so "which tab is actually visible" ended up depending on several
// different, not-always-agreeing code paths (this screen's nav bar, each
// pushed screen's OWN embedded nav bar calling back into _onNavTap, and the
// system back button which bypassed all of that custom logic entirely).
// That's what was leaving ChatNotificationListener's active flag stuck.
//
// FIXED, now for ALL five tabs (Home, Chat, Marketplaces, Service
// providers, Settings): they all live inside a single persistent
// IndexedStack in ONE Scaffold, switched purely by index — no
// Navigator.push, no separate screen-level Scaffolds/nav bars, no lifecycle
// timing to get wrong. "Which tab is active" (and therefore whether chat
// notifications should be suppressed) is decided in exactly one place:
// _onNavTap. Every tab now stays mounted for the life of the app, so each
// tab's own state (scroll position, filters, form state, etc.) survives
// switching away and back, the same way it already did for Chat.
//
// NEW (this revision): the Home tab now gates the SOS button behind
// `GET /emergency/my-active-status`. While the user has an active
// emergency — whether they created it or joined it as a responder — the
// SOS button is replaced by [ActiveEmergencyCard], and a new status
// button sits next to the notification bell that opens the 4-tab
// [EmergencyDashboardScreen] (My Reports / My Participations / Explore /
// Received Requests).
//
// NEW (this revision): pull-to-refresh on the Home tab, across all three
// states the tab can render:
//  - Unverified / no-group states (HomeUnverifiedContent /
//    HomeNotJoinedGroupContent) already build their own internal
//    SafeArea > SingleChildScrollView, so they're wrapped with
//    [_wrapScrollableWithRefresh] — a bare RefreshIndicator sitting above
//    that existing scrollable.
//  - The normal home content is a fixed-height Column (it has a centered
//    `Expanded` SOS button) with no scrollable of its own, so it's wrapped
//    with [_wrapFixedContentWithRefresh], which puts it inside a
//    SingleChildScrollView sized to exactly the available viewport height —
//    same visual layout as before, but now draggable enough for
//    RefreshIndicator to trigger.
// Pulling down in any of the three states re-fires every request that
// feeds this tab (profile, home group, active-emergency status/case,
// bookings, unread notification count, availability).
// ════════════════════════════════════════════════════════════════════════════

class HomeScreen extends StatefulWidget {
  final String userName;

  const HomeScreen({super.key, this.userName = ''});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  // ── State ──────────────────────────────────────────────────────────────────
  int _selectedNavIndex = 0;
  bool _isSosPressing = false;

  /// Set to true whenever a new message arrives from another participant.
  /// Cleared when the user opens the Chat tab.
  bool _chatHasUnread = true; // start as true to match Figma

  String? _realUserName;

  final EmergencyGroupCubit _groupCubit = EmergencyGroupCubit();
  final NotificationCubit _notificationCubit = NotificationCubit();
  late final ProfileCubit _profileCubit;
  ProfileModel? _profile;

  // NEW — decide whether the SOS button or the active-case card shows,
  // and back the active-case card itself.
  final EmergencyReportCubit _reportCubit = EmergencyReportCubit();
  final BookingsCubit _bookingsCubit = BookingsCubit();

  // Pulse animation
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  final ValueNotifier<int> _openMyServicesSignal = ValueNotifier<int>(0); // NEW
  static const int _serviceProvidersTabIndex = 3; // NEW — matches IndexedStack order

  String get _displayName => _realUserName ?? widget.userName;
  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _profileCubit = ProfileCubit()..loadProfile();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          if (_isSosPressing) {
            _pulseController.forward(from: 0);
          } else {
            _pulseController.reset();
          }
        }
      });

    _pulseAnim = Tween<double>(begin: 1.0, end: 1.45).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );

    _groupCubit.loadHomeGroup(); // checks GET /emergency/my-group
    _refreshEmergencyStatus(); // NEW — checks GET /emergency/my-active-status
    // (+ /emergency/my-case for the creator flow) before the SOS button
    // is ever shown, per the Active State Lock rule.
    _bookingsCubit.loadMyBookings();

    // Starts false since we open on the Home tab (index 0), not Chat.
    ChatNotificationListener.setChatScreenActive(_selectedNavIndex == 1);
    _notificationCubit.loadUnreadCount();
    TokenStorage().readId().then((userId) {
      if (userId != null) _notificationCubit.startRealtime(userId);
    });

    TokenStorage().readName().then((name) {
      if (name != null && name.isNotEmpty && mounted) {
        setState(() => _realUserName = name);
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _groupCubit.close();
    _notificationCubit.close();
    _profileCubit.close();
    _reportCubit.close(); // NEW
    _bookingsCubit.close();
    _openMyServicesSignal.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// NEW — re-checks whether the user has an active emergency. Call this
  /// on open, and again any time the user could have changed their active
  /// status elsewhere (returning from Report Emergency, the dashboard, or
  /// a case detail screen).
  void _refreshEmergencyStatus() {
    context.read<EmergencyStatusCubit>().fetch(); 
    _reportCubit.loadMyCase();
  }

  /// NEW — backs the pull-to-refresh gesture on every state the Home tab
  /// can render. Re-fires all the requests that feed this tab. None of
  /// these calls are awaited individually (some cubit methods return
  /// `void`, not a `Future`, same as how they're already fired-and-forgotten
  /// in initState), so this just kicks them all off together and gives them
  /// a short moment to land before letting the indicator collapse — that
  /// avoids the spinner disappearing instantly on a fast local rebuild
  /// while requests are still in flight.
  Future<void> _onRefreshHome() async {
    _profileCubit.loadProfile();
    _groupCubit.loadHomeGroup();
    _refreshEmergencyStatus();
    _bookingsCubit.loadMyBookings();
    _notificationCubit.loadUnreadCount();
    if (mounted) {
      context.read<AvailabilityCubit>().loadAvailability();
    }
    await Future.delayed(const Duration(milliseconds: 600));
  }

  /// NEW — wraps content that already scrolls itself internally (e.g.
  /// [HomeUnverifiedContent] / [HomeNotJoinedGroupContent], both of which
  /// build their own `SafeArea(child: SingleChildScrollView(...))`). A bare
  /// [RefreshIndicator] is enough here: its overscroll notification just
  /// needs a `Scrollable` descendant to bubble up from, and these widgets
  /// already provide exactly one. Deliberately does NOT add another
  /// `SingleChildScrollView` around [child] — nesting two vertical
  /// scrollables here would let the inner one win the gesture-arena and
  /// swallow the drag before `RefreshIndicator` ever sees it.
  Widget _wrapScrollableWithRefresh(Widget child) {
    return RefreshIndicator(
      onRefresh: _onRefreshHome,
      color: AppColors.primaryRed,
      child: child,
    );
  }

  /// NEW — wraps Home-tab content that has NO scrollable of its own (the
  /// normal home content is a fixed Column with a centered `Expanded` SOS
  /// button), so it can still be pulled down to refresh.
  /// `SizedBox(height: constraints.maxHeight, ...)` gives [child] the exact
  /// same bounded height it already gets today as a direct tab child — so
  /// `Expanded`/`Flexible` inside it keep working unchanged — while putting
  /// it inside a `SingleChildScrollView` with `AlwaysScrollableScrollPhysics`
  /// makes it draggable enough for [RefreshIndicator] to pick up the pull
  /// gesture and show its spinner.
  Widget _wrapFixedContentWithRefresh(Widget child) {
    return RefreshIndicator(
      onRefresh: _onRefreshHome,
      color: AppColors.primaryRed,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: child,
            ),
          );
        },
      ),
    );
  }

  void _onSosPressed() {
    setState(() => _isSosPressing = false);
    _pulseController.stop();
    _pulseController.reset();

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReportEmergencyScreen()),
    ).then((_) => _refreshEmergencyStatus()); // CHANGED — was a plain push
  }

  void _startPulse() {
    setState(() => _isSosPressing = true);
    _pulseController.forward(from: 0);
  }

  void _stopPulse() {
    setState(() => _isSosPressing = false);
  }

  void _onSearchForGroupPressed() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HomeLocationGateScreen()),
    );
  }

  /// NEW — opens the case behind the user's active emergency, whichever
  /// role they have in it, then refreshes status on return.
  void _openActiveCaseDetails(int? emergencyId) {
    if (emergencyId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EmergencyCaseDetailScreen(emergencyId: emergencyId)),
    ).then((_) => _refreshEmergencyStatus());
  }

  /// NEW — opens the 4-tab emergency dashboard.
  void _openEmergencyDashboard() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EmergencyDashboardScreen()),
    ).then((_) => _refreshEmergencyStatus());
  }

  /// Called when any bottom-nav item is tapped, AND (for index 0) from the
  /// PopScope back-button handler below.
  ///
  /// CHANGED — this now just switches which IndexedStack child is shown for
  /// EVERY tab, not only Home/Chat. There's no navigation at all here
  /// anymore, so nothing to dispose/re-create when switching tabs. This one
  /// method is the ONLY place that ever flips the chat-active flag, and it
  /// can't be bypassed by the system back button, because leaving Chat via
  /// back now ALSO goes through here (see PopScope in build() below)
  /// instead of Navigator's default pop behaviour.
  void _onNavTap(int index) {
    ChatNotificationListener.setChatScreenActive(index == 1);
    setState(() {
      _selectedNavIndex = index;
      if (index == 1) _chatHasUnread = false;
    });
  }

  // ── Home tab content (unchanged from before, just extracted into its own
  // method so it can be one child of the IndexedStack below) ─────────────
  Widget _buildHomeTab() {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, authState) {
        final verified = authState.isTrusted;
        if (!verified) {
          return _wrapScrollableWithRefresh( // NEW — pull-to-refresh
            HomeUnverifiedContent(
              userName: _displayName,
              onBellTap: () async { // CHANGED — was a single-expression arrow
                final result = await Navigator.push<NotificationPopResult>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MultiBlocProvider(
                      providers: [
                        BlocProvider.value(value: _notificationCubit),
                        BlocProvider.value(value: _bookingsCubit),
                      ],
                      child: const NotificationsScreen(),
                    ),
                  ),
                );
                if (result == NotificationPopResult.openMyServices && mounted) {
                  _onNavTap(_serviceProvidersTabIndex); // switch to the Service Providers tab
                  _openMyServicesSignal.value++;        // tell the already-mounted screen to open the sheet
                }
              },
            ),
          );
        }
        return BlocBuilder<EmergencyGroupCubit, EmergencyGroupState>(
          builder: (context, groupState) {
            final checkStatus = groupState.homeGroupCheckStatus;
            if (checkStatus == HomeGroupCheckStatus.unknown ||
                checkStatus == HomeGroupCheckStatus.checking) {
              return const Center(child: CircularProgressIndicator());
            }
            if (checkStatus == HomeGroupCheckStatus.noGroup) {
              return _wrapScrollableWithRefresh( // NEW — pull-to-refresh
                HomeNotJoinedGroupContent(
                  userName: _displayName,
                  onBellTap: () async { // CHANGED — was a single-expression arrow
                    final result = await Navigator.push<NotificationPopResult>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MultiBlocProvider(
                          providers: [
                            BlocProvider.value(value: _notificationCubit),
                            BlocProvider.value(value: _bookingsCubit),
                          ],
                          child: const NotificationsScreen(),
                        ),
                      ),
                    );
                    if (result == NotificationPopResult.openMyServices && mounted) {
                      _onNavTap(_serviceProvidersTabIndex); // switch to the Service Providers tab
                      _openMyServicesSignal.value++;        // tell the already-mounted screen to open the sheet
                    }
                  },
                  onSearchForGroupPressed: _onSearchForGroupPressed,
                ),
              );
            }
            return _wrapFixedContentWithRefresh( // NEW — pull-to-refresh
              SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header ───────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const EditProfileScreen(),
                              ),
                            );
                            _profileCubit.loadProfile();
                          },
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.borderGrey,
                                width: 1.5,
                              ),
                              color: const Color(0xFFEDEDED),
                            ),
                          child: ClipOval(
                          child: _profile?.avatarUrl != null &&
                                  _profile!.avatarUrl!.isNotEmpty
                              ? Image.network(
                                  _profile!.avatarUrl!,
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) {
                                    return const Icon(
                                      Icons.person_outline,
                                      color: AppColors.textDark,
                                      size: 28,
                                    );
                                  },
                                )
                              : const Icon(
                                  Icons.person_outline,
                                  color: AppColors.textDark,
                                  size: 28,
                                ),
                          ),),
                        ),
                        const Spacer(),
                        // NEW — emergency status button, next to the bell.
                        BlocBuilder<EmergencyStatusCubit, EmergencyStatusState>(
                          builder: (context, statusState) {
                            final hasActive = statusState is EmergencyStatusLoaded &&
                                statusState.status.hasActiveEmergency;
                            return EmergencyStatusIconButton(
                              hasActive: hasActive,
                              onTap: _openEmergencyDashboard,
                            );
                          },
                        ),
                        const SizedBox(width: 10),
                        NotificationBellIcon(
                          onTap: () async { // CHANGED — was a single-expression arrow
                            final result = await Navigator.push<NotificationPopResult>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MultiBlocProvider(
                                  providers: [
                                    BlocProvider.value(value: _notificationCubit),
                                    BlocProvider.value(value: _bookingsCubit),
                                  ],
                                  child: const NotificationsScreen(),
                                ),
                              ),
                            );
                            if (result == NotificationPopResult.openMyServices && mounted) {
                              _onNavTap(_serviceProvidersTabIndex); // switch to the Service Providers tab
                              _openMyServicesSignal.value++;        // tell the already-mounted screen to open the sheet
                            }
                          },
                        ),
                      ],
                    ),
                  ),

                  // ── User name ────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Text(
                      _displayName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),

                  // ── Instruction text ─────────────────────────────────────
                  BlocBuilder<EmergencyStatusCubit, EmergencyStatusState>(
                    builder: (context, statusState) {
                      final hasActive = statusState is EmergencyStatusLoaded && statusState.status.hasActiveEmergency;
                      if (hasActive) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                        child: RichText( 
                          text: const TextSpan(
                            style: TextStyle(
                              fontSize: 15, 
                              color: AppColors.textGrey, 
                              height: 1.6
                            ),
                            children: [
                              TextSpan(
                                text: 'Help is just a click away!\nClick '
                              ),
                              TextSpan(
                                text: 'SOS button', 
                                style: TextStyle(
                                  color: AppColors.primaryRed, 
                                  fontWeight: FontWeight.w700
                                )
                              ),
                              TextSpan(
                                text: ' to call the help.'
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  // ── SOS Button (center, with pulse) — OR the active-case
                  // card, per the Active State Lock rule. ──────────────────
                  Expanded(
                    child: Center(
                      // CHANGED — wraps the old SOS button in a BlocBuilder
                      // that decides, based on /emergency/my-active-status,
                      // whether to show the SOS button at all.
                      child: BlocBuilder<EmergencyStatusCubit, EmergencyStatusState>(
                        builder: (context, statusState) {
                          if (statusState is EmergencyStatusInitial ||
                              statusState is EmergencyStatusLoading) {
                            return const SizedBox(
                              width: 230,
                              height: 230,
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }

                          final activeStatus =
                              statusState is EmergencyStatusLoaded ? statusState.status : null;
                          final hasActive = activeStatus?.hasActiveEmergency ?? false;

                          if (!hasActive) {
                            return _buildSosButton();
                          }

                          if (activeStatus!.activeRole == ActiveRole.creator) {
                            return BlocBuilder<EmergencyReportCubit, EmergencyReportState>(
                              bloc: _reportCubit,
                              builder: (context, reportState) {
                                final myCase = reportState is EmergencyReportActive ? reportState.myCase : null;
                                final canRetry = myCase != null && EmergencyActionRules.canRetry(myCase);
                                final isLastAttempt = myCase != null && EmergencyActionRules.isLastRetryAttempt(myCase);   // NEW
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20),
                                  child: ActiveEmergencyCard(
                                    caseDetail: myCase,
                                    isCreator: true,
                                    isLoading: reportState is EmergencyReportLoading,
                                    isRetrying: reportState is EmergencyReportActive ? reportState.isRetrying : false,
                                    onRetry: canRetry ? () => _reportCubit.retry() : null,   // null once the limit's hit
                                    isLastAttempt: isLastAttempt,   // NEW
                                    onViewDetails: () => _openActiveCaseDetails(activeStatus.activeEmergencyId),
                                  ),
                                );
                              },
                            );
                          }

                          // Participant flow — no "my-case" style endpoint
                          // for a case the user only joined, so this card
                          // stays lightweight and defers full details to
                          // the case detail screen.
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: ActiveEmergencyCard(
                              caseDetail: null,
                              isCreator: false,
                              onViewDetails: () => _openActiveCaseDetails(activeStatus.activeEmergencyId),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // ── Available for emergency alert toggle ─────────────────
                  BlocBuilder<EmergencyStatusCubit, EmergencyStatusState>(
                    builder: (context, statusState) {
                      final hasActive = statusState is EmergencyStatusLoaded &&
                          statusState.status.hasActiveEmergency;
                      if (hasActive) return const SizedBox.shrink();

                      return BlocBuilder<AvailabilityCubit, AvailabilityState>(
                        builder: (context, availabilityState) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12, // was 16 — tighter, more subtle
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Available for emergency alert',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                  ),
                                  if (availabilityState.isUnknown) // NEW
                                    IconButton(
                                      icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryRed, size: 20),
                                      tooltip: "Couldn't load — tap to retry",
                                      onPressed: () => context.read<AvailabilityCubit>().loadAvailability(),
                                    )
                                  else
                                  Transform.scale(
                                    scale: 0.75, // was 1.1 — smaller, more elegant
                                    child: Switch(
                                      value: availabilityState.isAvailable,
                                      onChanged: availabilityState.isBusy
                                          ? null
                                          : (_) => context
                                              .read<AvailabilityCubit>()
                                              .toggleAvailability(),
                                      activeColor: Colors.white,
                                      activeTrackColor: AppColors.primaryRed,
                                      inactiveThumbColor: Colors.white,
                                      inactiveTrackColor: AppColors.borderGrey,
                                      thumbColor: WidgetStateProperty.all(Colors.white),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
              ),
            );
          },
        );
      },
    );
  }

  /// NEW — the pre-existing SOS button block, pulled out into its own
  /// method so it can be conditionally swapped for [ActiveEmergencyCard].
  /// The contents here are byte-for-byte what used to be inline.
  Widget _buildSosButton() {
    return GestureDetector(
      onTapDown: (_) => _startPulse(),
      onTapUp: (_) {
        _stopPulse();
        _onSosPressed();
      },
      onTapCancel: _stopPulse,
      child: AnimatedBuilder(
        animation: _pulseAnim,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              if (_isSosPressing)
                _PulseRing(
                  scale: _pulseAnim.value * 1.15,
                  opacity: (1 - _pulseController.value) * 0.12,
                  size: 230,
                ),
              if (_isSosPressing)
                _PulseRing(
                  scale: _pulseAnim.value * 1.08,
                  opacity: (1 - _pulseController.value) * 0.18,
                  size: 230,
                ),
              if (_isSosPressing)
                _PulseRing(
                  scale: _pulseAnim.value,
                  opacity: (1 - _pulseController.value) * 0.28,
                  size: 230,
                ),
              Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryRed,
                  boxShadow: _isSosPressing
                      ? [
                          BoxShadow(
                            color: AppColors.primaryRed
                                .withOpacity(0.35),
                            blurRadius: 24,
                            spreadRadius: 8,
                          )
                        ]
                      : [],
                ),
                alignment: Alignment.center,
                child: const Text(
                  'SOS',
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 4,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _groupCubit),
        BlocProvider.value(value: _notificationCubit),
        BlocProvider.value(value: _profileCubit),// NEW
        BlocProvider.value(value: _reportCubit), // NEW
        BlocProvider.value(value: _bookingsCubit),
      ],
      child: BlocListener<ProfileCubit, ProfileState>(
        bloc: _profileCubit,
        listener: (context, state) {
          if (state.profile != null && mounted) {
            setState(() {
              _profile = state.profile;
            });
          }
        },
      child: BlocListener<EmergencyReportCubit, EmergencyReportState>(
        // NEW — surfaces retry failures (e.g. re-ping limit reached, or
        // the case got closed elsewhere) as a toast, and re-syncs the
        // active-status check so a closed-elsewhere case doesn't leave a
        // stale card on screen.
        bloc: _reportCubit,
        listener: (context, state) {
          if (state is EmergencyReportError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message)),
            );
            context.read<EmergencyStatusCubit>().fetch();
          }
        },
        child: PopScope<Object?>(
          // Only let the system back button fully exit/pop this screen while
          // on the Home tab. On any other tab, intercept it and go back to
          // Home first instead — this is also what makes leaving the Chat
          // tab via the phone's back button correctly clear the
          // notification-suppression flag now, since it routes through the
          // exact same _onNavTap(0) as tapping "Home" in the nav bar does.
          canPop: _selectedNavIndex == 0,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _onNavTap(0);
          },
          child: Scaffold(
            backgroundColor: const Color(0xFFF0F0F0),
            // CHANGED — all five tabs are now permanently-mounted children
            // of one IndexedStack instead of separate pushed routes.
            // IndexedStack keeps every tab alive (just not painted when not
            // selected), which is what makes ChatCubit's websocket
            // subscription/scroll position/loaded messages survive
            // switching away and back — and now does the same for
            // Marketplaces' and Service providers' filters/scroll position
            // and any in-progress state on Settings.
            body: IndexedStack(
              index: _selectedNavIndex,
              children: [
                _buildHomeTab(),
                const CommunityChatScreen(),
                const MarketplacesScreen(),
                ServiceProvidersScreen(openMyServicesSignal: _openMyServicesSignal), // CHANGED — no longer const
                const SettingsScreen(),
              ],
            ),
            bottomNavigationBar: SoteriaBottomNav(
              selectedIndex: _selectedNavIndex,
              onTap: _onNavTap,
              chatHasUnread: _chatHasUnread,
            ),
          ),
        ),
      ),)
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Pulse Ring widget
// ════════════════════════════════════════════════════════════════════════════

class _PulseRing extends StatelessWidget {
  final double scale;
  final double opacity;
  final double size;

  const _PulseRing({
    required this.scale,
    required this.opacity,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: scale,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primaryRed.withOpacity(opacity.clamp(0.0, 1.0)),
        ),
      ),
    );
  }
}