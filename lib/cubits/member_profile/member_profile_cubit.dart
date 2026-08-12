import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../repositories/profile_repository.dart';
import 'member_profile_state.dart';

/// Drives MemberProfileScreen. Deliberately separate from ProfileCubit,
/// which owns *editing your own* profile and carries save/upload
/// semantics that don't apply to a read-only view of someone else's.
class MemberProfileCubit extends Cubit<MemberProfileState> {
  MemberProfileCubit({ProfileRepository? repository})
      : _repository = repository ?? ProfileRepository(),
        super(const MemberProfileState());

  final ProfileRepository _repository;

  Future<void> loadProfile(int userId) async {
    emit(state.copyWith(status: MemberProfileStatus.loading));
    try {
      final profile = await _repository.getUserProfile(userId);
      emit(state.copyWith(status: MemberProfileStatus.loaded, profile: profile));
    } on ApiException catch (e) {
      emit(state.copyWith(status: MemberProfileStatus.failure, errorMessage: e.message));
    }
  }
}