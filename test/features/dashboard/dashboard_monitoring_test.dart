import 'dart:async';
import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:hatch_care/features/live/data/repositories/incubator_repository_impl.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _SnapshotNotifier extends IncubatorLatestNotifier {
  _SnapshotNotifier(this.repository);

  final IncubatorRepositoryImpl repository;

  @override
  Future<IncubatorSnapshot> build() => repository.fetchLatest();
}

Future<void> _showDashboard(
  WidgetTester tester,
  Map<String, Object?> response, {
  double textScale = 1,
}) async {
  final client = MockClient(
    (_) async => http.Response(jsonEncode(response), 200),
  );
  addTearDown(client.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        incubatorLatestProvider.overrideWith(
          () => _SnapshotNotifier(IncubatorRepositoryImpl(client)),
        ),
        sensorMqttProvider.overrideWith(
          (ref) => const Stream<SensorReadings>.empty(),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: const DashboardPage(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'grafik pada layar sempit mengikuti target server dan titik yang disentuh',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final start = DateTime(2026, 11, 25, 10).millisecondsSinceEpoch ~/ 1000;
      await _showDashboard(tester, {
        'online': true,
        'temperature': 38.5,
        'control': {'tempMin': 37.1, 'tempMax': 37.9},
        'sensor_history': [
          {'t': start, 'temp': 37.2, 'hum': 59},
          {'t': start + 60, 'temp': 37.4, 'hum': 60},
          {'t': start + 120, 'temp': 38.5, 'hum': 61},
        ],
      }, textScale: 1.5);

      expect(find.text('Target 37.1–37.9 °C'), findsOneWidget);
      expect(find.text('Di atas target'), findsOneWidget);
      expect(find.text('Sesuai target'), findsNothing);
      final chart = find.byType(LineChart).first;
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      final rect = tester.getRect(chart);
      await tester.tapAt(rect.center + const Offset(20, -15));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dipilih · 10:01'), findsOneWidget);
      expect(find.text('37.4°C'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dashboard displays lamp and motor cards inside monitoring real-time',
    (tester) async {
      await _showDashboard(tester, {
        'online': true,
        'lamp': false,
        'motor': true,
        'motorPaused': false,
        'turnCountdownSec': 8100,
        'control': {
          'lampMode': 'on',
          'motorDurationSeconds': 30,
          'motorIntervalHours': 3,
          'captureIntervalSeconds': 15,
          'crackConfidencePercent': 80,
        },
      });

      final panel = find.byKey(const ValueKey('incubator-device-status'));
      Finder inPanel(String value) =>
          find.descendant(of: panel, matching: find.text(value));
      expect(inPanel('Lampu Pemanas'), findsOneWidget);
      expect(inPanel('Mati'), findsOneWidget);
      expect(inPanel('Mode: Manual nyala'), findsOneWidget);
      expect(inPanel('Motor Pembalik'), findsOneWidget);
      expect(inPanel('Berputar'), findsOneWidget);
      expect(inPanel('Durasi 30 detik'), findsOneWidget);
      expect(inPanel('Putar lagi 2 jam 15 menit'), findsNothing);
    },
  );

  testWidgets(
    'dashboard shows remaining time until next motor turn when idle and online',
    (tester) async {
      await _showDashboard(tester, {
        'online': true,
        'lamp': true,
        'motor': false,
        'motorPaused': false,
        'turnCountdownSec': 8100,
        'control': {'lampMode': 'auto', 'motorIntervalHours': 3},
      });

      final panel = find.byKey(const ValueKey('incubator-device-status'));
      Finder inPanel(String value) =>
          find.descendant(of: panel, matching: find.text(value));
      expect(inPanel('Nyala'), findsOneWidget);
      expect(inPanel('Mode: Otomatis'), findsOneWidget);
      expect(inPanel('Standby'), findsOneWidget);
      expect(inPanel('Putar lagi 2 jam 15 menit'), findsOneWidget);
    },
  );

  testWidgets(
    'dashboard does not report cached actuator states as live when offline',
    (tester) async {
      await _showDashboard(tester, {
        'online': false,
        'lamp': true,
        'motor': true,
        'motorPaused': true,
        'turnCountdownSec': 3600,
        'control': {'motorPaused': true},
      });

      final panel = find.byKey(const ValueKey('incubator-device-status'));
      Finder inPanel(String value) =>
          find.descendant(of: panel, matching: find.text(value));
      expect(inPanel('--'), findsNWidgets(2));
      expect(inPanel('Tidak diketahui'), findsNWidgets(2));
      expect(inPanel('Nyala'), findsNothing);
      expect(inPanel('Berputar'), findsNothing);
      expect(inPanel('Dijeda'), findsNothing);
      expect(inPanel('Putar lagi 1 jam'), findsNothing);
    },
  );
}
