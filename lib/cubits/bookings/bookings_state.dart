import 'package:equatable/equatable.dart';
import '../../models/booking.dart';

enum BookingsStatus { initial, loading, loaded, error }

// CHANGED — now extends Equatable, matching the pattern already used by
// ServicesState (see services_state.dart), so BlocBuilder doesn't
// rebuild on no-op emits.
class BookingsState extends Equatable {
  final BookingsStatus myStatus;
  final BookingsStatus receivedStatus;
  final List<Booking> myBookings;
  final List<Booking> receivedBookings;
  final String? errorMessage;

  /// Id of the booking currently being approved/rejected/cancelled/
  /// completed, so the UI can show a small spinner on just that row
  /// instead of blocking the whole screen.
  final int? pendingActionBookingId;

  const BookingsState({
    this.myStatus = BookingsStatus.initial,
    this.receivedStatus = BookingsStatus.initial,
    this.myBookings = const [],
    this.receivedBookings = const [],
    this.errorMessage,
    this.pendingActionBookingId,
  });

  BookingsState copyWith({
    BookingsStatus? myStatus,
    BookingsStatus? receivedStatus,
    List<Booking>? myBookings,
    List<Booking>? receivedBookings,
    String? errorMessage,
    bool clearError = false,
    int? pendingActionBookingId,
    bool clearPendingAction = false,
  }) {
    return BookingsState(
      myStatus: myStatus ?? this.myStatus,
      receivedStatus: receivedStatus ?? this.receivedStatus,
      myBookings: myBookings ?? this.myBookings,
      receivedBookings: receivedBookings ?? this.receivedBookings,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingActionBookingId: clearPendingAction
          ? null
          : (pendingActionBookingId ?? this.pendingActionBookingId),
    );
  }

  @override
  List<Object?> get props => [
        myStatus,
        receivedStatus,
        myBookings,
        receivedBookings,
        errorMessage,
        pendingActionBookingId,
      ];
}