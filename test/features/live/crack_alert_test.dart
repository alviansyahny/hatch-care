import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/live/data/dto/incubator_dto.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';

void main() {
  test('peringatan hanya untuk retak dengan confidence di atas 80%', () {
    final snapshot = IncubatorSnapshot(
      online: true,
      image: const IncubatorImage.empty(),
      totalEggs: 5,
      detectionStatus: 'success',
      detections: const [
        EggDetection(label: 'retak', confidence: .8),
        EggDetection(label: 'retak', confidence: .801),
        EggDetection(label: 'retak'),
        EggDetection(label: 'utuh', confidence: .99),
        EggDetection(label: 'retak', confidence: 1.1),
      ],
      history: const [],
    );
    expect(snapshot.crackAlerts.length, 1);
    expect(snapshot.crackAlerts.single.confidence, .801);
  });

  test('status jeda dan ambang confidence dibaca dari response', () {
    expect(IncubatorLatestDto.fromJson({'motorPaused': true}).motorPaused, true);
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
}
