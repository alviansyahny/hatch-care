import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:hatch_care/features/live/data/dto/incubator_dto.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/domain/repositories/incubator_repository.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';

class _ControlledSnapshotNotifier extends IncubatorLatestNotifier {
  _ControlledSnapshotNotifier(this._initial);

  final IncubatorSnapshot _initial;

  @override
  FutureOr<IncubatorSnapshot> build() => _initial;

  void emit(IncubatorSnapshot next) => state = AsyncData(next);

  @override
  Future<void> refresh() async {}
}

class _StubRepo implements IncubatorRepository {
  int resumed = 0;

  @override
  Future<IncubatorSnapshot> fetchLatest({
    String? captureCommandId,
    bool includeHistory = false,
  }) async => const IncubatorSnapshot.empty();

  @override
  Future<List<IncubatorHistoryEntry>> fetchHistory() async => const [];

  @override
  Future<String> triggerCapture() async => 'cmd';

  @override
  Future<void> resumeMotor() async {
    resumed++;
  }
}

void main() {
  test('peringatan hanya untuk retak dengan confidence di atas 80%', () {
    final snapshot = IncubatorSnapshot(
      online: true,
      image: const IncubatorImage.empty(),
      totalEggs: 5,
      detectionStatus: 'success',
      detections: const [
        EggDetection(label: 'retak', confidence: .8),
        EggDetection(label: ' retak ', confidence: .801),
        EggDetection(label: 'retak'),
        EggDetection(label: 'utuh', confidence: .99),
        EggDetection(label: 'retak', confidence: 1.1),
      ],
      history: const [],
    );
    expect(snapshot.crackAlerts.length, 1);
    expect(snapshot.crackAlerts.single.confidence, .801);
  });

  test('skor pada kotak YOLO tidak membulatkan 80.01% menjadi 80%', () {
    expect(
      const EggDetection(label: 'retak', confidence: 0.8).displayLabel,
      'retak 80%',
    );
    expect(
      const EggDetection(label: 'retak', confidence: 0.8001).displayLabel,
      'retak 80.01%',
    );
  });

  test('status jeda dan ambang confidence dibaca dari response', () {
    expect(
      IncubatorLatestDto.fromJson({'motorPaused': true}).motorPaused,
      true,
    );
    expect(IncubatorLatestDto.fromJson({}).motorPaused, isNull);
    expect(
      IncubatorLatestDto.fromJson({
        'control': {'crackConfidencePercent': 65},
      }).crackConfidencePercent,
      65,
    );
    final custom = IncubatorSnapshot(
      online: true,
      image: const IncubatorImage.empty(),
      totalEggs: 2,
      detectionStatus: 'success',
      crackConfidencePercent: 50,
      detections: const [
        EggDetection(label: 'retak', confidence: 0.5),
        EggDetection(label: 'retak', confidence: 0.6),
      ],
      history: const [],
    );
    expect(custom.crackAlerts.length, 1);
    expect(custom.crackAlerts.single.confidence, 0.6);
  });

  testWidgets(
    'banner jeda tanpa retak pakai judul tepat dan hilang setelah dilanjutkan',
    (tester) async {
      final repo = _StubRepo();
      late _ControlledSnapshotNotifier notifier;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            incubatorRepositoryProvider.overrideWithValue(repo),
            sensorMqttProvider.overrideWith(
              (ref) => const Stream<SensorReadings>.empty(),
            ),
            incubatorLatestProvider.overrideWith(() {
              notifier = _ControlledSnapshotNotifier(
                const IncubatorSnapshot(
                  online: true,
                  image: IncubatorImage.empty(),
                  totalEggs: 2,
                  detectionStatus: 'success',
                  detections: [EggDetection(label: 'utuh', confidence: 0.9)],
                  motorPaused: true,
                  history: [],
                ),
              );
              return notifier;
            }),
          ],
          child: const MaterialApp(home: DashboardPage()),
        ),
      );
      await tester.pump();

      expect(find.text('Rotasi motor dijeda'), findsOneWidget);
      expect(find.text('Peringatan telur retak'), findsNothing);
      expect(find.text('Lanjutkan motor'), findsOneWidget);

      await tester.tap(find.text('Lanjutkan motor'));
      await tester.pump();
      expect(repo.resumed, 1);

      notifier.emit(
        const IncubatorSnapshot(
          online: true,
          image: IncubatorImage.empty(),
          totalEggs: 2,
          detectionStatus: 'success',
          detections: [EggDetection(label: 'utuh', confidence: 0.9)],
          motorPaused: false,
          history: [],
        ),
      );
      await tester.pump();

      expect(find.text('Rotasi motor dijeda'), findsNothing);
      expect(find.text('Peringatan telur retak'), findsNothing);
    },
  );

  testWidgets(
    'tombol Lanjutkan motor disembunyikan jika motor tidak sedang dijeda',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sensorMqttProvider.overrideWith(
              (ref) => const Stream<SensorReadings>.empty(),
            ),
            incubatorLatestProvider.overrideWith(
              () => _ControlledSnapshotNotifier(
                const IncubatorSnapshot(
                  online: true,
                  image: IncubatorImage.empty(),
                  totalEggs: 1,
                  detectionStatus: 'success',
                  detections: [EggDetection(label: 'retak', confidence: 0.92)],
                  motorPaused: false,
                  history: [],
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: DashboardPage()),
        ),
      );
      await tester.pump();

      expect(find.text('Peringatan telur retak'), findsOneWidget);
      expect(find.text('Lanjutkan motor'), findsNothing);
    },
  );
}
