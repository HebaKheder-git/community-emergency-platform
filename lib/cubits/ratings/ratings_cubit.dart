import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../models/rating.dart';
import '../../repositories/ratings_repository.dart';
import 'ratings_state.dart';

/// Drives every ratings-related surface: the member-profile "rate this
/// person" view, the "My ratings" card on EditProfileScreen, and the
/// "Allow account rating" toggle in Settings. One instance per screen,
/// same lifecycle pattern as ProfileCubit/LocationCubit.
class RatingsCubit extends Cubit<RatingsState> {
  RatingsCubit({RatingsRepository? repository})
      : _repository = repository ?? RatingsRepository(),
        super(const RatingsState());

  final RatingsRepository _repository;

  /// Member-profile view: fetches every rating [userId] received in
  /// [groupId], derives the aggregate, and — if [myUserId] is given —
  /// finds whether the current user already rated them.
  Future<void> loadForMember({
    required int userId,
    required int groupId,
    int? myUserId,
  }) async {
    emit(state.copyWith(status: RatingsStatus.loading));
    try {
      final ratings = await _repository.getRatingsForUser(userId: userId, groupId: groupId);
      Rating? mine;
      if (myUserId != null) {
        for (final r in ratings) {
          if (r.rater.id == myUserId) {
            mine = r;
            break;
          }
        }
      }
      emit(state.copyWith(
        status: RatingsStatus.loaded,
        memberRatings: ratings,
        memberSummary: MemberRatingSummary.fromRatings(ratings),
        myRatingForMember: mine,
        clearMyRatingForMember: mine == null,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(status: RatingsStatus.failure, errorMessage: e.message));
    }
  }

  /// EditProfileScreen's "My ratings" card.
  Future<void> loadMyStats(int groupId) async {
    emit(state.copyWith(status: RatingsStatus.loading));
    try {
      final stats = await _repository.getMyStats(groupId: groupId);
      emit(state.copyWith(status: RatingsStatus.loaded, myStats: stats));
    } on ApiException catch (e) {
      emit(state.copyWith(status: RatingsStatus.failure, errorMessage: e.message));
    }
  }

  /// Rates [userId], or edits the rating already on file if the current
  /// user rated them before (one rating per group/rater/rated, per spec).
  Future<void> rateMember({
    required int groupId,
    required int userId,
    required int score,
  }) async {
    emit(state.copyWith(status: RatingsStatus.mutating));
    try {
      final existing = state.myRatingForMember;
      final updated = existing != null
          ? await _repository.editRating(ratingId: existing.id, score: score)
          : await _repository.rateMember(groupId: groupId, ratedId: userId, score: score);

      final newList = [
        for (final r in state.memberRatings)
          if (r.id == updated.id) updated else r,
        if (existing == null) updated,
      ];
      emit(state.copyWith(
        status: RatingsStatus.mutated,
        memberRatings: newList,
        memberSummary: MemberRatingSummary.fromRatings(newList),
        myRatingForMember: updated,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(status: RatingsStatus.failure, errorMessage: e.message));
    }
  }

  Future<void> deleteMyRatingForMember() async {
    final existing = state.myRatingForMember;
    if (existing == null) return;
    emit(state.copyWith(status: RatingsStatus.mutating));
    try {
      await _repository.deleteRating(existing.id);
      final newList = state.memberRatings.where((r) => r.id != existing.id).toList();
      emit(state.copyWith(
        status: RatingsStatus.mutated,
        memberRatings: newList,
        memberSummary: MemberRatingSummary.fromRatings(newList),
        clearMyRatingForMember: true,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(status: RatingsStatus.failure, errorMessage: e.message));
    }
  }

  /// Settings' "Allow account rating" toggle.
  Future<bool> setRatable(bool value) async {
    try {
      return await _repository.setRatable(value);
    } on ApiException catch (e) {
      emit(state.copyWith(status: RatingsStatus.failure, errorMessage: e.message));
      rethrow;
    }
  }
}