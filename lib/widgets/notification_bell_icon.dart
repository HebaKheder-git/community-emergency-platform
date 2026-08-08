import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../cubits/notification/notification_cubit.dart';
import '../cubits/notification/notification_state.dart';

/// Self-contained bell + live unread badge. Reads from the ancestor
/// NotificationCubit — works anywhere inside HomeScreen's IndexedStack
/// without extra wiring, since HomeScreen's MultiBlocProvider already
/// covers the whole tab body.
class NotificationBellIcon extends StatelessWidget {
  final VoidCallback onTap;
  final double size;
  final Color color;

  const NotificationBellIcon({
    super.key,
    required this.onTap,
    this.size = 30,
    this.color = AppColors.textDark,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: BlocBuilder<NotificationCubit, NotificationState>(
        builder: (context, state) {
          final label = state.badgeLabel;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.notifications_none_rounded, size: size, color: color),
              if (label.isNotEmpty)
                Positioned(
                  top: -4,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    decoration: BoxDecoration(
                      color: AppColors.primaryRed,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}