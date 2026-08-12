import 'package:equatable/equatable.dart';
import '../../models/rating.dart';

enum RatingsStatus { initial, loading, loaded, mutating, mutated, failure }

class RatingsState extends Equatable {
  final RatingsStatus status;

  // "member view" (Members sheet → profile)
  final List<Rating> memberRatings;
  final MemberRatingSummary memberSummary;
  final Rating? myRatingForMember;

  // "own profile" (EditProfileScreen "My ratings")
  final RatingStats? myStats;

  final String? errorMessage;
  final Map<String, List<String>> fieldErrors;

  const RatingsState({
    this.status = RatingsStatus.initial,
    this.memberRatings = const [],
    this.memberSummary = const MemberRatingSummary(),
    this.myRatingForMember,
    this.myStats,
    this.errorMessage,
    this.fieldErrors = const {},
  });

  RatingsState copyWith({
    RatingsStatus? status,
    List<Rating>? memberRatings,
    MemberRatingSummary? memberSummary,
    Rating? myRatingForMember,
    bool clearMyRatingForMember = false,
    RatingStats? myStats,
    String? errorMessage,
    Map<String, List<String>>? fieldErrors,
  }) {
    return RatingsState(
      status: status ?? this.status,
      memberRatings: memberRatings ?? this.memberRatings,
      memberSummary: memberSummary ?? this.memberSummary,
      myRatingForMember:
          clearMyRatingForMember ? null : (myRatingForMember ?? this.myRatingForMember),
      myStats: myStats ?? this.myStats,
      errorMessage: errorMessage,
      fieldErrors: fieldErrors ?? const {},
    );
  }

  @override
  List<Object?> get props =>
      [status, memberRatings, memberSummary, myRatingForMember, myStats, errorMessage, fieldErrors];
}