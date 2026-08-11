import '../core/api_client.dart';
import '../models/booking.dart';

/// Talks to the "App Bookings" endpoints of the Services API.
///
/// Paths copied verbatim from needed_from_api_collection.json ->
/// "App Bookings":
///   POST /services/{service_id}/bookings
///   GET  /services/bookings/my
///   GET  /services/bookings/received
///   POST /services/bookings/{id}/approve
///   POST /services/bookings/{id}/reject
///   POST /services/bookings/{id}/complete
///   POST /services/bookings/{id}/cancel
class BookingsRepository {
  BookingsRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  /// "Request Now" — books [serviceId].
  Future<Booking> requestService({
    required int serviceId,
    required double latitude,
    required double longitude,
    required String city,
    String? notes,
    required DateTime scheduledAt,
  }) async {
    final body = {
      'latitude': latitude,
      'longitude': longitude,
      'city': city,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      'scheduled_at': _formatDateTime(scheduledAt),
    };
    final json = await _api.post('/services/$serviceId/bookings', body: body);
    return Booking.fromJson(json);
  }

  /// "Services I Requested" — bookings the current user made.
  Future<List<Booking>> myBookingRequests() async {
    final json = await _api.get('/services/bookings/my');
    return _asBookingList(json);
  }

  /// "Services Requested from Me" — bookings received as a provider.
  Future<List<Booking>> receivedBookings() async {
    final json = await _api.get('/services/bookings/received');
    return _asBookingList(json);
  }

  Future<Booking> approveBooking(int bookingId) async {
    final json = await _api.post('/services/bookings/$bookingId/approve');
    return Booking.fromJson(json);
  }

  Future<Booking> rejectBooking(int bookingId, {required String reason}) async {
    final json = await _api.post(
      '/services/bookings/$bookingId/reject',
      body: {'rejection_reason': reason},
    );
    return Booking.fromJson(json);
  }

  Future<Booking> completeBooking(int bookingId) async {
    final json = await _api.post('/services/bookings/$bookingId/complete');
    return Booking.fromJson(json);
  }

  Future<Booking> cancelBooking(int bookingId) async {
    final json = await _api.post('/services/bookings/$bookingId/cancel');
    return Booking.fromJson(json);
  }

  List<Booking> _asBookingList(Map<String, dynamic> json) {
    final raw = json['data'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(Booking.fromJson)
          .toList();
    }
    return const [];
  }

  String _formatDateTime(DateTime dt) {
    // Matches the "YYYY-MM-DD HH:mm:ss" format used in the sample body
    // of "Book a Service" (e.g. "2026-08-01 10:00:00").
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }
}