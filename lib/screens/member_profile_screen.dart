// lib/screens/member_profile_screen.dart
//
// Read-only "view another member's profile" screen — opened from the
// Members sheet in CommunityChatScreen via the new profile icon button.
// Visual layout mirrors EditProfileScreen, but nothing here is editable.
//
// LINKED TO:
//   - GET    /users/{user}/profile           via MemberProfileCubit
//   - GET    /emergency/ratings/users/{user}  via RatingsCubit.loadForMember
//   - POST   /emergency/ratings               via RatingsCubit.rateMember
//   - PATCH  /emergency/ratings/{rating}       via RatingsCubit.rateMember (edit path)
//   - DELETE /emergency/ratings/{rating}       via RatingsCubit.deleteMyRatingForMember
//
// NOTE: `groupId` must be the group both users share — the same one the
// Members sheet this was opened from belongs to.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../cubits/member_profile/member_profile_cubit.dart';
import '../cubits/member_profile/member_profile_state.dart';
import '../cubits/ratings/ratings_cubit.dart';
import '../cubits/ratings/ratings_state.dart';
import '../core/token_storage.dart';
import '../widgets/rating_stars.dart';

class MemberProfileScreen extends StatefulWidget {
  final int userId;
  final int groupId;
  final String? initialName;
  final String? initialAvatarUrl;

  const MemberProfileScreen({
    super.key,
    required this.userId,
    required this.groupId,
    this.initialName,
    this.initialAvatarUrl,
  });

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  late final MemberProfileCubit _profileCubit;
  late final RatingsCubit _ratingsCubit;
  int? _myId;

  @override
  void initState() {
    super.initState();
    _profileCubit = MemberProfileCubit()..loadProfile(widget.userId);
    _ratingsCubit = RatingsCubit();
    _loadRatings();
  }

  Future<void> _loadRatings() async {
    _myId = await TokenStorage().readId();
    if (!mounted) return;
    _ratingsCubit.loadForMember(
      userId: widget.userId,
      groupId: widget.groupId,
      myUserId: _myId,
    );
  }

  @override
  void dispose() {
    _profileCubit.close();
    _ratingsCubit.close();
    super.dispose();
  }

  Future<void> _rate(int score) async {
    await _ratingsCubit.rateMember(groupId: widget.groupId, userId: widget.userId, score: score);
    if (!mounted) return;
    if (_ratingsCubit.state.status == RatingsStatus.failure) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_ratingsCubit.state.errorMessage ?? 'Could not submit rating.')),
      );
    }
  }

  Future<void> _removeRating() async {
    await _ratingsCubit.deleteMyRatingForMember();
    if (!mounted) return;
    if (_ratingsCubit.state.status == RatingsStatus.failure) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_ratingsCubit.state.errorMessage ?? 'Could not remove rating.')),
      );
    }
  }

  String _labelForRole(String role) {
    switch (role) {
      case 'rescuer':
        return 'Rescuer';
      case 'trusted':
        return 'Trusted member';
      default:
        return role.isEmpty ? role : role[0].toUpperCase() + role.substring(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _profileCubit),
        BlocProvider.value(value: _ratingsCubit),
      ],
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F2),
        body: SafeArea(
          child: Column(
            children: [
              // ── App bar ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: AppColors.textDark, size: 22),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const Text(
                      'Profile',
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textDark),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: BlocBuilder<MemberProfileCubit, MemberProfileState>(
                  builder: (context, state) {
                    final loading =
                        state.status == MemberProfileStatus.loading && state.profile == null;
                    if (loading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (state.status == MemberProfileStatus.failure && state.profile == null) {
                      return Center(
                        child: Text(
                          state.errorMessage ?? 'Could not load this profile.',
                          style: const TextStyle(color: AppColors.textGrey),
                        ),
                      );
                    }

                    final profile = state.profile;
                    final name = profile?.name ?? widget.initialName ?? '—';
                    final avatarUrl = profile?.avatarUrl ?? widget.initialAvatarUrl;

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Avatar ─────────────────────────────────────
                          Center(
                            child: Container(
                              width: 110,
                              height: 110,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFF3D3B8E), width: 2.5),
                                color: const Color(0xFFE8E8E8),
                              ),
                              child: ClipOval(
                                child: (avatarUrl != null && avatarUrl.isNotEmpty)
                                    ? Image.network(
                                        avatarUrl,
                                        fit: BoxFit.cover,
                                        width: 110,
                                        height: 110,
                                        errorBuilder: (_, __, ___) => const Icon(
                                          Icons.person_rounded,
                                          size: 64,
                                          color: AppColors.textGrey,
                                        ),
                                      )
                                    : const Icon(Icons.person_rounded,
                                        size: 64, color: AppColors.textGrey),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Center(
                            child: Text(
                              name,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textDark),
                            ),
                          ),
                          const SizedBox(height: 24),

                          if ((profile?.bio ?? '').isNotEmpty) ...[
                            const _FieldLabel('Bio'),
                            const SizedBox(height: 8),
                            _ReadOnlyField(
                              child: Text(profile!.bio!,
                                  style: const TextStyle(fontSize: 15, color: AppColors.textDark)),
                            ),
                            const SizedBox(height: 20),
                          ],

                          if (profile != null && profile.roles.isNotEmpty) ...[
                            const _FieldLabel('Roles'),
                            const SizedBox(height: 8),
                            _ReadOnlyField(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: profile.roles
                                    .map((role) => Chip(
                                          label: Text(_labelForRole(role)),
                                          backgroundColor: const Color(0xFFFFF0EF),
                                          labelStyle: const TextStyle(color: AppColors.primaryRed),
                                        ))
                                    .toList(),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],

                          if ((profile?.phone ?? '').isNotEmpty) ...[
                            const _FieldLabel('Phone'),
                            const SizedBox(height: 8),
                            _ReadOnlyField(
                              child: Text(profile!.phone!,
                                  style: const TextStyle(fontSize: 15, color: AppColors.textDark)),
                            ),
                            const SizedBox(height: 20),
                          ],

                          // ── Rating ───────────────────────────────────────
                          const _FieldLabel('Rating'),
                          const SizedBox(height: 8),
                          BlocBuilder<RatingsCubit, RatingsState>(
                            builder: (context, ratingsState) {
                              final loadingRatings = ratingsState.status == RatingsStatus.loading;
                              final mutating = ratingsState.status == RatingsStatus.mutating;
                              final summary = ratingsState.memberSummary;
                              final myRating = ratingsState.myRatingForMember;
                              final isSelf = _myId != null && _myId == widget.userId;

                              return _ReadOnlyField(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (loadingRatings)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 8),
                                        child: Center(
                                          child: SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          ),
                                        ),
                                      )
                                    else ...[
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            summary.total == 0 ? '—' : summary.average!.toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          RatingStarsDisplay(value: summary.starValue, size: 22),
                                          Text(
                                            summary.total == 0
                                                ? 'No ratings yet'
                                                : '${summary.total} rating${summary.total == 1 ? '' : 's'}',
                                            style:
                                                const TextStyle(fontSize: 13, color: AppColors.textGrey),
                                          ),
                                        ],
                                      ),
                                      if (!isSelf) ...[
                                        const SizedBox(height: 14),
                                        const SizedBox(height: 14),
                                        RatingStarsInput(
                                          value: myRating?.score ?? 0, // 0 يعني لم يقيم بعد
                                          onChanged: (newScore) {
                                            if (newScore > 0) {
                                              _rate(newScore); // ← يرسل 1-5
                                            } else {
                                              _removeRating(); // إذا اختار 0، يحذف التقييم
                                            }
                                          },
                                          size: 32,
                                        ),
                                        if (myRating != null) ...[
                                          const SizedBox(height: 8),
                                          Center(
                                            child: TextButton(
                                              onPressed: mutating ? null : _removeRating,
                                              child: const Text(
                                                'Remove my rating',
                                                style: TextStyle(color: AppColors.textGrey, fontSize: 13),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textDark),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  final Widget child;
  const _ReadOnlyField({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: child,
    );
  }
}