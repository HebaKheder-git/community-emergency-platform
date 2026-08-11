import 'package:equatable/equatable.dart';
import '../../models/service_rating.dart';

class ServiceRatingsState extends Equatable {
  final bool isLoadingList;
  final bool isLoadingMore; // NEW — "load more reviews" in flight
  final bool isLoadingStats;
  final String? listError;
  final String? statsError;
  final List<ServiceRating> ratings;
  final ServiceRatingStats? stats;

  // NEW — pagination bookkeeping from the ratings list endpoint's
  // Laravel-style `meta` block (current_page/last_page/total).
  final int currentPage;
  final int lastPage;
  final int total;

  final bool isSubmitting;
  final String? submitError;

  const ServiceRatingsState({
    this.isLoadingList = false,
    this.isLoadingMore = false,
    this.isLoadingStats = false,
    this.listError,
    this.statsError,
    this.ratings = const [],
    this.stats,
    this.currentPage = 1,
    this.lastPage = 1,
    this.total = 0,
    this.isSubmitting = false,
    this.submitError,
  });

  bool get hasMorePages => currentPage < lastPage;

  ServiceRatingsState copyWith({
    bool? isLoadingList,
    bool? isLoadingMore,
    bool? isLoadingStats,
    String? listError,
    bool clearListError = false,
    String? statsError,
    bool clearStatsError = false,
    List<ServiceRating>? ratings,
    ServiceRatingStats? stats,
    int? currentPage,
    int? lastPage,
    int? total,
    bool? isSubmitting,
    String? submitError,
    bool clearSubmitError = false,
  }) {
    return ServiceRatingsState(
      isLoadingList: isLoadingList ?? this.isLoadingList,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isLoadingStats: isLoadingStats ?? this.isLoadingStats,
      listError: clearListError ? null : (listError ?? this.listError),
      statsError: clearStatsError ? null : (statsError ?? this.statsError),
      ratings: ratings ?? this.ratings,
      stats: stats ?? this.stats,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      total: total ?? this.total,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitError: clearSubmitError ? null : (submitError ?? this.submitError),
    );
  }

  @override
  List<Object?> get props => [
        isLoadingList,
        isLoadingMore,
        isLoadingStats,
        listError,
        statsError,
        ratings,
        stats,
        currentPage,
        lastPage,
        total,
        isSubmitting,
        submitError,
      ];
}