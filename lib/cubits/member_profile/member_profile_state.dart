import 'package:equatable/equatable.dart';
import '../../models/profile.dart';

enum MemberProfileStatus { initial, loading, loaded, failure }

class MemberProfileState extends Equatable {
  final MemberProfileStatus status;
  final ProfileModel? profile;
  final String? errorMessage;

  const MemberProfileState({
    this.status = MemberProfileStatus.initial,
    this.profile,
    this.errorMessage,
  });

  MemberProfileState copyWith({
    MemberProfileStatus? status,
    ProfileModel? profile,
    String? errorMessage,
  }) {
    return MemberProfileState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, profile, errorMessage];
}