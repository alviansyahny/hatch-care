import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import 'package:hatch_care/app/theme/app_theme.dart';
import 'package:hatch_care/features/setting/presentation/pages/setting_page.dart';
import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';

Widget _buildTestableSettingScreen({
  required Size size,
  double textScale = 1.0,
  required SharedPreferences prefs,
  required http.Client client,
}) {
  final router = GoRouter(
    initialLocation: '/setting',
    routes: [
      GoRoute(
        path: '/setting',
        builder: (context, state) => MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const SettingPage(),
        ),
      ),
      GoRoute(path: '/home', builder: (context, state) => const Scaffold()),
      GoRoute(path: '/login', builder: (context, state) => const Scaffold()),
    ],
  );

  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(client),
    ],
    child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  );
}

void main() {
  testWidgets('SettingPage menampilkan profil dan menu pengaturan akun', (
    WidgetTester tester,
  ) async {
    const size = Size(390, 844);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'auth_token': 'token',
      'auth_user': jsonEncode({
        'id': 1,
        'name': 'Pengguna Nyata',
        'username': 'pengguna',
        'email': 'user@example.com',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((request) async {
      if (request.url.path == '/api/logout') {
        throw http.ClientException('offline');
      }
      return http.Response(
        jsonEncode({
          'user': {
            'id': 1,
            'name': 'Nama Baru',
            'username': 'pengguna',
            'email': 'user@example.com',
          },
        }),
        200,
      );
    });
    await tester.pumpWidget(
      _buildTestableSettingScreen(size: size, prefs: prefs, client: client),
    );
    await tester.pump();

    // Verifikasi profil
    expect(find.text('Pengguna Nyata'), findsOneWidget);
    expect(find.text('@pengguna'), findsOneWidget);
    expect(find.text('user@example.com'), findsOneWidget);

    // Verifikasi menu pengaturan
    expect(find.text('PENGATURAN AKUN'), findsOneWidget);
    expect(find.text('Ubah Password'), findsOneWidget);
    expect(find.text('Notifikasi'), findsOneWidget);
    expect(find.text('Aktif'), findsOneWidget);
    expect(find.text('Tentang HATCH-CARE'), findsOneWidget);

    // Verifikasi tombol keluar
    expect(find.text('Keluar (Logout)'), findsOneWidget);
    await tester.tap(find.text('Edit Profil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Nama Baru');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Nama Baru'), findsOneWidget);
    expect(jsonDecode(prefs.getString('auth_user')!)['name'], 'Nama Baru');
    await tester.ensureVisible(find.text('Keluar (Logout)'));
    await tester.tap(find.text('Keluar (Logout)'));
    await tester.pumpAndSettle();
    expect(prefs.getString('auth_token'), isNull);
    expect(prefs.getString('auth_user'), isNull);
  });
}
