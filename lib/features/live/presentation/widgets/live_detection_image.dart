import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';

/// Foto tray beserta overlay YOLO dalam koordinat piksel citra asli.
class LiveDetectionImage extends StatefulWidget {
  const LiveDetectionImage({
    super.key,
    required this.image,
    this.detections = const [],
    this.fit = BoxFit.contain,
    this.semanticLabel = 'Foto tray inkubator',
    this.keepPreviousPhoto = false,
    this.overlayBuilder,
  });

  final IncubatorImage image;
  final List<EggDetection> detections;
  final BoxFit fit;
  final String semanticLabel;
  final bool keepPreviousPhoto;
  final Widget Function(IncubatorImage, List<EggDetection>)? overlayBuilder;

  @override
  State<LiveDetectionImage> createState() => _LiveDetectionImageState();
}

typedef _PhotoFrame = ({
  IncubatorImage photo,
  ImageInfo info,
  List<EggDetection> detections,
});

class _LiveDetectionImageState extends State<LiveDetectionImage> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  _PhotoFrame? _frame;
  bool _initialized = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _load();
  }

  @override
  void didUpdateWidget(covariant LiveDetectionImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameSource(oldWidget.image, widget.image)) {
      _load();
    } else if (_frame case final frame?
        when _sameSource(frame.photo, widget.image)) {
      _frame = (
        photo: frame.photo,
        info: frame.info,
        detections: widget.detections,
      );
    }
  }

  @override
  void dispose() {
    _detachStream();
    _replaceFrame(null);
    super.dispose();
  }

  static bool _sameSource(IncubatorImage a, IncubatorImage b) =>
      a.networkUrl == b.networkUrl && a.base64Data == b.base64Data;

  void _replaceFrame(_PhotoFrame? next) {
    _frame?.info.dispose();
    _frame = next;
  }

  void _load() {
    _detachStream();
    _failed = false;
    final photo = widget.image;
    if (!widget.keepPreviousPhoto || photo.isEmpty) _replaceFrame(null);
    if (photo.isEmpty) return;

    final ImageProvider provider;
    try {
      provider = photo.isNetwork
          ? NetworkImage(photo.networkUrl!)
          : MemoryImage(base64Decode(photo.base64Data!));
    } on FormatException {
      _failed = true;
      return;
    }

    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, synchronous) {
        if (!mounted || !identical(stream, _stream)) {
          info.dispose();
          return;
        }
        void showFrame() {
          // New boxes must only replace the overlay when the matching photo arrives.
          _replaceFrame((
            photo: photo,
            info: info,
            detections: widget.detections,
          ));
          _failed = false;
        }

        if (synchronous) {
          showFrame();
        } else {
          setState(showFrame);
        }
      },
      onError: (_, _) {
        if (mounted && identical(stream, _stream))
          setState(() => _failed = true);
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _detachStream() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.image.isEmpty) return const SizedBox.shrink();
    final frame = _frame;
    if (frame == null) {
      if (widget.keepPreviousPhoto)
        return Center(child: _loadStatus(hasPhoto: false));
      return _failed ? const _ImagePlaceholder() : const SizedBox.shrink();
    }
    final pending = !_sameSource(frame.photo, widget.image);
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = Size(
          frame.info.image.width.toDouble(),
          frame.info.image.height.toDouble(),
        );
        Widget photoStack(Rect? rect) => Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              image: true,
              label: widget.semanticLabel,
              child: RawImage(
                image: frame.info.image,
                scale: frame.info.scale,
                fit: widget.fit,
              ),
            ),
            if (frame.detections.any((d) => d.hasBox))
              CustomPaint(
                key: const ValueKey('egg-detection-overlay'),
                painter: EggDetectionPainter(
                  imageSize: imageSize,
                  detections: frame.detections
                      .where((d) => d.hasBox)
                      .toList(growable: false),
                  imageRect: rect,
                ),
              ),
            if (widget.overlayBuilder case final builder?)
              builder(frame.photo, frame.detections),
            if (widget.keepPreviousPhoto && pending)
              Positioned(
                left: 12,
                right: 12,
                bottom: 52,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: _loadStatus(hasPhoto: true),
                ),
              ),
          ],
        );
        if (!constraints.hasBoundedWidth ||
            !constraints.hasBoundedHeight ||
            constraints.biggest.isEmpty) {
          return Center(
            child: AspectRatio(
              aspectRatio: imageSize.aspectRatio,
              child: photoStack(null),
            ),
          );
        }
        final fit = applyBoxFit(widget.fit, imageSize, constraints.biggest);
        final dest = Alignment.center.inscribe(
          fit.destination,
          Offset.zero & constraints.biggest,
        );
        return photoStack(dest);
      },
    );
  }

  Widget _loadStatus({required bool hasPhoto}) {
    final label = _failed
        ? (hasPhoto ? 'Foto baru gagal dimuat' : 'Foto inkubator gagal dimuat')
        : (hasPhoto ? 'Memuat foto baru…' : 'Memuat foto inkubator…');
    return Material(
      color: AppColors.feedDark.withValues(alpha: 0.86),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
            if (_failed)
              TextButton(
                onPressed: () => setState(_load),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.tertiary,
                ),
                child: const Text('Coba lagi'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pelukis bounding box telur di atas citra tray.
class EggDetectionPainter extends CustomPainter {
  EggDetectionPainter({
    required this.imageSize,
    required this.detections,
    this.imageRect,
  });

  /// Ukuran asli citra dalam piksel.
  final Size imageSize;

  /// Deteksi dengan koordinat box valid.
  final List<EggDetection> detections;

  /// Area citra yang tampil di kanvas (hasil `BoxFit`); null = seluruh kanvas.
  final Rect? imageRect;

  @override
  void paint(Canvas canvas, Size size) {
    if (imageSize.isEmpty || size.isEmpty) return;

    final target = imageRect ?? (Offset.zero & size);
    if (target.isEmpty) return;
    final scaleX = target.width / imageSize.width;
    final scaleY = target.height / imageSize.height;
    final strokeWidth = (target.shortestSide * 0.008).clamp(1.5, 3.0);
    final fontSize = (target.shortestSide * 0.04).clamp(9.0, 12.0);

    canvas.save();
    canvas.clipRect(target);
    for (final detection in detections) {
      final rect = Rect.fromLTWH(
        target.left + detection.x * scaleX,
        target.top + detection.y * scaleY,
        detection.width * scaleX,
        detection.height * scaleY,
      ).intersect(target);
      if (rect.isEmpty) continue;

      final color = detection.isCracked
          ? AppColors.statusOffline
          : AppColors.statusConnected;

      canvas.drawRect(
        rect,
        Paint()
          ..color = color.withValues(alpha: 0.12)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );

      _paintLabel(
        canvas: canvas,
        bounds: target,
        box: rect,
        color: color,
        fontSize: fontSize,
        text: detection.displayLabel,
      );
    }
    canvas.restore();
  }

  void _paintLabel({
    required Canvas canvas,
    required Rect bounds,
    required Rect box,
    required Color color,
    required double fontSize,
    required String text,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: bounds.width);

    final horizontalPadding = fontSize * 0.45;
    final verticalPadding = fontSize * 0.2;
    final labelWidth = textPainter.width + horizontalPadding * 2;
    final labelHeight = textPainter.height + verticalPadding * 2;

    var left = box.left;
    var top = box.top - labelHeight - 2;
    if (top < bounds.top) top = box.top + 2;
    if (top + labelHeight > bounds.bottom) {
      top = bounds.bottom - labelHeight;
    }
    if (left + labelWidth > bounds.right) {
      left = bounds.right - labelWidth;
    }
    if (left < bounds.left) left = bounds.left;
    if (top < bounds.top) top = bounds.top;

    final badge = Rect.fromLTWH(left, top, labelWidth, labelHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(badge, Radius.circular(fontSize * 0.35)),
      Paint()..color = color,
    );
    textPainter.paint(
      canvas,
      Offset(left + horizontalPadding, top + verticalPadding),
    );
  }

  @override
  bool shouldRepaint(covariant EggDetectionPainter oldDelegate) {
    return imageSize != oldDelegate.imageSize ||
        imageRect != oldDelegate.imageRect ||
        !listEquals(detections, oldDelegate.detections);
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.candlingDarkDeep,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: AppColors.textSlateLight,
          size: 28,
        ),
      ),
    );
  }
}
