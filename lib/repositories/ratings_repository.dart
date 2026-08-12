// lib/repositories/ratings_repository.dart
import 'dart:ffi';

import '../core/api_client.dart';
import '../models/rating.dart';
import '../core/debug_log.dart';

/// One method per request in the "Community Emergency — Ratings API"
/// Postman collection.
class RatingsRepository {
  RatingsRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  /// GET /emergency/ratings/users/{user}?group_id=
  Future<List<Rating>> getRatingsForUser({required int userId, required int groupId}) async {
    final res = await _api.get('/emergency/ratings/users/$userId?group_id=$groupId');
    logJson('[RatingsRepository]-> res', res);
    final data = res['data'];
    logJson('[RatingsRepository]-> data', data);
    if (data is! List) return [];
    return data.whereType<Map<String, dynamic>>().map(Rating.fromJson).toList();
  }

  /// GET /emergency/ratings/my/given
  Future<List<Rating>> getMyGivenRatings({int? groupId}) async {
    final query = groupId != null ? '?group_id=$groupId' : '';
    final res = await _api.get('/emergency/ratings/my/given$query');
    logJson('[RatingsRepository]-> res', res);
    final data = res['data'];
    logJson('[RatingsRepository]-> data', data);
    if (data is! List) return [];
    return data.whereType<Map<String, dynamic>>().map(Rating.fromJson).toList();
  }

  /// GET /emergency/ratings/my/stats?group_id=
  Future<RatingStats> getMyStats({required int groupId}) async {
    final res = await _api.get('/emergency/ratings/my/stats?group_id=$groupId');
    logJson('[RatingsRepository]-> res', res);
    return RatingStats.fromJson(res);
  }

  /// POST /emergency/ratings
  Future<Rating> rateMember({
    required int groupId,
    required int ratedId,
    required int score,
  }) async {
    final res = await _api.post('/emergency/ratings', body: {
      'group_id': groupId,
      'rated_id': ratedId,
      'score': score,
    });
    logJson('[RatingsRepository]-> res', res);
    return Rating.fromJson(res);
  }

  /// PATCH /emergency/ratings/{rating}
  Future<Rating> editRating({required int ratingId, required int score}) async {
    final res = await _api.patch('/emergency/ratings/$ratingId', body: {'score': score});
    logJson('[RatingsRepository]-> res', res);
    return Rating.fromJson(res);
  }

  /// DELETE /emergency/ratings/{rating}
  Future<void> deleteRating(int ratingId) async {
    await _api.delete('/emergency/ratings/$ratingId');
  }

  /// PATCH /emergency/ratings/my/ratable
  /// Returns the value the server confirmed when present, otherwise the
  /// value we sent — the collection doesn't show a sample response body.
  Future<bool> setRatable(bool value) async {
    final res = await _api.patch('/emergency/ratings/my/ratable', body: {'is_ratable': value});
    logJson('[RatingsRepository]-> res', res);
    final data = res['data'];
    logJson('[RatingsRepository]-> data', data);
    if (data is Map && data['is_ratable'] is bool) return data['is_ratable'] as bool;
    logJson('[RatingsRepository]-> value', value);
    return value;
  }
}