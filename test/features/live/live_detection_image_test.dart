import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/widgets/live_candling_display.dart';
import 'package:hatch_care/features/live/presentation/widgets/live_detection_image.dart';

import '../../helpers/backend_test_fakes.dart';

Widget _feed(IncubatorImage image, List<EggDetection> detections) =>
    MaterialApp(
      home: Scaffold(
        body: LiveCandlingDisplay(
          image: image,
          detections: detections,
          onZoomIn: (_, _) {},
        ),
      ),
    );

void main() {
  testWidgets(
    'feed distinguishes downloading the JPEG from fetching metadata',
    (tester) async {
      await tester.pumpWidget(_feed(kFakeIncubatorSnapshot.image, const []));
      expect(find.text('Memuat foto inkubator…'), findsOneWidget);
    },
  );

  testWidgets(
    'failed replacement keeps the prior photo and its own detections',
    (tester) async {
      final first = kFakeIncubatorSnapshot;
      await tester.pumpWidget(_feed(first.image, first.detections));
      final overlay = find.byKey(const ValueKey('egg-detection-overlay'));
      await pumpUntilVisible(tester, overlay);

      await tester.pumpWidget(
        _feed(const IncubatorImage.base64('not a valid image'), const [
          EggDetection(id: 7, label: 'retak', width: 1, height: 1),
        ]),
      );
      expect(find.text('Foto baru gagal dimuat'), findsOneWidget);
      expect(find.text('YOLO • 2 telur • 1 retak'), findsOneWidget);
      final painter =
          tester.widget<CustomPaint>(overlay).painter! as EggDetectionPainter;
      expect(painter.detections.map((d) => d.id), [1, 2]);
    },
  );
}
