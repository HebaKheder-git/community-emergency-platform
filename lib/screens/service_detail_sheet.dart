import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../models/service.dart';
import '../models/service_rating.dart';
import '../cubits/service_ratings/service_ratings_cubit.dart';
import '../cubits/service_ratings/service_ratings_state.dart';
import '../widgets/rating_stars.dart';
import '../widgets/rate_service_form.dart';

/// Opened by tapping a service card on ServiceProvidersScreen. Shows the
/// service's full info plus its ratings: average score, star
/// distribution/percentages, and the review list — the three things
/// asked for — without adding anything to the card itself, so the
/// browsing list stays uncluttered.
///
/// GROUP CONTEXT — every ratings endpoint requires a `group_id`.
///   - [contextGroupId] — the group to fetch/show ratings under. The
///     caller now resolves this from the user's own emergency group
///     (EmergencyGroupCubit.state.homeGroupInfo?.groupId, i.e.
///     GET /emergency/my-group), so ratings show up for a service even
///     if the viewer has never booked it. Null only if the user isn't an
///     active member of any group yet.
///   - [ratableGroupId] — separate from the above, and still sourced
///     from a `completed` booking for this exact service. This one HAS
///     to come from a booking, because the API's own rule is "requires a
///     completed booking in the same group_id" — there's no other way to
///     satisfy that. Null hides the rate form instead of letting the
///     user hit a guaranteed 422.
class ServiceDetailSheet extends StatelessWidget {
  final ServiceModel service;
  final int? contextGroupId;
  final int? ratableGroupId;
  final int? currentUserId;

  const ServiceDetailSheet({
    super.key,
    required this.service,
    required this.contextGroupId,
    required this.ratableGroupId,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (sheetContext, scrollController) {
        return SafeArea(
          child: contextGroupId == null
              ? _buildWithoutRatings(scrollController)
              : BlocProvider(
                  create: (_) => ServiceRatingsCubit(
                    serviceId: service.id,
                    groupId: contextGroupId!,
                  )..load(),
                  child: _buildWithRatings(scrollController),
                ),
        );
      },
    );
  }

  Widget _buildWithoutRatings(ScrollController scrollController) {
    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _Header(service: service),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 12),
        const Text(
          'Join your emergency group to see ratings and reviews.',
          style: TextStyle(color: AppColors.textGrey),
        ),
      ],
    );
  }

  Widget _buildWithRatings(ScrollController scrollController) {
    return Builder(
      builder: (context) => BlocBuilder<ServiceRatingsCubit, ServiceRatingsState>(
        builder: (context, state) {
          ServiceRating? myRating;
          for (final r in state.ratings) {
            if (currentUserId != null && r.userId == currentUserId) {
              myRating = r;
              break;
            }
          }
          final others = state.ratings.where((r) => r.id != myRating?.id).toList();

          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              _Header(service: service),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 12),
              const Text(
                'Ratings & Reviews',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryRed,
                ),
              ),
              const SizedBox(height: 12),
              if (state.isLoadingStats)
                const Center(child: CircularProgressIndicator(color: AppColors.primaryRed))
              else if (state.statsError != null)
                Text(state.statsError!, style: const TextStyle(color: AppColors.textGrey))
              else
                _StatsSummary(stats: state.stats ?? ServiceRatingStats.empty),
              const SizedBox(height: 20),
              // CHANGED — was `RateServiceForm(existing: myRating, ...)`
              // using myRating from state.ratings, which only ever holds
              // the loaded page(s). Now uses findMyRating(), which scans
              // every page, so create-vs-update stays correct once a
              // service has more reviews than fit on one page.
              if (ratableGroupId != null)
                FutureBuilder<ServiceRating?>(
                  future: currentUserId == null
                      ? Future.value(null)
                      : context.read<ServiceRatingsCubit>().findMyRating(currentUserId!),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: CircularProgressIndicator(color: AppColors.primaryRed),
                        ),
                      );
                    }
                    return BlocProvider.value(
                      value: context.read<ServiceRatingsCubit>(),
                      child: RateServiceForm(existing: snapshot.data, popOnSuccess: false),
                    );
                  },
                )
              else
                const Text(
                  'Complete a booking with this provider to leave a rating.',
                  style: TextStyle(color: AppColors.textGrey, fontSize: 12.5),
                ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              if (state.isLoadingList)
                const Center(child: CircularProgressIndicator(color: AppColors.primaryRed))
              else if (state.listError != null)
                Text(state.listError!, style: const TextStyle(color: AppColors.textGrey))
              else if (others.isEmpty && myRating == null)
                const Text('No reviews yet.', style: TextStyle(color: AppColors.textGrey))
              else ...[
                if (myRating != null) _ReviewTile(rating: myRating, isMine: true),
                ...others.map((r) => _ReviewTile(rating: r, isMine: false)),
              ],
              // NEW — the list is confirmed paginated (Laravel-style
              // meta: current_page/last_page/total).
              if (state.hasMorePages) ...[
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: state.isLoadingMore
                        ? null
                        : () => context.read<ServiceRatingsCubit>().loadMore(),
                    child: state.isLoadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Load more reviews'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final ServiceModel service;
  const _Header({required this.service});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          service.name,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primaryRed),
        ),
        if (service.providerName != null && service.providerName!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('by ${service.providerName}',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5)),
          ),
        const SizedBox(height: 8),
        if (service.categoryName != null)
          Text(service.categoryName!, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.location_on_outlined, size: 15, color: AppColors.textGrey),
            const SizedBox(width: 4),
            Text(service.city ?? '—', style: const TextStyle(color: AppColors.textGrey, fontSize: 13.5)),
          ],
        ),
        if (service.contactPhone != null && service.contactPhone!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Icon(Icons.call, size: 15, color: AppColors.textGrey),
                const SizedBox(width: 4),
                Text(service.contactPhone!, style: const TextStyle(color: AppColors.textGrey, fontSize: 13.5)),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatsSummary extends StatelessWidget {
  final ServiceRatingStats stats;
  const _StatsSummary({required this.stats});

  @override
  Widget build(BuildContext context) {
    if (stats.count == 0) {
      return const Text('No ratings yet — be the first to leave one.',
          style: TextStyle(color: AppColors.textGrey));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Text(
              stats.average.toStringAsFixed(1),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
            ),
            RatingStarsDisplay(value: stats.average, size: 16),
            const SizedBox(height: 2),
            Text('${stats.count} rating${stats.count == 1 ? '' : 's'}',
                style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
          ],
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            children: [
              for (var star = 5; star >= 1; star--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Text('$star', style: const TextStyle(fontSize: 12)),
                      const SizedBox(width: 4),
                      const Icon(Icons.star, size: 12, color: Color(0xFFFFC107)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: stats.percentageFor(star) / 100,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFF0F0F0),
                            valueColor: const AlwaysStoppedAnimation(Color(0xFFFFC107)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 32,
                        child: Text('${stats.percentageFor(star).round()}%',
                            style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final ServiceRating rating;
  final bool isMine;
  const _ReviewTile({required this.rating, required this.isMine});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMine ? const Color(0xFFFBEEEC) : const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(12),
        border: isMine ? Border.all(color: AppColors.primaryRed.withOpacity(0.3)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isMine ? 'You' : (rating.userName ?? 'Member'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              RatingStarsDisplay(value: rating.score.toDouble(), size: 14),
            ],
          ),
          if (rating.reviewText != null && rating.reviewText!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(rating.reviewText!, style: const TextStyle(fontSize: 13)),
            ),
        ],
      ),
    );
  }
}