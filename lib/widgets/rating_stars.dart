import 'package:flutter/material.dart';

const _starColor = Color(0xFFFFC107);

/// Read-only stars for showing an average score (supports half-stars).
class RatingStarsDisplay extends StatelessWidget {
  final double value; // 0..5
  final double size;
  final Color color;

  const RatingStarsDisplay({
    super.key,
    required this.value,
    this.size = 16,
    this.color = _starColor,
  });

  @override
  Widget build(BuildContext context) {
    final rounded = (value.clamp(0, 5) * 2).round() / 2; // nearest half-star
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final starIndex = i + 1;
        IconData icon;
        if (rounded >= starIndex) {
          icon = Icons.star;
        } else if (rounded >= starIndex - 0.5) {
          icon = Icons.star_half;
        } else {
          icon = Icons.star_border;
        }
        return Icon(icon, size: size, color: color);
      }),
    );
  }
}

/// Tappable 1–5 star input, used by RateServiceForm.
class RatingStarsInput extends StatelessWidget {
  final int value; // 0..5
  final ValueChanged<int> onChanged;
  final double size;

  const RatingStarsInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 32,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final starIndex = i + 1;
        return IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => onChanged(starIndex),
          icon: Icon(
            starIndex <= value ? Icons.star : Icons.star_border,
            size: size,
            color: _starColor,
          ),
        );
      }),
    );
  }
}