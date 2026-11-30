import 'package:flutter/material.dart';

import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/widgets/live_detection_image.dart';

/// Komponen visual tampilan live candling telur.
///
/// Menampilkan foto tray inkubator dari backend (URL atau base64) dengan
/// keadaan loading, offline, error, dan tombol "Perbesar Foto".
class LiveCandlingDisplay extends StatelessWidget {
  const LiveCandlingDisplay({
    super.key,
    required this.onZoomIn,
    this.image = const IncubatorImage.empty(),
    this.detections = const [],
    this.isLoading = false,
    this.hasError = false,
    this.isOnline = false,
  });

  final void Function(IncubatorImage, List<EggDetection>) onZoomIn;

  /// Sumber gambar tray dari backend.
  final IncubatorImage image;

  /// Hasil deteksi YOLO yang digambar sebagai bounding box.
  final List<EggDetection> detections;

  /// Saat fetch pertama masih berjalan.
  final bool isLoading;

  /// Saat fetch gagal (server/error jaringan).
  final bool hasError;

  /// Status kamera ESP32-CAM.
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 280,
      decoration: BoxDecoration(
        color: AppColors.feedDark,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background gelap ruang candling
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.9,
                  colors: [AppColors.feedDarkSoft, AppColors.feedDark],
                ),
              ),
            ),
          ),

          Positioned.fill(child: _buildContent()),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (!image.isEmpty) {
      return LiveDetectionImage(
        image: image,
        detections: detections,
        keepPreviousPhoto: true,
        overlayBuilder: (photo, visibleDetections) => Stack(
          children: [
            if (visibleDetections.isNotEmpty)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _DetectionBadge(detections: visibleDetections),
                ),
              ),
            Positioned(
              right: 14,
              bottom: 14,
              child: FilledButton.icon(
                onPressed: () => onZoomIn(photo, visibleDetections),
                style: FilledButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                  backgroundColor: Colors.white.withValues(alpha: 0.92),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                icon: const Icon(Icons.search, size: 16),
                label: const Text('Perbesar Foto'),
              ),
            ),
          ],
        ),
      );
    }

    if (isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.tertiary,
            ),
            SizedBox(height: 10),
            Text(
              'Menghubungkan ke inkubator...',
              style: TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      );
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    final title = hasError
        ? 'Gagal memuat data dari server'
        : isOnline
        ? 'Menunggu Tangkapan Citra'
        : 'Inkubator Offline / Kamera Terputus';
    final subtitle = hasError
        ? 'Periksa koneksi internet lalu coba lagi'
        : isOnline
        ? 'Kamera ESP32-CAM sedang memproses frame'
        : 'ESP32 belum mengirim citra tray ke server';

    return Container(
      width: double.infinity,
      height: 280,
      color: AppColors.feedDark,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasError
                  ? Icons.cloud_off_outlined
                  : isOnline
                  ? Icons.camera_alt_outlined
                  : Icons.videocam_off_outlined,
              size: 42,
              color: Colors.white.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectionBadge extends StatelessWidget {
  const _DetectionBadge({required this.detections});

  final List<EggDetection> detections;

  @override
  Widget build(BuildContext context) {
    final cracked = detections.where((d) => d.isCracked).length;
    final label = cracked > 0
        ? 'YOLO • ${detections.length} telur • $cracked retak'
        : 'YOLO • ${detections.length} telur';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: cracked > 0
                  ? AppColors.statusOffline
                  : AppColors.statusConnected,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
