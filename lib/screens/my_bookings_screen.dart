import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../models/booking.dart';
import '../models/service_rating.dart';
import '../cubits/bookings/bookings_cubit.dart';
import '../cubits/bookings/bookings_state.dart';
import '../cubits/service_ratings/service_ratings_cubit.dart';
import '../widgets/rate_service_form.dart';

/// Opened from the "My Bookings" button next to "My Services" / the
/// filter row on ServiceProvidersScreen.
///
///  - Non-providers see a single list: "Services I Requested".
///  - Providers see two tabs: "Services I Requested" and "Requested From
///    Me", per the feature request's two-section layout. A full sidebar
///    felt like overkill for just two sections on a phone screen, so this
///    uses a TabBar instead — same information, less chrome.
///
/// CHANGED — completed bookings now show a "Rate" shortcut, since a
/// completed booking already carries the exact (service_id, group_id)
/// pair the ratings API requires — the least ambiguous place in the app
/// to trigger rating. [currentUserId] (NEW) is needed here too, to tell
/// "my" review apart from everyone else's once ratings are loaded.
class MyBookingsScreen extends StatefulWidget {
  final BookingsCubit cubit;
  final bool isProvider;
  final int? currentUserId; // NEW
  final int initialTabIndex;

  const MyBookingsScreen({
    super.key,
    required this.cubit,
    required this.isProvider,
    required this.currentUserId, // NEW
    this.initialTabIndex = 0, // NEW — defaults to "Services I Requested"
  });

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  @override
  void initState() {
    super.initState();
    widget.cubit.loadMyBookings();
    if (widget.isProvider) widget.cubit.loadReceivedBookings();
  }

  @override
  Widget build(BuildContext context) {
    final tabCount = widget.isProvider ? 2 : 1;
    // Clamp so a "Requested From Me" deep-link never crashes for a
    // non-provider (single-tab) view — falls back to the only tab there is.
    final initialIndex = widget.initialTabIndex.clamp(0, tabCount - 1);
    return BlocProvider.value(
      value: widget.cubit,
      child: DefaultTabController(
        length: tabCount,
        initialIndex: initialIndex, // NEW
        child: Scaffold(
          backgroundColor: const Color(0xFFF0F0F0),
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.primaryRed,
            elevation: 0,
            title: const Text('My Bookings', style: TextStyle(fontWeight: FontWeight.w800)),
            bottom: tabCount == 1
                ? null
                : const TabBar(
                    labelColor: AppColors.primaryRed,
                    unselectedLabelColor: AppColors.textGrey,
                    indicatorColor: AppColors.primaryRed,
                    tabs: [
                      Tab(text: 'Services I Requested'),
                      Tab(text: 'Requested From Me'),
                    ],
                  ),
          ),
          body: tabCount == 1
              ? _MyRequestsList(cubit: widget.cubit, currentUserId: widget.currentUserId)
              : TabBarView(
                  children: [
                    _MyRequestsList(cubit: widget.cubit, currentUserId: widget.currentUserId),
                    _ReceivedRequestsList(cubit: widget.cubit),
                  ],
                ),
        ),
      ),
    );
  }
}

class _MyRequestsList extends StatelessWidget {
  final BookingsCubit cubit;
  final int? currentUserId;
  const _MyRequestsList({required this.cubit, required this.currentUserId});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BookingsCubit, BookingsState>(
      builder: (context, state) {
        if (state.myStatus == BookingsStatus.loading && state.myBookings.isEmpty) {
          return const Center(child: CircularProgressIndicator(color: AppColors.primaryRed));
        }
        if (state.myStatus == BookingsStatus.error && state.myBookings.isEmpty) {
          return _ErrorRetry(
            message: state.errorMessage ?? 'Could not load your requests.',
            onRetry: cubit.loadMyBookings,
          );
        }
        if (state.myBookings.isEmpty) {
          return const Center(
            child: Text("You haven't requested any services yet.",
                style: TextStyle(color: AppColors.textGrey)),
          );
        }
        return RefreshIndicator(
          onRefresh: cubit.loadMyBookings,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: state.myBookings.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final booking = state.myBookings[index];
              final busy = state.pendingActionBookingId == booking.id;
              return _BookingCard(
                booking: booking,
                trailing: booking.status.isCancellable
                    ? _SmallActionButton(
                        label: 'Cancel',
                        color: const Color(0xFFC62828),
                        busy: busy,
                        onTap: () => cubit.cancelBooking(booking.id),
                      )
                    // NEW — this is the fix: nothing could ever reach
                    // `completed` before because no button called
                    // completeBooking(). Shown on both the requester and
                    // provider side (see _ReceivedRequestsList below)
                    // since it's unconfirmed which role the backend
                    // actually authorizes for POST .../complete — tell me
                    // if it should only be on one side and I'll drop the
                    // other.
                    : booking.status == BookingStatus.approved
                        ? _SmallActionButton(
                            label: 'Mark Completed',
                            color: AppColors.primaryRed,
                            busy: busy,
                            onTap: () => cubit.completeBooking(booking.id),
                          )
                        : (booking.status == BookingStatus.completed && booking.groupId != null)
                            ? _SmallActionButton(
                                label: 'Rate',
                                color: AppColors.primaryRed,
                                busy: false,
                                onTap: () => _openRateDialog(context, booking, currentUserId),
                              )
                            : null,
              );
            },
          ),
        );
      },
    );
  }
}

/// Rate/update/delete dialog for a single completed booking — uses the
/// booking's own (service_id, group_id), so there's no ambiguity about
/// which group the rating belongs to.
///
/// CHANGED — uses findMyRating() (scans every page) instead of reading
/// state.ratings straight off the cubit (page 1 only, now that the list
/// endpoint is confirmed paginated). Also switched from BlocBuilder on
/// isLoadingList to a one-shot FutureBuilder, so RateServiceForm is never
/// unmounted mid-submit — see the comment on ServiceRatingsCubit's
/// mutation methods for why that mattered.
Future<void> _openRateDialog(BuildContext context, Booking booking, int? currentUserId) {
  return showDialog(
    context: context,
    builder: (_) => Dialog(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: BlocProvider(
          create: (_) => ServiceRatingsCubit(
            serviceId: booking.serviceId,
            groupId: booking.groupId!,
          ),
          child: Builder(
            builder: (context) {
              final cubit = context.read<ServiceRatingsCubit>();
              return FutureBuilder<ServiceRating?>(
                future: currentUserId == null
                    ? Future.value(null)
                    : cubit.findMyRating(currentUserId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const SizedBox(
                      height: 80,
                      child: Center(child: CircularProgressIndicator(color: AppColors.primaryRed)),
                    );
                  }
                  return RateServiceForm(existing: snapshot.data);
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}


class _ReceivedRequestsList extends StatelessWidget {
  final BookingsCubit cubit;
  const _ReceivedRequestsList({required this.cubit});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BookingsCubit, BookingsState>(
      builder: (context, state) {
        if (state.receivedStatus == BookingsStatus.loading && state.receivedBookings.isEmpty) {
          return const Center(child: CircularProgressIndicator(color: AppColors.primaryRed));
        }
        if (state.receivedStatus == BookingsStatus.error && state.receivedBookings.isEmpty) {
          return _ErrorRetry(
            message: state.errorMessage ?? 'Could not load received requests.',
            onRetry: cubit.loadReceivedBookings,
          );
        }
        if (state.receivedBookings.isEmpty) {
          return const Center(
            child: Text('No one has requested your services yet.',
                style: TextStyle(color: AppColors.textGrey)),
          );
        }
        return RefreshIndicator(
          onRefresh: cubit.loadReceivedBookings,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: state.receivedBookings.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final booking = state.receivedBookings[index];
              final busy = state.pendingActionBookingId == booking.id;
              return _BookingCard(
                booking: booking,
                showRequesterName: true,
                trailing: booking.status.isActionable
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SmallActionButton(
                            label: 'Reject',
                            color: const Color(0xFFC62828),
                            busy: busy,
                            onTap: () => _reject(context, booking.id),
                          ),
                          const SizedBox(width: 8),
                          _SmallActionButton(
                            label: 'Accept',
                            color: const Color(0xFF2E7D32),
                            busy: busy,
                            onTap: () => cubit.approveBooking(booking.id),
                          ),
                        ],
                      )
                    // NEW — see the matching comment in _MyRequestsList.
                    : booking.status == BookingStatus.approved
                        ? _SmallActionButton(
                            label: 'Mark Completed',
                            color: AppColors.primaryRed,
                            busy: busy,
                            onTap: () => cubit.completeBookingAsProvider(booking.id),
                          )
                        : null,
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _reject(BuildContext context, int bookingId) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject request'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(reasonController.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (reason == null) return; // dialog dismissed without choosing
    cubit.rejectBooking(bookingId, reason: reason.isEmpty ? 'Not specified' : reason);
  }
}

class _BookingCard extends StatelessWidget {
  final Booking booking;
  final Widget? trailing;
  final bool showRequesterName;

  const _BookingCard({
    required this.booking,
    this.trailing,
    this.showRequesterName = false,
  });

  Color get _statusColor {
    switch (booking.status) {
      case BookingStatus.approved:
        return const Color(0xFF2E7D32);
      case BookingStatus.rejected:
      case BookingStatus.cancelled:
        return const Color(0xFFC62828);
      case BookingStatus.completed:
        return const Color.fromARGB(255, 40, 105, 43);
      case BookingStatus.pending:
      case BookingStatus.unknown:
        return const Color(0xFFB26A00);
    }
  }

  String _formatScheduled(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}  ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  booking.serviceName ?? 'Service #${booking.serviceId}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration:
                    BoxDecoration(color: _statusColor, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  booking.status.label,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (showRequesterName && booking.requesterName != null) ...[
            const SizedBox(height: 4),
            Text('from ${booking.requesterName}',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5)),
          ],
          if (booking.scheduledAt != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.schedule, size: 14, color: AppColors.textGrey),
                const SizedBox(width: 4),
                Text(_formatScheduled(booking.scheduledAt!),
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey)),
              ],
            ),
          ],
          if (booking.city != null) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textGrey),
                const SizedBox(width: 4),
                Text(booking.city!, style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey)),
              ],
            ),
          ],
          if (booking.status == BookingStatus.rejected && booking.rejectionReason != null) ...[
            const SizedBox(height: 6),
            Text('Reason: ${booking.rejectionReason}',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFFC62828))),
          ],
          if (trailing != null) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: trailing),
          ],
        ],
      ),
    );
  }
}

class _SmallActionButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool busy;
  final VoidCallback onTap;

  const _SmallActionButton({
    required this.label,
    required this.color,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: ElevatedButton(
        onPressed: busy ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: Size.zero,
        ),
        child: busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: const TextStyle(color: AppColors.textGrey)),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}