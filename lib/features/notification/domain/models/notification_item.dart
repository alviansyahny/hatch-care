import 'package:flutter/material.dart';
import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/utils/date_formatter.dart';

/// Gaya tombol / aksi pada kartu notifikasi.
enum NotificationActionStyle {
  /// Tombol terisi (kuning, rounded pill).
  filled,

  /// Tombol outline (border biru/abu-abu).
  outlined,

  /// Hanya label status (misal: "✓ Online").
  statusOnly,
}

/// Model data item notifikasi HATCH-CARE.
class NotificationItem {
  const NotificationItem({
    required this.id,
    this.numericId = 0,
    this.type = 'system',
    this.route,
    this.createdAt,
    required this.title,
    required this.message,
    required this.time,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    this.borderColor,
    this.category,
    this.categorySubtitle,
    this.actionLabel,
    this.actionStyle = NotificationActionStyle.statusOnly,
    this.statusLabel,
  });

  final String id;
  final int numericId;
  final String type;
  final String? route;
  final DateTime? createdAt;
  final String title;
  final String message;
  final String time;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final Color? borderColor;
  final String? category;
  final String? categorySubtitle;
  final String? actionLabel;
  final NotificationActionStyle actionStyle;
  final String? statusLabel;

  factory NotificationItem.fromJson(Map<String, dynamic> json, {DateTime? now}) {
    final rawId = json['id'];
    final numId = rawId is num
        ? rawId.toInt()
        : int.tryParse(rawId?.toString() ?? '') ?? 0;
    final type = (json['type'] as String?)?.trim() ?? 'system';
    final title = (json['title'] as String?)?.trim();
    final message = (json['message'] as String?)?.trim();
    final route = (json['route'] as String?)?.trim();
    final createdAt = json['created_at'] is String
        ? DateTime.tryParse(json['created_at'] as String)?.toLocal()
        : null;
    final timeText = createdAt != null
        ? formatRelativeNotificationTime(createdAt, now: now)
        : 'Baru saja';

    switch (type) {
      case 'crack_detected':
        return NotificationItem(
          id: 'notif_$numId',
          numericId: numId,
          type: type,
          route: (route != null && route.isNotEmpty) ? route : '/home/live',
          createdAt: createdAt,
          title: (title != null && title.isNotEmpty)
              ? title
              : 'Telur Retak Terdeteksi',
          message: message ?? '',
          time: timeText,
          icon: Icons.warning_amber_rounded,
          iconColor: const Color(0xFFB91C1C),
          iconBgColor: const Color(0xFFFEE2E2),
          borderColor: const Color(0xFFFCA5A5),
          category: 'Telur Retak',
          actionLabel: 'Lihat Live',
          actionStyle: NotificationActionStyle.filled,
        );
      case 'temp_high':
      case 'temp_low':
        return NotificationItem(
          id: 'notif_$numId',
          numericId: numId,
          type: type,
          route: (route != null && route.isNotEmpty) ? route : '/home',
          createdAt: createdAt,
          title: (title != null && title.isNotEmpty)
              ? title
              : (type == 'temp_high'
                    ? 'Suhu Terlalu Tinggi'
                    : 'Suhu Terlalu Rendah'),
          message: message ?? '',
          time: timeText,
          icon: Icons.device_thermostat,
          iconColor: const Color(0xFFB45309),
          iconBgColor: const Color(0xFFFEF3C7),
          borderColor: const Color(0xFFFDE68A),
          category: 'Suhu',
          actionLabel: 'Cek Inkubator',
          actionStyle: NotificationActionStyle.filled,
        );
      case 'device_offline':
        return NotificationItem(
          id: 'notif_$numId',
          numericId: numId,
          type: type,
          route: (route != null && route.isNotEmpty) ? route : '/home',
          createdAt: createdAt,
          title: (title != null && title.isNotEmpty)
              ? title
              : 'Inkubator Offline',
          message: message ?? '',
          time: timeText,
          icon: Icons.wifi_off_rounded,
          iconColor: const Color(0xFFB91C1C),
          iconBgColor: const Color(0xFFFEE2E2),
          borderColor: const Color(0xFFFCA5A5),
          category: 'Perangkat',
          actionLabel: 'Cek Status',
          actionStyle: NotificationActionStyle.outlined,
        );
      case 'device_online':
        return NotificationItem(
          id: 'notif_$numId',
          numericId: numId,
          type: type,
          route: (route != null && route.isNotEmpty) ? route : '/home',
          createdAt: createdAt,
          title: (title != null && title.isNotEmpty)
              ? title
              : 'Inkubator Kembali Online',
          message: message ?? '',
          time: timeText,
          icon: Icons.sensors,
          iconColor: const Color(0xFF15803D),
          iconBgColor: const Color(0xFFDCFCE7),
          borderColor: const Color(0xFFBBF7D0),
          category: 'Perangkat',
          statusLabel: 'Online',
          actionStyle: NotificationActionStyle.statusOnly,
        );
      default:
        return NotificationItem(
          id: 'notif_$numId',
          numericId: numId,
          type: type,
          route: (route != null && route.isNotEmpty) ? route : '/notifications',
          createdAt: createdAt,
          title: (title != null && title.isNotEmpty) ? title : 'Sistem',
          message: message ?? '',
          time: timeText,
          icon: Icons.notifications_active_outlined,
          iconColor: AppColors.primary,
          iconBgColor: const Color(0xFFE8EEF7),
          borderColor: const Color(0xFFE2E8F0),
          category: 'Sistem',
          statusLabel: 'Info',
          actionStyle: NotificationActionStyle.statusOnly,
        );
    }
  }
}

/// Memformat waktu notifikasi menjadi teks relatif ringkas dalam bahasa Indonesia.
String formatRelativeNotificationTime(DateTime dt, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final diff = ref.difference(dt);
  if (diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit yang lalu';
  if (diff.inHours < 24 && dt.day == ref.day) {
    return '${diff.inHours} jam yang lalu';
  }
  return formatTanggalSingkat(dt);
}
