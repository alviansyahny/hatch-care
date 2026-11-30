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

enum _NotificationFilter { all, crack, temperature, device }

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
  late final int _initialLastSeenId;
  _NotificationFilter _filter = _NotificationFilter.all;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _initialLastSeenId = ref.read(lastSeenNotificationIdProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(notificationsProvider.notifier).refresh(silent: true));
    });
  }

  Future<void> _handleRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.read(notificationsProvider.notifier).refresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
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

  static bool _matches(_NotificationFilter filter, NotificationItem item) {
    return switch (filter) {
      _NotificationFilter.all => true,
      _NotificationFilter.crack => item.type == 'crack_detected',
      _NotificationFilter.temperature =>
        item.type == 'temp_high' || item.type == 'temp_low',
      _NotificationFilter.device =>
        item.type == 'device_offline' || item.type == 'device_online',
    };
  }

  static String _groupLabel(DateTime? dt, DateTime now) {
    if (dt == null) return 'Sebelumnya';
    final local = dt.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(local.year, local.month, local.day);
    final diff = today.difference(date).inDays;
    if (diff <= 0) return 'Hari ini';
    if (diff == 1) return 'Kemarin';
    return 'Sebelumnya';
  }

  @override
  Widget build(BuildContext context) {
    final asyncItems = ref.watch(notificationsProvider);

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        ),
        leading: IconButton(
          tooltip: 'Kembali',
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
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            onPressed: _refreshing ? null : _handleRefresh,
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.tertiary,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, color: AppColors.tertiary),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: asyncItems.when(
          loading: () => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: AppSpacing.md),
                Text(
                  'Memuat notifikasi inkubator...',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSlateDark,
                  ),
                ),
              ],
            ),
          ),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Gagal memuat notifikasi dari server.';
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.slateBorder),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: AppColors.badgeMortalitasBg,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.notifications_off_outlined,
                            size: 28,
                            color: AppColors.statusOfflineText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textBody,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton(
                          onPressed: _handleRefresh,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize: const Size(120, 44),
                          ),
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
          data: (items) {
            _markVisibleSeen(items);
            if (items.isEmpty) {
              return RefreshIndicator(
                onRefresh: _handleRefresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: 64,
                  ),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.slateBorder),
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(
                                  color: AppColors.badgeFertileBg,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.notifications_none_rounded,
                                  size: 32,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const Text(
                                'Belum ada notifikasi',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepNavy,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              const Text(
                                'Peringatan telur retak, suhu di luar batas, dan status perangkat inkubator akan muncul otomatis di sini.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSlateDark,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              OutlinedButton.icon(
                                onPressed: _handleRefresh,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  side: const BorderSide(
                                    color: AppColors.secondary,
                                  ),
                                  minimumSize: const Size(120, 44),
                                ),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('Segarkan'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final unreadCount = items
                .where((item) => item.numericId > _initialLastSeenId)
                .length;
            final filtered = items
                .where((item) => _matches(_filter, item))
                .toList(growable: false);

            final now = DateTime.now();
            final grouped = <String, List<NotificationItem>>{};
            for (final item in filtered) {
              final key = _groupLabel(item.createdAt, now);
              grouped.putIfAbsent(key, () => []).add(item);
            }

            return RefreshIndicator(
              onRefresh: _handleRefresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFilterBar(items),
                            if (unreadCount > 0)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  AppSpacing.xs,
                                  AppSpacing.lg,
                                  AppSpacing.xs,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: AppColors.statusOfflineText,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '$unreadCount notifikasi baru sejak terakhir dibuka',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.deepNavy,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.filter_list_off_rounded,
                                  size: 40,
                                  color: AppColors.textSlateDark,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                const Text(
                                  'Belum ada notifikasi pada kategori ini.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.deepNavy,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                OutlinedButton(
                                  onPressed: () => setState(
                                    () => _filter = _NotificationFilter.all,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primary,
                                    minimumSize: const Size(140, 44),
                                  ),
                                  child: const Text('Tampilkan semua'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xl,
                      ),
                      sliver: SliverList.builder(
                        itemCount: grouped.length,
                        itemBuilder: (context, groupIndex) {
                          final entry = grouped.entries.elementAt(groupIndex);
                          return Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: groupIndex == 0 ? 4 : AppSpacing.lg,
                                      bottom: AppSpacing.sm,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          entry.key,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.sectionLabel,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${entry.value.length}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSlateDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  for (
                                    var i = 0;
                                    i < entry.value.length;
                                    i++
                                  ) ...[
                                    NotificationCard(
                                      item: entry.value[i],
                                      isUnread:
                                          entry.value[i].numericId >
                                          _initialLastSeenId,
                                    ),
                                    if (i < entry.value.length - 1)
                                      const SizedBox(height: 10),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFilterBar(List<NotificationItem> items) {
    final options = <(_NotificationFilter, String)>[
      (_NotificationFilter.all, 'Semua'),
      (_NotificationFilter.crack, 'Telur Retak'),
      (_NotificationFilter.temperature, 'Suhu'),
      (_NotificationFilter.device, 'Perangkat'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _FilterPill(
              label: _chipLabel(options[i].$1, options[i].$2, items),
              selected: _filter == options[i].$1,
              onTap: () => setState(() => _filter = options[i].$1),
            ),
          ],
        ],
      ),
    );
  }

  String _chipLabel(
    _NotificationFilter filter,
    String title,
    List<NotificationItem> items,
  ) {
    final count = items.where((item) => _matches(filter, item)).length;
    return count > 0 ? '$title ($count)' : title;
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.tertiary : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.slateBorder,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppColors.primary : AppColors.sectionLabel,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
