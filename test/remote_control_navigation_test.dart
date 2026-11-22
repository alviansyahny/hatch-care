import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/app/router/app_router.dart';
import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/remote_control/remote_control_api.dart';
import 'package:hatch_care/features/remote_control/remote_control_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/backend_test_fakes.dart';

void main() {
  for (final entry in {
    '/home': 'Dashboard',
    '/home/setting': 'Setting',
  }.entries) {
    testWidgets(
      '${entry.value} membuka Remote Control dan kembali melalui router produksi',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final client = MockClient((request) async {
          final data = request.url.path.endsWith('/candling/settings')
              ? {'exposure': 100, 'gain': 1, 'quality': 10, 'settle_ms': 500}
              : {
                  'control': {
                    'lampMode': 'auto',
                    'tempMin': 36,
                    'tempMax': 38,
                    'motorIntervalHours': 4,
                    'motorDurationSeconds': 10,
                    'captureIntervalSeconds': 60,
                    'motorPaused': false,
                  },
                };
          return http.Response(jsonEncode(data), 200);
        });
        addTearDown(client.close);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        appRouter.go(entry.key);
        await tester.pumpWidget(
          backendOverriddenScope(
            child: ProviderScope(
              overrides: [
                sessionStoreProvider.overrideWithValue(prefs),
                apiClientProvider.overrideWithValue(client),
                remoteControlApiProvider.overrideWithValue(
                  RemoteControlApi(client, null),
                ),
              ],
              child: MaterialApp.router(routerConfig: appRouter),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Remote Control'));
        await tester.tap(find.text('Remote Control'));
        await tester.pumpAndSettle();

        expect(find.byType(RemoteControlPage), findsOneWidget);
        expect(find.text('Kamera & relay candling'), findsOneWidget);
        expect(
          appRouter.routerDelegate.currentConfiguration.last.matchedLocation,
          '/remote-control',
        );

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(appRouter.routeInformationProvider.value.uri.path, entry.key);
      },
    );
  }
}
