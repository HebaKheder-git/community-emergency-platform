import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api_exception.dart';
import '../../repositories/bookings_repository.dart';
import 'bookings_state.dart';

class BookingsCubit extends Cubit<BookingsState> {
  BookingsCubit({BookingsRepository? repository})
      : _repository = repository ?? BookingsRepository(),
        super(const BookingsState());

  final BookingsRepository _repository;

  /// Call from the service card's "Request Now" button.
  Future<bool> requestService({
    required int serviceId,
    required double latitude,
    required double longitude,
    required String city,
    String? notes,
    required DateTime scheduledAt,
  }) async {
    try {
      await _repository.requestService(
        serviceId: serviceId,
        latitude: latitude,
        longitude: longitude,
        city: city,
        notes: notes,
        scheduledAt: scheduledAt,
      );
      // Refresh "my" list so the new pending request shows up immediately.
      await loadMyBookings();
      return true;
    } on ApiException catch (e) {
      emit(state.copyWith(errorMessage: e.message));
      return false;
    }
  }

  Future<void> loadMyBookings() async {
    emit(state.copyWith(myStatus: BookingsStatus.loading, clearError: true));
    try {
      final bookings = await _repository.myBookingRequests();
      emit(state.copyWith(
        myStatus: BookingsStatus.loaded,
        myBookings: bookings,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        myStatus: BookingsStatus.error,
        errorMessage: e.message,
      ));
    }
  }

  /// Only relevant for provider accounts — call when the "Received" tab
  /// is opened.
  Future<void> loadReceivedBookings() async {
    emit(state.copyWith(
        receivedStatus: BookingsStatus.loading, clearError: true));
    try {
      final bookings = await _repository.receivedBookings();
      emit(state.copyWith(
        receivedStatus: BookingsStatus.loaded,
        receivedBookings: bookings,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        receivedStatus: BookingsStatus.error,
        errorMessage: e.message,
      ));
    }
  }

  Future<void> cancelBooking(int bookingId) => _runRowAction(
        bookingId,
        () => _repository.cancelBooking(bookingId),
        refreshMy: true,
      );

  Future<void> approveBooking(int bookingId) => _runRowAction(
        bookingId,
        () => _repository.approveBooking(bookingId),
        refreshReceived: true,
      );

  Future<void> rejectBooking(int bookingId, {required String reason}) =>
      _runRowAction(
        bookingId,
        () => _repository.rejectBooking(bookingId, reason: reason),
        refreshReceived: true,
      );

  /// Call from the requester's side ("Services I Requested"). Same
  /// endpoint as [completeBookingAsProvider] — the backend is the one
  /// that actually decides who's allowed to complete a booking; this
  /// just refreshes the list the requester is looking at.
  Future<void> completeBooking(int bookingId) => _runRowAction(
        bookingId,
        () => _repository.completeBooking(bookingId),
        refreshMy: true,
      );

  /// Call from the provider's side ("Requested From Me").
  Future<void> completeBookingAsProvider(int bookingId) => _runRowAction(
        bookingId,
        () => _repository.completeBooking(bookingId),
        refreshReceived: true,
      );

  Future<void> _runRowAction(
    int bookingId,
    Future<void> Function() action, {
    bool refreshMy = false,
    bool refreshReceived = false,
  }) async {
    emit(state.copyWith(
      pendingActionBookingId: bookingId,
      clearError: true,
    ));
    try {
      await action();
      if (refreshMy) await loadMyBookings();
      if (refreshReceived) await loadReceivedBookings();
    } on ApiException catch (e) {
      emit(state.copyWith(errorMessage: e.message));
    } finally {
      emit(state.copyWith(clearPendingAction: true));
    }
  }
}