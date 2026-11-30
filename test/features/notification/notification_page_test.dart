import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/domain/models/notification_item.dart';
import 'package:hatch_care/features/notification/presentation/pages/notification_page.dart';
import 'package:hatch_care/features/notification/presentation/providers/notification_provider.dart';

void main() {
  test('NotificationItem.fromJson memetakan 3 jenis event utama', () {
    final now = DateTime(2026, 11, 23, 15, 30);
    final crack = NotificationItem.fromJson({
      'id': 12,
      'type': 'crack_detected',
      'title': 'Telur Retak Terdeteksi',
      'message': '1 telur retak',
      'route': '/home/live',
      'created_at': DateTime(2026, 11, 23, 15, 25).toIso8601String(),
    }, now: now);
    expect(crack.numericId, 12);
    expect(crack.category, 'Telur Retak');
    expect(crack.actionLabel, 'Lihat Live');
    expect(crack.route, '/home/live');
    expect(crack.time, '5 menit yang lalu');

    final temp = NotificationItem.fromJson({
      'id': 13,
      'type': 'temp_high',
      'title': 'Suhu Terlalu Tinggi',
      'message': '38.6°C',
      'route': '/home',
      'created_at': now.toIso8601String(),
    }, now: now);
    expect(temp.category, 'Suhu');
    expect(temp.actionLabel, 'Cek Inkubator');
    expect(temp.time, 'Baru saja');

    final offline = NotificationItem.fromJson({
      'id': 14,
      'type': 'device_offline',
      'title': 'Inkubator Offline',
      'message': 'Terputus > 1 menit',
      'created_at': now.toIso8601String(),
    }, now: now);
    expect(offline.category, 'Perangkat');
    expect(offline.actionLabel, 'Cek Status');
    expect(offline.route, '/home');
  });

  testWidgets(
    'NotificationPage menampilkan data nyata dari API dan menandai terbaca',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'auth_token': 'tok-123',
        'auth_user': jsonEncode({
          'id': 1,
          'name': 'User',
          'username': 'user',
          'email': 'u@example.com',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient((request) async {
        expect(request.url.path, '/api/incubator/notifications');
        return http.Response(
          jsonEncode({
            'status': 'success',
            'notifications': [
              {
                'id': 21,
                'type': 'crack_detected',
                'title': 'Telur Retak Terdeteksi',
                'message': '1 telur terdeteksi retak (> 80%).',
                'route': '/home/live',
                'created_at': DateTime.now().toIso8601String(),
              },
              {
                'id': 20,
                'type': 'temp_high',
                'title': 'Suhu Terlalu Tinggi',
                'message': 'Suhu inkubator 38.6°C melebihi batas atas 38.0°C.',
                'route': '/home',
                'created_at': DateTime.now().toIso8601String(),
              },
            ],
          }),
          200,
        );
      });

      final router = GoRouter(
        initialLocation: '/notifications',
        routes: [
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const NotificationPage(),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('HOME_PAGE')),
          ),
          GoRoute(
            path: '/home/live',
            builder: (_, _) => const Scaffold(body: Text('LIVE_PAGE')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(prefs),
            apiClientProvider.overrideWithValue(client),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notifikasi'), findsOneWidget);
      expect(find.text('Telur Retak Terdeteksi'), findsOneWidget);
      expect(find.text('Suhu Terlalu Tinggi'), findsOneWidget);
      expect(find.text('Lihat Live'), findsOneWidget);
      expect(prefs.getInt('last_seen_notification_id'), 21);

      await tester.tap(find.text('Lihat Live'));
      await tester.pumpAndSettle();
      expect(find.text('LIVE_PAGE'), findsOneWidget);
    },
  );

  testWidgets(
    'NotificationPage menampilkan state kosong bila belum ada event',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(prefs),
            notificationsProvider.overrideWith(_EmptyNotificationsNotifier.new),
          ],
          child: const MaterialApp(home: NotificationPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada notifikasi'), findsOneWidget);
    },
  );

  testWidgets(
    'NotificationPage menandai item baru dan bebas overflow di layar sempit',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'last_seen_notification_id': 20,
        'auth_token': 'tok-123',
        'auth_user': jsonEncode({
          'id': 1,
          'name': 'User',
          'username': 'user',
          'email': 'u@example.com',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'status': 'success',
            'notifications': [
              {
                'id': 21,
                'type': 'crack_detected',
                'title': 'Telur Retak Terdeteksi',
                'message': '1 telur terdeteksi retak (> 80%).',
                'route': '/home/live',
                'created_at': DateTime.now().toIso8601String(),
              },
              {
                'id': 20,
                'type': 'device_online',
                'title': 'Inkubator Kembali Online',
                'message': 'Koneksi perangkat inkubator pulih kembali.',
                'route': '/home',
                'created_at': DateTime(2026, 11, 20, 10, 0).toIso8601String(),
              },
            ],
          }),
          200,
        ),
      );
      addTearDown(client.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(prefs),
            apiClientProvider.overrideWithValue(client),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery.withClampedTextScaling(
                minScaleFactor: 1.5,
                maxScaleFactor: 1.5,
                child: const NotificationPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Baru'), findsOneWidget);
      expect(
        find.text('1 notifikasi baru sejak terakhir dibuka'),
        findsOneWidget,
      );
      expect(find.text('Hari ini'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(find.text('Sebelumnya'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Gulir kembali ke atas, filter ke kategori Suhu (kosong) lalu kembalikan ke semua.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Suhu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suhu'));
      await tester.pumpAndSettle();
      expect(
        find.text('Belum ada notifikasi pada kategori ini.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tampilkan semua'));
      await tester.pumpAndSettle();
      expect(find.text('Telur Retak Terdeteksi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _EmptyNotificationsNotifier extends NotificationsNotifier {
  @override
  Future<List<NotificationItem>> build() async => const [];

  @override
  Future<void> refresh({bool silent = false}) async {}
}
