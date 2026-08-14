// lib/models/rating.dart
//
// Models for the "Community Emergency — Ratings API" collection
// (auth:sanctum + role:trusted, /emergency/ratings/*).

import '../core/server_time.dart' show parseServerDateTime;

class RatingUser {
  final int id;
  final String name;

  const RatingUser({required this.id, required this.name});

  factory RatingUser.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RatingUser(id: 0, name: '');
    return RatingUser(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}') ?? 0,
      name: (json['name'] ?? '').toString(),
    );
  }
}

/// ⚠️ ASSUMPTION: the collection only documents `"history": []` with no
/// sample entry shape. Adjust the field keys below once you see a real
/// non-empty `history` array from an edited rating.
class RatingHistoryEntry {
  final String? score;
  final DateTime? changedAt;

  const RatingHistoryEntry({this.score, this.changedAt});

  factory RatingHistoryEntry.fromJson(Map<String, dynamic> json) => RatingHistoryEntry(
        score: (json['score'] ?? json['old_score'])?.toString(),
        changedAt: json['changed_at'] != null
            ? parseServerDateTime(json['changed_at'].toString())
            : null,
      );
}

/// One row from GET /emergency/ratings/users/{user}, /my/given, or the
/// object returned by POST/PATCH /emergency/ratings.
class Rating {
  final int id;
  final int groupId;
  final int score;
  final DateTime? ratedAt;
  final bool isEdited;
  final RatingUser rater;
  final RatingUser rated;
  final List<RatingHistoryEntry> history;

  const Rating({
    required this.id,
    required this.groupId,
    required this.score,
    this.ratedAt,
    this.isEdited = false,
    required this.rater,
    required this.rated,
    this.history = const [],
  });

  bool get isPositive => score >= 4;

  factory Rating.fromJson(Map<String, dynamic> json) {
    final root = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
    int toInt(dynamic v) => v is int ? v : int.tryParse('${v ?? ''}') ?? 0;

    return Rating(
      id: toInt(root['id']),
      groupId: toInt(root['group_id']),
      score: toInt(root['score']),
      ratedAt: root['rated_at'] != null ? parseServerDateTime(root['rated_at'].toString()) : null,
      isEdited: root['is_edited'] == true,
      rater: RatingUser.fromJson(root['rater'] as Map<String, dynamic>?),
      rated: RatingUser.fromJson(root['rated'] as Map<String, dynamic>?),
      history: (root['history'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(RatingHistoryEntry.fromJson)
          .toList(),
    );
  }
}

/// Client-side aggregate for *another* member's ratings within a group.
/// There is no backend endpoint that returns aggregated stats for an
/// arbitrary user (only `/my/stats`, which is self-only) — so this is
/// computed from the raw list returned by GET /emergency/ratings/users/{user}.
class MemberRatingSummary {
  final int total;
  final int positive;
  final int negative;
  final double? average; 

  const MemberRatingSummary({this.total = 0, this.positive = 0, this.negative = 0,this.average = 0,});

  double get positivePercent => total == 0 ? 0 : (positive / total) * 100;

  /// 0..5, for reuse with RatingStarsDisplay(value: ...).
  double get starValue => total == 0 ? 0 : (positive / total) * 5;

  factory MemberRatingSummary.fromRatings(List<Rating> ratings) {
    final positive = ratings.where((r) => r.isPositive).length;
    final avg = ratings.isEmpty
        ? 0.0
        : (ratings.map((r) => r.score).reduce((a, b) => a + b) / ratings.length).toDouble();
    return MemberRatingSummary(
      total: ratings.length,
      positive: positive,
      negative: ratings.length - positive,
      average: avg ,
    );
  }
}

/// GET /emergency/ratings/my/stats
class RatingStats {
  final int? userId;
  final String? userName;
  final bool isRatable;
  final int? groupId;
  final String? groupName;
  final int total;
  final int positive;
  final int negative;
  final double positivePercent;
  final double? average;
  final bool qualifiesAdmin;

  const RatingStats({
    this.userId,
    this.userName,
    this.isRatable = true,
    this.groupId,
    this.groupName,
    this.total = 0,
    this.positive = 0,
    this.negative = 0,
    this.positivePercent = 0,
    this.average = 0.0,
    this.qualifiesAdmin = false,
  });

  /// 0..5, for reuse with RatingStarsDisplay(value: ...).
  double get starValue => (positivePercent / 100) * 5;

  factory RatingStats.fromJson(Map<String, dynamic> json) {
    final root = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
    final user = root['user'] as Map<String, dynamic>?;
    final group = root['group'] as Map<String, dynamic>?;
    double toDouble(dynamic v) => v == null ? 0 : (double.tryParse(v.toString()) ?? 0);
    int toInt(dynamic v) => v is int ? v : int.tryParse('${v ?? ''}') ?? 0;

    return RatingStats(
      userId: user?['id'] is int ? user!['id'] as int : int.tryParse('${user?['id']}'),
      userName: user?['name']?.toString(),
      isRatable: user?['is_ratable'] == true,
      groupId: group?['id'] is int ? group!['id'] as int : int.tryParse('${group?['id']}'),
      groupName: group?['name']?.toString(),
      total: toInt(root['total']),
      positive: toInt(root['positive']),
      negative: toInt(root['negative']),
      positivePercent: toDouble(root['positive_percent']),
      average: toDouble(root['average']), 
      qualifiesAdmin: root['qualifies_admin'] == true,
    );
  }
}