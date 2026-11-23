import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/constants/app_spacing.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/notification/domain/models/notification_item.dart';
import 'package:hatch_care/features/notification/presentation/providers/notification_provider.dart';
import 'package:hatch_care/features/notification/presentation/widgets/notification_card.dart';

/// Halaman Notifikasi HATCH-CARE.
///
/// Menampilkan daftar peringatan dan informasi operasional inkubator secara
/// realtime dari server (telur retak, suhu keluar batas, status perangkat).
class NotificationPage extends ConsumerStatefulWidget {
  const NotificationPage({super.key});

  @override
  ConsumerState<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends ConsumerState<NotificationPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(notificationsProvider.notifier).refresh(silent: true));
    });
  }

  void _markVisibleSeen(List<NotificationItem> items) {
    if (items.isEmpty) return;
    var maxId = 0;
    for (final item in items) {
      if (item.numericId > maxId) maxId = item.numericId;
    }
    if (maxId <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(lastSeenNotificationIdProvider.notifier).markSeenUpTo(maxId),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncItems = ref.watch(notificationsProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.tertiary),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text(
          'Notifikasi',
          style: TextStyle(
            color: AppColors.tertiary,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: asyncItems.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          final message = error is ApiException
              ? error.message
              : 'Gagal memuat notifikasi.';
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.notifications_off_outlined,
                    size: 48,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSubtle),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: () =>
                        ref.read(notificationsProvider.notifier).refresh(),
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          );
        },
        data: (items) {
          _markVisibleSeen(items);
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(notificationsProvider.notifier).refresh(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 96,
                ),
                children: const [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 56,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(height: AppSpacing.md),
                  Text(
                    'Belum ada notifikasi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    'Peringatan telur retak, suhu di luar batas, dan status perangkat inkubator akan muncul otomatis di sini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSubtle,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(notificationsProvider.notifier).refresh(),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.lg,
              ),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (context, index) {
                return NotificationCard(item: items[index]);
              },
            ),
          );
        },
      ),
    );
  }
}
