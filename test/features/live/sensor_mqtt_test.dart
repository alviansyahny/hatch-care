import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:hatch_care/features/live/data/dto/incubator_dto.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';

import '../../helpers/backend_test_fakes.dart';

class _ServerHistoryNotifier extends IncubatorLatestNotifier {
  _ServerHistoryNotifier(this._snapshot);

  final IncubatorSnapshot _snapshot;

  @override
  FutureOr<IncubatorSnapshot> build() => _snapshot;
}

void main() {
  test('sensor MQTT hanya menerima nilai dan topik yang valid', () {
    final t0 = DateTime(2026, 11, 26, 7, 20);
    const empty = SensorReadings();
    final temperature = empty.update('incubator/temperature', '37.5', now: t0);
    final both = temperature.update('incubator/humidity', ' 60 ', now: t0);
    expect(both.temperature, 37.5);
    expect(both.humidity, 60);
    expect(both.history, hasLength(1));
    expect(both.update('incubator/humidity', '101', now: t0), same(both));
    expect(both.update('incubator/temperature', 'NaN', now: t0), same(both));
    expect(both.update('incubator/other', '10', now: t0), same(both));

    // Pembaruan < 10 detik memperbarui titik terakhir agar kartu dan grafik sinkron.
    final telemetry = both.update(
      'incubator/telemetry',
      '{"temperature":37.8,"humidity":62,"heater":true,"motor":false,"motorPaused":false,"lampMode":"auto","turnCountdownSec":7200}',
      now: t0.add(const Duration(seconds: 4)),
    );
    expect(telemetry.temperature, 37.8);
    expect(telemetry.humidity, 62);
    expect(telemetry.lamp, isTrue);
    expect(telemetry.motor, isFalse);
    expect(telemetry.lampMode, 'auto');
    expect(telemetry.turnCountdownSec, 7200);
    expect(telemetry.history, hasLength(1));
    expect(telemetry.history.last.temperature, 37.8);
    expect(telemetry.history.last.humidity, 62);
  });

  testWidgets(
    'grafik riwayat sensor merender data multi-titik tanpa overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final t0 = DateTime(2026, 11, 22, 10, 0);
      final readings = SensorReadings(
        temperature: 37.6,
        humidity: 58,
        history: [
          IncubatorHistoryEntry(
            capturedAt: t0,
            temperature: 37.2,
            humidity: 56,
          ),
          IncubatorHistoryEntry(
            capturedAt: t0.add(const Duration(minutes: 5)),
            temperature: 37.5,
            humidity: 58,
          ),
          IncubatorHistoryEntry(
            capturedAt: t0.add(const Duration(minutes: 10)),
            temperature: 37.6,
            humidity: 60,
          ),
        ],
      );

      await tester.pumpWidget(
        backendOverriddenScope(
          child: ProviderScope(
            overrides: [
              sensorMqttProvider.overrideWith((ref) => Stream.value(readings)),
            ],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.5),
              ),
              child: const MaterialApp(home: DashboardPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(LineChart), findsNWidgets(2));
      expect(find.text('3 titik'), findsOneWidget);
      expect(find.text('37.6°C'), findsWidgets);
    },
  );

  testWidgets(
    'grafik langsung tampil dari sensor_history 2 jam server dan gabung titik MQTT baru',
    (tester) async {
      final dto = IncubatorLatestDto.fromJson({
        'online': true,
        'sensor_history': [
          {'t': 1762900000, 'temp': 37.1, 'hum': 57},
          {'t': 1762903600, 'temp': 37.4, 'hum': 59},
        ],
      });
      expect(dto.sensorHistory, hasLength(2));
      expect(dto.sensorHistory.first.timestamp, 1762900000);
      expect(dto.sensorHistory.first.temperature, 37.1);
      expect(dto.sensorHistory.first.humidity, 57);

      final t0 = DateTime(2026, 11, 23, 4, 0);
      final serverSnapshot = IncubatorSnapshot(
        online: true,
        image: const IncubatorImage.empty(),
        totalEggs: 0,
        detections: const [],
        temperature: 37.5,
        humidity: 60,
        history: const [],
        sensorHistory: [
          IncubatorHistoryEntry(
            capturedAt: t0,
            temperature: 37.1,
            humidity: 57,
          ),
          IncubatorHistoryEntry(
            capturedAt: t0.add(const Duration(hours: 1)),
            temperature: 37.4,
            humidity: 59,
          ),
        ],
      );
      final mqttLive = SensorReadings(
        temperature: 37.6,
        humidity: 61,
        history: [
          // Titik lama (sebelum titik server terakhir) harus diabaikan agar tidak dobel.
          IncubatorHistoryEntry(
            capturedAt: t0.add(const Duration(minutes: 30)),
            temperature: 36.9,
          ),
          // Titik lebih baru dari server -> ditambahkan realtime.
          IncubatorHistoryEntry(
            capturedAt: t0.add(const Duration(hours: 1, minutes: 5)),
            temperature: 37.6,
            humidity: 61,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            incubatorLatestProvider.overrideWith(
              () => _ServerHistoryNotifier(serverSnapshot),
            ),
            sensorMqttProvider.overrideWith((ref) => Stream.value(mqttLive)),
          ],
          child: const MaterialApp(home: DashboardPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LineChart), findsNWidgets(2));
      expect(find.text('3 titik'), findsOneWidget);
      // 37.6°C dan 61% tampil sinkron di card Monitoring Real-Time dan di grafik tanpa label teknis MQTT.
      expect(find.text('37.6°C'), findsNWidgets(2));
      expect(find.text('61%'), findsNWidgets(2));
      expect(find.text('Live MQTT'), findsNothing);
    },
  );
}
