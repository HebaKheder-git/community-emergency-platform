/// Status of a service booking, as returned by the backend.
///
/// Mirrors the actions exposed in the "App Bookings" Postman folder:
/// approve -> approved, reject -> rejected, complete -> completed,
/// cancel -> cancelled.
///
/// ASSUMPTION: a freshly created booking starts as `pending` — this isn't
/// stated anywhere in the collection, please confirm with Yosef.
 
import '../core/server_time.dart' show parseServerDateTime;
 

enum BookingStatus { pending, approved, rejected, completed, cancelled, unknown }

BookingStatus bookingStatusFromString(String? raw) {
  switch ((raw ?? '').toLowerCase()) {
    case 'pending':
      return BookingStatus.pending;
    case 'approved':
      return BookingStatus.approved;
    case 'rejected':
      return BookingStatus.rejected;
    case 'completed':
      return BookingStatus.completed;
    case 'cancelled':
    case 'canceled':
      return BookingStatus.cancelled;
    default:
      return BookingStatus.unknown;
  }
}

extension BookingStatusX on BookingStatus {
  /// ASSUMPTION: only `pending` bookings can be cancelled — matches your
  /// wording ("cancel the request if it is still pending"). Confirm this
  /// is also how the backend validates it, not just the UI.
  bool get isCancellable => this == BookingStatus.pending;

  /// Whether the provider can still approve/reject this booking.
  bool get isActionable => this == BookingStatus.pending;

  String get label {
    switch (this) {
      case BookingStatus.pending:
        return 'Pending';
      case BookingStatus.approved:
        return 'Approved';
      case BookingStatus.rejected:
        return 'Rejected';
      case BookingStatus.completed:
        return 'Completed';
      case BookingStatus.cancelled:
        return 'Cancelled';
      case BookingStatus.unknown:
        return 'Unknown';
    }
  }
}

/// A single service booking/request.
///
/// NOTE: the Postman collection has no saved example *responses* for any
/// booking endpoint — only request bodies. The field names below are a
/// best guess based on:
///   - the "Book a Service" request body (city, notes, scheduled_at,
///     latitude, longitude)
///   - its test script, which reads `json.data.id` and
///     `json.data.group.id` from the response
///   - the Laravel/`data`-wrapper convention already used by ApiClient
///
/// Please hit "Book a Service" / "My Booking Requests" / "Received
/// Bookings" once against the real server and paste a sample response —
/// I'll correct this to match exactly.
class Booking {
  final int id;
  final int serviceId;
  final String? serviceName;
  final int? requesterId;
  final String? requesterName;
  final int? providerId;
  final String? providerName;
  final BookingStatus status;
  final String? notes;
  final String? city;
  final double? latitude;
  final double? longitude;
  final DateTime? scheduledAt;
  final String? rejectionReason;
  final int? groupId;
  final DateTime? createdAt;

  const Booking({
    required this.id,
    required this.serviceId,
    this.serviceName,
    this.requesterId,
    this.requesterName,
    this.providerId,
    this.providerName,
    required this.status,
    this.notes,
    this.city,
    this.latitude,
    this.longitude,
    this.scheduledAt,
    this.rejectionReason,
    this.groupId,
    this.createdAt,
  });

  factory Booking.fromJson(Map<String, dynamic> json) {
    // Some endpoints may wrap the object in {"data": {...}}; unwrap once.
    final map = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    final service = map['service'];
    final requester = map['requester'] ?? map['user'];
    final provider = map['provider'];
    final group = map['group'];

    return Booking(
      id: _asInt(map['id']) ?? 0,
      serviceId: _asInt(map['service_id']) ??
          _asInt(service is Map ? service['id'] : null) ??
          0,
      serviceName: service is Map ? service['name'] as String? : null,
      requesterId: _asInt(map['user_id'] ?? map['requester_id']) ??
          _asInt(requester is Map ? requester['id'] : null),
      requesterName: requester is Map ? requester['name'] as String? : null,
      providerId: _asInt(provider is Map ? provider['id'] : null),
      providerName: provider is Map ? provider['name'] as String? : null,
      status: bookingStatusFromString(map['status'] as String?),
      notes: map['notes'] as String?,
      city: map['city'] as String?,
      latitude: _asDouble(map['latitude']),
      longitude: _asDouble(map['longitude']),
      scheduledAt: _asDate(map['scheduled_at']),
      rejectionReason: map['rejection_reason'] as String?,
      groupId: _asInt(group is Map ? group['id'] : map['group_id']),
      createdAt: _asDate(map['created_at']),
    );
  }

  static int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  static double? _asDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static DateTime? _asDate(dynamic v) {
    if (v == null) return null;
    return parseServerDateTime(v.toString());
  }
}