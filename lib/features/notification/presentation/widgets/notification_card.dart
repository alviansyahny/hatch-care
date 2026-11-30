import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/constants/app_spacing.dart';
import 'package:hatch_care/features/notification/domain/models/notification_item.dart';

/// Kartu item notifikasi sesuai desain HATCH-CARE.
class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.item,
    this.isUnread = false,
  });

  final NotificationItem item;
  final bool isUnread;

  bool get _isCritical =>
      item.type == 'crack_detected' || item.type == 'device_offline';

  Color? get _stateAccentColor {
    if (_isCritical) return AppColors.statusOfflineText;
    if (isUnread) {
      return (item.type == 'temp_high' || item.type == 'temp_low')
          ? const Color(0xFFB45309)
          : AppColors.primary;
    }
    return null;
  }

  (Color, Color) get _categoryColors {
    return switch (item.type) {
      'crack_detected' ||
      'device_offline' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
      'temp_high' ||
      'temp_low' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      'device_online' => (const Color(0xFFDCFCE7), const Color(0xFF166534)),
      _ => (const Color(0xFFE2EAF8), AppColors.primary),
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = _stateAccentColor;
    final (catBg, catFg) = _categoryColors;
    final borderColor = (isUnread || _isCritical)
        ? (item.borderColor ?? AppColors.slateBorder)
        : AppColors.slateBorder;

    return Container(
      decoration: BoxDecoration(
        color: isUnread ? const Color(0xFFFFFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: (isUnread || _isCritical) ? 1.3 : 1,
        ),
        boxShadow: (isUnread || _isCritical)
            ? const [
                BoxShadow(
                  color: Color(0x0F0D3158),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (accent != null) Container(width: 4, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: item.iconBgColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              item.icon,
                              color: item.iconColor,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (item.category != null || isUnread) ...[
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (item.category != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: catBg,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            item.category!,
                                            style: TextStyle(
                                              color: catFg,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      if (isUnread)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.statusOfflineText,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Text(
                                            'Baru',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      if (item.categorySubtitle != null)
                                        Text(
                                          item.categorySubtitle!,
                                          style: const TextStyle(
                                            color: AppColors.textSlateDark,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.deepNavy,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        item.message,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.expertText,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const Divider(
                        height: 1,
                        thickness: 0.8,
                        color: AppColors.slateBorder,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.access_time,
                                  size: 14,
                                  color: AppColors.textSlateDark,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  item.time,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSlateDark,
                                  ),
                                ),
                              ],
                            ),
                            _buildAction(context),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigate(BuildContext context, String fallback) {
    final target = item.route ?? fallback;
    if (target == '/home' || target.startsWith('/home/')) {
      context.go(target);
    } else {
      context.push(target);
    }
  }

  Widget _buildAction(BuildContext context) {
    switch (item.actionStyle) {
      case NotificationActionStyle.filled:
        return ElevatedButton(
          onPressed: () => _navigate(context, '/home/live'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.tertiary,
            foregroundColor: AppColors.primary,
            elevation: 0,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Text(
            item.actionLabel ?? 'Lihat',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        );

      case NotificationActionStyle.outlined:
        return OutlinedButton(
          onPressed: () => _navigate(context, '/home'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.secondary, width: 1.2),
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Text(
            item.actionLabel ?? 'Periksa',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        );

      case NotificationActionStyle.statusOnly:
        final isOnline = item.type == 'device_online';
        final bg = isOnline
            ? const Color(0xFFDCFCE7)
            : AppColors.infoCardBackground;
        final fg = isOnline ? const Color(0xFF166534) : AppColors.blueAccent;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_outline, size: 14, color: fg),
              const SizedBox(width: 4),
              Text(
                item.statusLabel ?? 'Selesai',
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
    }
  }
}
