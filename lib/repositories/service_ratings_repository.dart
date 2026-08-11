import '../core/api_client.dart';
import '../models/service_rating.dart';
import '../models/service_ratings_page.dart';
import '../core/debug_log.dart';

/// Talks to the "App Service Ratings" endpoints of the Services API.
///
/// Paths copied verbatim from needed_from_api_collection.json ->
/// "App Service Ratings":
///   POST   /services/{service_id}/ratings
///   PATCH  /services/{service_id}/ratings/{rating_id}
///   DELETE /services/{service_id}/ratings/{rating_id}
///   GET    /services/{service_id}/ratings?group_id={group_id}         (paginated)
///   GET    /services/{service_id}/ratings/stats?group_id={group_id}   (aggregate, not paginated)
///
/// Per the collection's own description: rating a service requires a
/// *completed* booking in that same group_id — the backend enforces this,
/// not this repository. See ServiceDetailSheet for how group_id is
/// resolved on the client side.
class ServiceRatingsRepository {
  ServiceRatingsRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<ServiceRating> rateService({
    required int serviceId,
    required int groupId,
    required int score,
    String? reviewText,
  }) async {
    final body = {
      'group_id': groupId,
      'score': score,
      if (reviewText != null && reviewText.isNotEmpty) 'review_text': reviewText,
    };
    final json = await _api.post('/services/$serviceId/ratings', body: body);
    return ServiceRating.fromJson(json);
  }

  Future<ServiceRating> updateRating({
    required int serviceId,
    required int ratingId,
    int? score,
    String? reviewText,
  }) async {
    final body = {
      if (score != null) 'score': score,
      if (reviewText != null) 'review_text': reviewText,
    };
    final json =
        await _api.patch('/services/$serviceId/ratings/$ratingId', body: body);
    return ServiceRating.fromJson(json);
  }

  Future<void> deleteRating({required int serviceId, required int ratingId}) {
    return _api.delete('/services/$serviceId/ratings/$ratingId');
  }

  /// One page of the reviews list. Confirmed paginated (Laravel-style
  /// `meta: {current_page, last_page, total}`) — see ServiceRatingsPage.
  Future<ServiceRatingsPage> getRatingsPage({
    required int serviceId,
    required int groupId,
    int page = 1,
  }) async {
    final json =
        await _api.get('/services/$serviceId/ratings?group_id=$groupId&page=$page');
    return ServiceRatingsPage.fromJson(json);
  }

  /// Walks every page and concatenates. Only for cases where correctness
  /// across the *entire* set matters more than the extra requests — e.g.
  /// checking whether the current user already has a rating before
  /// showing the "Rate" dialog. Don't use this to populate a long,
  /// browsable review list — use getRatingsPage + "load more" for that
  /// (see ServiceRatingsCubit.loadMore).
  Future<List<ServiceRating>> getAllRatings({
    required int serviceId,
    required int groupId,
  }) async {
    final all = <ServiceRating>[];
    var page = 1;
    while (true) {
      final result = await getRatingsPage(serviceId: serviceId, groupId: groupId, page: page);
      all.addAll(result.ratings);
      if (!result.hasMore || result.ratings.isEmpty) break;
      page++;
    }
    return all;
  }

  Future<ServiceRatingStats> getStats({
    required int serviceId,
    required int groupId,
  }) async {
    final json =
        await _api.get('/services/$serviceId/ratings/stats?group_id=$groupId');
    logJson('[ServicesRepository] GET /services/$serviceId/ratings/stats -> json', json);
    return ServiceRatingStats.fromJson(json);
  }
}