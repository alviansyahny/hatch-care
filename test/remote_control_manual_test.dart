import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';
import 'package:hatch_care/features/remote_control/remote_control_api.dart';
import 'package:hatch_care/features/remote_control/remote_control_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/backend_test_fakes.dart';

class _SnapshotNotifier extends IncubatorLatestNotifier {
  _SnapshotNotifier(this._snapshot);
  final IncubatorSnapshot _snapshot;

  @override
  IncubatorSnapshot build() => _snapshot;

  @override
  Future<void> refresh() async {}
}

void main() {
  testWidgets(
    'RemoteControlPage mengirim mode lampu manual dan putar dinamo langsung saat diklik',
    (tester) async {
      final sent = <Map<String, dynamic>>[];
      var currentLampMode = 'auto';
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/candling/settings')) {
          return http.Response(
            jsonEncode({
              'exposure': 500,
              'gain': 0,
              'quality': 4,
              'settle_ms': 350,
            }),
            200,
          );
        }
        if (request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(body);
          if (body['lampMode'] is String) {
            currentLampMode = body['lampMode'] as String;
          }
        }
        return http.Response(
          jsonEncode({
            'control': {
              'lampMode': currentLampMode,
              'tempMin': 37.0,
              'tempMax': 38.0,
              'motorIntervalHours': 4,
              'motorDurationSeconds': 15,
              'captureIntervalSeconds': 120,
              'crackConfidencePercent': 80,
              'motorPaused': false,
            },
          }),
          200,
        );
      });
      addTearDown(client.close);

      await tester.pumpWidget(
        backendOverriddenScope(
          child: ProviderScope(
            overrides: [
              remoteControlApiProvider.overrideWithValue(
                RemoteControlApi(client, 'tok'),
              ),
            ],
            child: const MaterialApp(home: RemoteControlPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ON'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OFF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Putar Dinamo Sekarang'));
      await tester.pumpAndSettle();

      expect(sent, [
        {'lampMode': 'on'},
        {'lampMode': 'off'},
        {'triggerMotor': true},
      ]);
    },
  );

  testWidgets(
    'Tombol Putar Dinamo nonaktif saat motor dijeda dan Dashboard dapat mengirim kontrol manual',
    (tester) async {
      final sent = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sent.add(body);
        return http.Response(
          jsonEncode({
            'control': {
              'lampMode': body['lampMode'] ?? 'on',
              'motorPaused': false,
            },
          }),
          200,
        );
      });
      addTearDown(client.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            remoteControlApiProvider.overrideWithValue(
              RemoteControlApi(client, 'tok'),
            ),
            sensorMqttProvider.overrideWith(
              (ref) => const Stream<SensorReadings>.empty(),
            ),
            incubatorLatestProvider.overrideWith(
              () => _SnapshotNotifier(
                const IncubatorSnapshot(
                  online: true,
                  image: IncubatorImage.empty(),
                  totalEggs: 2,
                  detections: [],
                  lamp: false,
                  motor: false,
                  motorPaused: true,
                  lampMode: 'auto',
                  history: [],
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: DashboardPage()),
        ),
      );
      await tester.pumpAndSettle();

      final motorButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Putar Dinamo Sekarang'),
      );
      expect(motorButton.onPressed, isNull);

      await tester.ensureVisible(find.text('ON'));
      await tester.tap(find.text('ON'));
      await tester.pumpAndSettle();

      expect(sent, [
        {'lampMode': 'on'},
      ]);
    },
  );
}
