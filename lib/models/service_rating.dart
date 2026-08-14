/// A single review left on a service.

import '../core/server_time.dart' show parseServerDateTime;

class ServiceRating {
  final int id;
  final int serviceId;
  final int? groupId;
  final int? userId;
  final String? userName;
  final int score; // 1–5
  final String? reviewText;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ServiceRating({
    required this.id,
    required this.serviceId,
    this.groupId,
    this.userId,
    this.userName,
    required this.score,
    this.reviewText,
    this.createdAt,
    this.updatedAt,
  });

  factory ServiceRating.fromJson(Map<String, dynamic> json) {
  final map = (json['data'] is Map<String, dynamic>)
      ? json['data'] as Map<String, dynamic>
      : json;

  // API returns "rater", not "user".
  final rater = map['rater'];
  final group = map['group'];

  return ServiceRating(
    id: _asInt(map['id']) ?? 0,
    // API response contains the service under "service"
    // and also under "rateable".
    serviceId: _asInt(
          map['service_id'] ??
          (map['service'] is Map ? map['service']['id'] : null) ??
          (map['rateable'] is Map ? map['rateable']['id'] : null),
        ) ??
        0,
    groupId: _asInt(
      group is Map ? group['id'] : map['group_id'],
    ),
    // IMPORTANT:
    // The API calls the person who created the rating "rater".
    userId: _asInt(
      rater is Map ? rater['id'] : map['user_id'],
    ),
    userName: rater is Map
        ? rater['name']?.toString()
        : null,
    score: _asInt(map['score']) ?? 0,
    reviewText: map['review_text']?.toString(),
    // The API uses "rated_at", not "created_at".
    createdAt: _asDate(
      map['created_at'] ?? map['rated_at'],
    ),
    updatedAt: _asDate(
      map['updated_at'] ?? map['edited_at'],
    ),
  );
  }
  static int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }
  static DateTime? _asDate(dynamic v) {
    if (v == null) return null;
    return parseServerDateTime(v.toString());
  }
}

/// The aggregate block from GET /services/{id}/ratings/stats.
///
/// Confirmed shape (real response, 2026-08):
/// { "data": { "service": {...}, "group": {...}, "total": 3,
///             "average": 2.3, "max_score": 5, "average_percent": 46 } }
///
/// IMPORTANT: this endpoint does NOT return a per-star breakdown at all —
/// there's no key here to get `distribution` from. ServiceRatingsCubit
/// always derives it separately, by scanning every rating via
/// ServiceRatingsRepository.getAllRatings() and computing it client-side
/// (see the fromRatings() factory below). This fromJson() factory only
/// fills in average/count/maxScore/averagePercent — distribution always
/// starts zeroed here and gets overwritten by the cubit right after.
class ServiceRatingStats {
  final double average;
  final int count;
  final int maxScore;
  final double averagePercent;

  /// Star (1–5) -> number of ratings with that score. Never comes from
  /// the /stats endpoint (see class doc) — either zeroed (fresh from
  /// fromJson) or computed via fromRatings().
  final Map<int, int> distribution;

  const ServiceRatingStats({
    required this.average,
    required this.count,
    required this.distribution,
    this.maxScore = 5,
    this.averagePercent = 0,
  });

  static const empty = ServiceRatingStats(
    average: 0,
    count: 0,
    distribution: {1: 0, 2: 0, 3: 0, 4: 0, 5: 0},
  );

  /// Percentage (0–100) of ratings that gave [star] stars.
  double percentageFor(int star) {
    if (count == 0) return 0;
    return (distribution[star] ?? 0) / count * 100;
  }

  factory ServiceRatingStats.fromJson(Map<String, dynamic> json) {
    final map = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    final average = _asDouble(map['average']) ?? 0;
    final count = _asInt(map['total']) ?? 0;
    final maxScore = _asInt(map['max_score']) ?? 5;
    final averagePercent = _asDouble(map['average_percent']) ??
        (maxScore == 0 ? 0 : average / maxScore * 100);

    return ServiceRatingStats(
      average: average,
      count: count,
      maxScore: maxScore,
      averagePercent: averagePercent,
      distribution: const {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}, // always filled in by the cubit
    );
  }

  /// Computes average/count/distribution directly from a list of
  /// ServiceRating — this is how the cubit builds the star breakdown
  /// that the /stats endpoint doesn't provide.
  factory ServiceRatingStats.fromRatings(List<ServiceRating> ratings) {
    final dist = <int, int>{for (var i = 1; i <= 5; i++) i: 0};
    var sum = 0;
    for (final r in ratings) {
      if (r.score >= 1 && r.score <= 5) dist[r.score] = (dist[r.score] ?? 0) + 1;
      sum += r.score;
    }
    return ServiceRatingStats(
      average: ratings.isEmpty ? 0 : sum / ratings.length,
      count: ratings.length,
      distribution: dist,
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
}