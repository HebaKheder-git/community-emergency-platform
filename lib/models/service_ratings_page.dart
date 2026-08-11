import 'service_rating.dart';

/// One page of GET /services/{id}/ratings?group_id=...&page=N.
///
/// Confirmed shape (from a real response, 2026-08):
/// { "data": [...], "meta": { "current_page": 1, "last_page": 1, "total": 3 } }
/// — standard Laravel pagination. `data` holds the ServiceRating objects
/// (parsed the same way ServiceRatingsRepository always did); `meta`
/// gives the paging info.
class ServiceRatingsPage {
  final List<ServiceRating> ratings;
  final int currentPage;
  final int lastPage;
  final int total;

  const ServiceRatingsPage({
    required this.ratings,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  bool get hasMore => currentPage < lastPage;

  factory ServiceRatingsPage.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final ratings = rawData is List
        ? rawData.whereType<Map<String, dynamic>>().map(ServiceRating.fromJson).toList()
        : <ServiceRating>[];

    final meta =
        (json['meta'] is Map<String, dynamic>) ? json['meta'] as Map<String, dynamic> : const {};

    int asInt(dynamic v, int fallback) {
      if (v == null) return fallback;
      if (v is int) return v;
      return int.tryParse(v.toString()) ?? fallback;
    }

    return ServiceRatingsPage(
      ratings: ratings,
      currentPage: asInt(meta['current_page'], 1),
      lastPage: asInt(meta['last_page'], 1),
      total: asInt(meta['total'], ratings.length),
    );
  }
}