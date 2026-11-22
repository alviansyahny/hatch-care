import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';

import '../../helpers/backend_test_fakes.dart';

void main() {
  test('sensor MQTT hanya menerima nilai dan topik yang valid', () {
    const empty = SensorReadings();
    final temperature = empty.update('incubator/temperature', '37.5');
    final both = temperature.update('incubator/humidity', ' 60 ');
    expect(both.temperature, 37.5);
    expect(both.humidity, 60);
    expect(both.update('incubator/humidity', '101'), same(both));
    expect(both.update('incubator/temperature', 'NaN'), same(both));
    expect(both.update('incubator/other', '10'), same(both));
  });

  testWidgets('grafik riwayat sensor merender data multi-titik tanpa overflow', (
    tester,
  ) async {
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
        IncubatorHistoryEntry(capturedAt: t0, temperature: 37.2, humidity: 56),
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
  });
}
