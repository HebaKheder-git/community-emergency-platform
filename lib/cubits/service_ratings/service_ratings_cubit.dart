import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api_exception.dart';
import '../../models/service_rating.dart';
import '../../repositories/service_ratings_repository.dart';
import 'service_ratings_state.dart';

/// One instance = one (serviceId, groupId) pair — create fresh whenever
/// the user opens a service's detail/ratings view, don't share across
/// services like BookingsCubit is shared.
class ServiceRatingsCubit extends Cubit<ServiceRatingsState> {
  ServiceRatingsCubit({
    required this.serviceId,
    required this.groupId,
    ServiceRatingsRepository? repository,
  })  : _repository = repository ?? ServiceRatingsRepository(),
        super(const ServiceRatingsState());

  final int serviceId;
  final int groupId;
  final ServiceRatingsRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(
      isLoadingList: true,
      isLoadingStats: true,
      clearListError: true,
      clearStatsError: true,
    ));
    await Future.wait([_loadList(page: 1), _loadStats()]);
  }

  /// Fetches the next page and appends it — call from a "Load more
  /// reviews" button. No-ops if already loading or already on the last
  /// page.
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMorePages) return;
    emit(state.copyWith(isLoadingMore: true));
    await _loadList(page: state.currentPage + 1);
  }

  Future<void> _loadList({required int page}) async {
    try {
      final result = await _repository.getRatingsPage(
        serviceId: serviceId,
        groupId: groupId,
        page: page,
      );
      final ratings = page == 1 ? result.ratings : [...state.ratings, ...result.ratings];
      emit(state.copyWith(
        isLoadingList: false,
        isLoadingMore: false,
        ratings: ratings,
        currentPage: result.currentPage,
        lastPage: result.lastPage,
        total: result.total,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(isLoadingList: false, isLoadingMore: false, listError: e.message));
    } catch (e) {
      emit(state.copyWith(
          isLoadingList: false, isLoadingMore: false, listError: 'Could not load reviews.'));
    }
  }

  Future<void> _loadStats() async {
    try {
      // CHANGED — confirmed real response (2026-08): GET .../ratings/stats
      // returns { total, average, max_score, average_percent } and NEVER
      // a per-star breakdown — there's no heuristic to detect here, it
      // simply isn't in this endpoint. So `distribution` always comes
      // from scanning the actual ratings via getAllRatings() (walks every
      // page), while average/count still come from the cheap, trusted
      // /stats call.
      final results = await Future.wait([
        _repository.getStats(serviceId: serviceId, groupId: groupId),
        _repository.getAllRatings(serviceId: serviceId, groupId: groupId),
      ]);
      final stats = results[0] as ServiceRatingStats;
      final allRatings = results[1] as List<ServiceRating>;
      final distribution = ServiceRatingStats.fromRatings(allRatings).distribution;

      emit(state.copyWith(
        isLoadingStats: false,
        stats: ServiceRatingStats(
          average: stats.average,
          count: stats.count,
          maxScore: stats.maxScore,
          averagePercent: stats.averagePercent,
          distribution: distribution,
        ),
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(isLoadingStats: false, statsError: e.message));
    } catch (e) {
      emit(state.copyWith(
          isLoadingStats: false, statsError: 'Could not load rating stats.'));
    }
  }

  /// Scans every page (not just whatever's loaded in `state`) to find the
  /// current user's own rating. Used right before showing the "Rate"
  /// dialog/form so create-vs-update is correct even when a service has
  /// enough reviews to span multiple pages — deliberately independent of
  /// `state.ratings`, which may only hold page 1.
  Future<ServiceRating?> findMyRating(int userId) async {
    final all = await _repository.getAllRatings(serviceId: serviceId, groupId: groupId);
    for (final r in all) {
      if (r.userId == userId) return r;
    }
    return null;
  }

  /// CHANGED — used to call load() after every mutation, which re-emitted
  /// isLoadingList/isLoadingStats: true. Any BlocBuilder that swaps to a
  /// spinner on isLoadingList (e.g. the old "Rate" dialog) would then
  /// unmount RateServiceForm mid-await, breaking the pop-on-success check.
  /// Now: patch `ratings`/`total` locally from the mutation's own
  /// response (no list re-fetch needed), and refresh `stats` in the
  /// background from the dedicated /stats endpoint — which isn't affected
  /// by list pagination, unlike a client-side recompute would be.
  Future<bool> submit({required int score, String? reviewText}) async {
    emit(state.copyWith(isSubmitting: true, clearSubmitError: true));
    try {
      final created = await _repository.rateService(
        serviceId: serviceId,
        groupId: groupId,
        score: score,
        reviewText: reviewText,
      );
      emit(state.copyWith(
        isSubmitting: false,
        ratings: [created, ...state.ratings],
        total: state.total + 1,
      ));
      _loadStats(); // fire-and-forget background refresh
      return true;
    } on ApiException catch (e) {
      emit(state.copyWith(isSubmitting: false, submitError: e.message));
      return false;
    }
  }

  Future<bool> update({
    required int ratingId,
    required int score,
    String? reviewText,
  }) async {
    emit(state.copyWith(isSubmitting: true, clearSubmitError: true));
    try {
      final updated = await _repository.updateRating(
        serviceId: serviceId,
        ratingId: ratingId,
        score: score,
        reviewText: reviewText,
      );
      emit(state.copyWith(
        isSubmitting: false,
        ratings: [for (final r in state.ratings) if (r.id == ratingId) updated else r],
      ));
      _loadStats();
      return true;
    } on ApiException catch (e) {
      emit(state.copyWith(isSubmitting: false, submitError: e.message));
      return false;
    }
  }

  Future<bool> delete(int ratingId) async {
    emit(state.copyWith(isSubmitting: true, clearSubmitError: true));
    try {
      await _repository.deleteRating(serviceId: serviceId, ratingId: ratingId);
      emit(state.copyWith(
        isSubmitting: false,
        ratings: state.ratings.where((r) => r.id != ratingId).toList(),
        total: state.total > 0 ? state.total - 1 : 0,
      ));
      _loadStats();
      return true;
    } on ApiException catch (e) {
      emit(state.copyWith(isSubmitting: false, submitError: e.message));
      return false;
    }
  }
}