import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hatch_care/app/router/app_router.dart';
import 'package:hatch_care/app/theme/app_theme.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/data/notification_api.dart';
import 'package:hatch_care/features/notification/presentation/providers/notification_provider.dart';
import 'package:hatch_care/features/notification/presentation/services/push_notification_service.dart';

/// Widget root aplikasi HATCH-CARE.
class HatchCareApp extends ConsumerStatefulWidget {
  const HatchCareApp({super.key});

  @override
  ConsumerState<HatchCareApp> createState() => _HatchCareAppState();
}

class _HatchCareAppState extends ConsumerState<HatchCareApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final push = ref.read(pushNotificationServiceProvider);
      push.onForegroundNotification = () {
        if (!mounted) return;
        unawaited(
          ref.read(notificationsProvider.notifier).refresh(silent: true),
        );
      };
      push.attachNavigationHandler((route) {
        if (route == '/home' || route.startsWith('/home/')) {
          appRouter.go(route);
        } else {
          appRouter.push(route);
        }
      });
      final session = ref.read(authSessionProvider);
      if (session != null) {
        unawaited(
          push.syncTokenForSession(
            session.token,
            ref.read(notificationApiProvider),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (previous, next) {
      final push = ref.read(pushNotificationServiceProvider);
      final api = ref.read(notificationApiProvider);
      if (next != null && next.token != previous?.token) {
        unawaited(push.syncTokenForSession(next.token, api));
      } else if (next == null && previous != null) {
        unawaited(push.unregisterToken(previous.token, api));
      }
    });

    return MaterialApp.router(
      title: 'HATCH-CARE',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
    );
  }
}
