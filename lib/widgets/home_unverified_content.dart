import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'unverified_access_notice.dart';
import 'notification_bell_icon.dart';

class HomeUnverifiedContent extends StatelessWidget {
  final String userName;
  final VoidCallback onBellTap;

  const HomeUnverifiedContent({
    super.key,
    required this.userName,
    required this.onBellTap,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        // NEW — guarantees this stays draggable (and therefore
        // pull-to-refreshable, see HomeScreen._wrapScrollableWithRefresh)
        // even on tall screens where this short content doesn't overflow
        // and wouldn't otherwise need to scroll at all.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.borderGrey,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          color: AppColors.textGrey,
                          size: 34,
                        ),
                      ),
                      NotificationBellIcon(onTap: onBellTap),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    userName,
                    style: AppTextStyles.heading.copyWith(
                      fontSize: 26,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const UnverifiedAccessNotice(),
          ],
        ),
      ),
    );
  }
}