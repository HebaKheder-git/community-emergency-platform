import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../models/service_rating.dart';
import '../cubits/service_ratings/service_ratings_cubit.dart';
import '../cubits/service_ratings/service_ratings_state.dart';
import 'rating_stars.dart';

/// Create-or-update-or-delete rating form. Must be built under a
/// BlocProvider<ServiceRatingsCubit> for the right (serviceId, groupId).
///
/// - [existing] null  -> "Rate this service" (POST).
/// - [existing] set   -> "Update your rating" (PATCH) + a Delete action.
/// - [popOnSuccess] pops the nearest route after a successful submit —
///   set true when this form is shown in a Dialog (e.g. from My
///   Bookings' "Rate" button), false when it's embedded inline in a
///   bigger screen (e.g. ServiceDetailSheet), where popping would close
///   more than just the form.
class RateServiceForm extends StatefulWidget {
  final ServiceRating? existing;
  final bool popOnSuccess;

  const RateServiceForm({
    super.key,
    this.existing,
    this.popOnSuccess = true,
  });

  @override
  State<RateServiceForm> createState() => _RateServiceFormState();
}

class _RateServiceFormState extends State<RateServiceForm> {
  late int _score = widget.existing?.score ?? 5;
  late final TextEditingController _textController =
      TextEditingController(text: widget.existing?.reviewText ?? '');

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit(ServiceRatingsCubit cubit) async {
    final isEditing = widget.existing != null;
    final ok = isEditing
        ? await cubit.update(
            ratingId: widget.existing!.id,
            score: _score,
            reviewText: _textController.text.trim(),
          )
        : await cubit.submit(
            score: _score,
            reviewText: _textController.text.trim(),
          );
    if (ok && widget.popOnSuccess && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _handleDelete(ServiceRatingsCubit cubit) async {
    final ok = await cubit.delete(widget.existing!.id);
    if (ok && widget.popOnSuccess && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<ServiceRatingsCubit>();
    final state = cubit.state;
    final isEditing = widget.existing != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isEditing ? 'Update your rating' : 'Rate this service',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: AppColors.primaryRed,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: RatingStarsInput(value: _score, onChanged: (v) => setState(() => _score = v)),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _textController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Review (optional)'),
        ),
        if (state.submitError != null) ...[
          const SizedBox(height: 6),
          Text(state.submitError!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            if (isEditing)
              TextButton(
                onPressed: state.isSubmitting ? null : () => _handleDelete(cubit),
                child: const Text('Delete', style: TextStyle(color: Colors.red)),
              ),
            const Spacer(),
            ElevatedButton(
              onPressed: state.isSubmitting ? null : () => _handleSubmit(cubit),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                foregroundColor: Colors.white,
              ),
              child: state.isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(isEditing ? 'Save' : 'Submit'),
            ),
          ],
        ),
      ],
    );
  }
}