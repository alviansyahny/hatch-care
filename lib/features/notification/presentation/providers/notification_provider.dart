import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/data/notification_api.dart';
import 'package:hatch_care/features/notification/domain/models/notification_item.dart';
import 'package:hatch_care/features/notification/presentation/services/push_notification_service.dart';

const _kLastSeenNotificationIdKey = 'last_seen_notification_id';

class LastSeenNotificationIdNotifier extends Notifier<int> {
  @override
  int build() {
    try {
      return ref.watch(sessionStoreProvider).getInt(_kLastSeenNotificationIdKey) ??
          0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> markSeenUpTo(int id) async {
    if (id <= state) return;
    state = id;
    try {
      await ref
          .read(sessionStoreProvider)
          .setInt(_kLastSeenNotificationIdKey, id);
    } catch (_) {
      // Abaikan bila penyimpanan lokal tidak tersedia pada lingkungan test.
    }
  }
}

final lastSeenNotificationIdProvider =
    NotifierProvider<LastSeenNotificationIdNotifier, int>(
      LastSeenNotificationIdNotifier.new,
    );

class NotificationsNotifier extends AsyncNotifier<List<NotificationItem>> {
  static const _pollInterval = Duration(seconds: 15);

  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _disposed = false;
  bool _foreground = true;
  bool _inFlight = false;
  int? _highestKnownId;

  @override
  FutureOr<List<NotificationItem>> build() async {
    final session = ref.watch(authSessionProvider);
    if (session == null) {
      _highestKnownId = null;
      return const [];
    }

    _disposed = false;
    ref.onDispose(_dispose);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (lifecycle) {
        final fg = lifecycle == AppLifecycleState.resumed;
        if (_foreground == fg) return;
        _foreground = fg;
        if (fg) {
          _startTimer();
          unawaited(refresh(silent: true));
        } else {
          _stopTimer();
        }
      },
    );
    _startTimer();

    final items = await ref.read(notificationApiProvider).fetchNotifications();
    _highestKnownId = _maxId(items);
    return items;
  }

  Future<void> refresh({bool silent = false}) async {
    if (_disposed || _inFlight) return;
    final session = ref.read(authSessionProvider);
    if (session == null) return;
    _inFlight = true;
    try {
      final items = await ref
          .read(notificationApiProvider)
          .fetchNotifications();
      if (_disposed) return;

      final previousMax = _highestKnownId;
      final nextMax = _maxId(items);
      _highestKnownId = nextMax;
      state = AsyncData(items);

      // Saat FCM belum aktif (sebelum google-services.json), tampilkan heads-up
      // lokal untuk notifikasi baru yang masuk saat aplikasi terbuka.
      final push = ref.read(pushNotificationServiceProvider);
      if (!push.fcmReady &&
          previousMax != null &&
          nextMax > previousMax &&
          items.isNotEmpty) {
        final newest = items.first;
        unawaited(
          push.showLocalNotification(
            id: newest.numericId,
            title: newest.title,
            body: newest.message,
            route: newest.route,
          ),
        );
      }
    } catch (e, stack) {
      if (!_disposed && !silent) {
        state = AsyncError(e, stack);
      }
    } finally {
      _inFlight = false;
    }
  }

  int _maxId(List<NotificationItem> items) {
    var maxId = 0;
    for (final item in items) {
      if (item.numericId > maxId) maxId = item.numericId;
    }
    return maxId;
  }

  void _startTimer() {
    if (_disposed || !_foreground) return;
    _timer ??= Timer.periodic(_pollInterval, (_) {
      unawaited(refresh(silent: true));
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _dispose() {
    _disposed = true;
    _stopTimer();
    _lifecycle?.dispose();
    _lifecycle = null;
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<NotificationItem>>(
      NotificationsNotifier.new,
    );

final unreadNotificationCountProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsProvider).value;
  if (items == null || items.isEmpty) return 0;
  final lastSeenId = ref.watch(lastSeenNotificationIdProvider);
  return items.where((item) => item.numericId > lastSeenId).length;
});
