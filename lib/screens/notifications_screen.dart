import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../models/app_notification.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../cubits/notification/notification_cubit.dart';
import '../cubits/notification/notification_state.dart';
import '../widgets/unverified_access_notice.dart';
// add to the existing import block
import '../core/token_storage.dart';
import '../cubits/bookings/bookings_cubit.dart';
import 'emergency_case_detail_screen.dart';
import 'my_bookings_screen.dart';
import 'service_providers_screen.dart' show provider; // reuse the same role constant

/// "Notifications" screen — opened by tapping the bell on [HomeScreen].
/// Expects a [NotificationCubit] to already be provided by an ancestor
/// (HomeScreen wraps its push route in BlocProvider.value so this screen
/// shares the same cubit/badge state, instead of refetching separately).


// notifications_screen.dart — new small enum, exported for home_screen.dart to use
enum NotificationPopResult { openMyServices }
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _scrollController = ScrollController();
  static const int _tabMyRequests = 0; // "Services I Requested"
  static const int _tabReceived = 1;   // "Requested From Me"

  @override
  void initState() {
    super.initState();
    context.read<NotificationCubit>().loadNotifications();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<NotificationCubit>().loadMore();
    }
  }

  Future<void> _onTapNotification(AppNotification notification) async {
    final cubit = context.read<NotificationCubit>();
    final navigation = await cubit.markAsRead(notification);
    if (!mounted) return;

    switch (notification.type) {
      case NotificationType.sosEmergency:
        final emergencyId = int.tryParse(navigation?.emergencyId ?? '');
        if (emergencyId == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Couldn't open this alert.")),
          );
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EmergencyCaseDetailScreen(emergencyId: emergencyId, markAsRead: true),
          ),
        );
        break;
 
      
      // My own request's status changed — open the tab showing services I requested
      case NotificationType.serviceBookingApproved:
      case NotificationType.serviceBookingRejected:
        await _openMyBookings(initialTabIndex: _tabMyRequests);
        break;
      // Someone requested / actioned MY service — open the tab where I
      // manage requests made to me.
      case NotificationType.serviceBookingReceived:
      case NotificationType.serviceBookingCompleted:
        await _openMyBookings(initialTabIndex: _tabReceived);
        break;

      // Per your call: no navigation for either — markAsRead above is all we do.
      case NotificationType.trustVerificationApproved:
      case NotificationType.trustVerificationRejected:
        break;

      case NotificationType.serviceRequestApproved:
      case NotificationType.serviceRequestRejected:
        await _openMyServices();
        break;

      default:
        // group_chat_message never reaches here (filtered in the cubit);
        // any other/unrecognized type: mark-as-read only.
        break;
    }
  }

  Future<void> _openMyBookings({required int initialTabIndex}) async {
    final authState = context.read<AuthCubit>().state;
    final isProvider = authState.roles.contains(provider);
    final userId = await TokenStorage().readId();
    if (!mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyBookingsScreen(
          cubit: context.read<BookingsCubit>(), // CHANGED — shared instance, not a new one
          isProvider: isProvider,
          currentUserId: userId,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  Future<void> _openMyServices() async {
    // Pop back to HomeScreen instead of pushing a second ServiceProvidersScreen
    // — that would create a duplicate ServicesCubit and need EmergencyGroupCubit
    // threaded through too. HomeScreen already owns one long-lived instance;
    // we just switch to it and tell it to open the sheet.
    Navigator.of(context).pop(NotificationPopResult.openMyServices);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F0F0),
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back,
              color: AppColors.textDark, size: 26),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Notifications',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        centerTitle: false,
      ),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, authState) {
          if (!authState.isTrusted) return const UnverifiedAccessNotice();

          return BlocBuilder<NotificationCubit, NotificationState>(
            builder: (context, state) {
              if (state.listStatus == NotificationListStatus.loading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state.listStatus == NotificationListStatus.failure &&
                  state.notifications.isEmpty) {
                return Center(
                    child: Text(state.errorMessage ?? 'Something went wrong.'));
              }
              if (state.notifications.isEmpty) {
                return const _EmptyNotifications();
              }
              return ListView.separated(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                itemCount: state.notifications.length +
                    (state.listStatus == NotificationListStatus.loadingMore
                        ? 1
                        : 0),
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  if (index >= state.notifications.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final notification = state.notifications[index];
                  return _NotificationCard(
                    notification: notification,
                    onTap: () => _onTapNotification(notification),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotificationCard({required this.notification, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final meta = _typeMeta(notification.type);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            // Unread items get a subtle red-tinted background — swap this
            // for whatever "unread" treatment matches the rest of the app.
            color: notification.isRead
                ? AppColors.background
                : const Color(0xFFFCEFED),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: meta.color, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(meta.icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        if (!notification.isRead)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(left: 8, top: 4),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.body,
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: AppColors.textDark,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDate(notification.createdAt),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.hintGrey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeMeta {
  final IconData icon;
  final Color color;
  const _TypeMeta(this.icon, this.color);
}

_TypeMeta _typeMeta(String type) {
  switch (type) {
    case NotificationType.sosEmergency:
      return const _TypeMeta(Icons.warning_amber_rounded, AppColors.primaryRed);
    case NotificationType.trustVerificationApproved:
      return const _TypeMeta(Icons.verified_rounded, AppColors.success);
    case NotificationType.trustVerificationRejected:
      return const _TypeMeta(Icons.cancel_rounded, AppColors.primaryRed);
    case NotificationType.serviceBookingReceived:
    case NotificationType.serviceBookingApproved:
    case NotificationType.serviceBookingCompleted:
      return const _TypeMeta(Icons.event_available_rounded, Color(0xFFE08A2A));
    case NotificationType.serviceBookingRejected:
    case NotificationType.serviceRequestRejected:
      return const _TypeMeta(Icons.event_busy_rounded, AppColors.primaryRed);
    case NotificationType.serviceRequestApproved:
      return const _TypeMeta(Icons.check_circle_rounded, AppColors.success);
    default:
      return const _TypeMeta(Icons.notifications_rounded, AppColors.hintGrey);
  }
}

String _formatDate(DateTime? date) {
  if (date == null) return '';
  final two = (int n) => n.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}  ${two(date.hour)}:${two(date.minute)}';
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.notifications_none_rounded,
                size: 64, color: AppColors.hintGrey),
            const SizedBox(height: 16),
            const Text(
              'No notifications yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}