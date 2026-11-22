import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hatch_care/core/config/app_config.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/history/domain/models/history_models.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';

// ---------------------------------------------------------------------------
// Data riwayat tangkapan
// ---------------------------------------------------------------------------

/// State halaman History: daftar tangkapan kamera + kondisi terkini.
///
/// Polling ringan tiap 5 detik saat tab History aktif dan app di foreground,
/// otomatis berhenti saat tab tidak aktif, app di background, atau layar
/// ditutup.
class IncubatorHistoryNotifier extends AsyncNotifier<CaptureHistoryData> {
  static const _pollInterval = Duration(seconds: 5);

  Timer? _timer;
  bool _inFlight = false;
  bool _disposed = false;
  bool _foreground = true;
  bool _active = true;
  AppLifecycleListener? _lifecycle;

  @override
  FutureOr<CaptureHistoryData> build() {
    ref.onDispose(_stop);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final foreground = state == AppLifecycleState.resumed;
        if (_foreground == foreground) return;
        _foreground = foreground;
        if (foreground) {
          _startTimer();
          if (_active) unawaited(_poll());
        } else {
          _stopTimer();
        }
      },
    );
    _startTimer();
    return _fetch();
  }

  /// Menyesuaikan polling dengan status aktif tab History di `IndexedStack`.
  void setActive(bool active, {bool refreshNow = false}) {
    if (_disposed) return;
    _active = active;
    if (active) {
      _startTimer();
      if (refreshNow) unawaited(_poll());
    } else {
      _stopTimer();
    }
  }

  /// Fetch manual (tombol refresh).
  Future<void> refresh() => _fetch(manual: true);

  Future<void> _poll() async {
    if (_disposed || !_foreground || !_active || _inFlight) return;
    try {
      await _fetch(silent: true);
    } catch (_) {
      // Tick berikutnya akan mencoba lagi tanpa menghapus data yang tampil.
    }
  }

  Future<CaptureHistoryData> _fetch({
    bool manual = false,
    bool silent = false,
  }) async {
    if (_disposed || _inFlight) {
      return state.value ?? const CaptureHistoryData.empty();
    }
    _inFlight = true;
    if (manual) {
      ref.read(captureRefreshingProvider.notifier).set(true);
    }
    try {
      final snapshot = await ref
          .read(incubatorRepositoryProvider)
          .fetchLatest(includeHistory: true);
      final data = _toHistoryData(snapshot);
      if (!_disposed) {
        state = AsyncData(data);
      }
      return data;
    } on ApiException catch (e, stack) {
      if (!_disposed && (!silent || !state.hasValue)) {
        state = AsyncError(e, stack);
      }
      rethrow;
    } finally {
      _inFlight = false;
      if (manual && !_disposed) {
        ref.read(captureRefreshingProvider.notifier).set(false);
      }
    }
  }

  void _startTimer() {
    if (_disposed || !_foreground || !_active) return;
    _timer ??= Timer.periodic(_pollInterval, (_) => unawaited(_poll()));
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _stop() {
    _disposed = true;
    _stopTimer();
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  /// Memetakan snapshot Live menjadi data halaman History.
  ///
  /// Setiap entri history memakai hasil deteksi YOLO miliknya sendiri
  /// (`detection` per foto), jadi analisis tidak hilang saat foto baru masuk.
  /// Untuk data backend lama yang belum punya `detection` per entri, hasil
  /// snapshot terbaru dipakai sebagai fallback pada foto terbaru.
  CaptureHistoryData _toHistoryData(IncubatorSnapshot snapshot) {
    final latestUrl = snapshot.image.networkUrl;
    final snapshotHasDetection =
        snapshot.detectionStatus != null || snapshot.detections.isNotEmpty;
    final records = <CaptureRecord>[];
    for (final entry in snapshot.history) {
      final image = _resolveImage(entry.imageUrl);
      final isLatest =
          latestUrl != null &&
          image.networkUrl != null &&
          image.networkUrl == latestUrl;
      final useSnapshotFallback =
          isLatest && entry.detectionStatus == null && snapshotHasDetection;
      final detectionStatus = useSnapshotFallback
          ? (snapshot.detectionStatus ?? 'success')
          : entry.detectionStatus;
      final detections = useSnapshotFallback
          ? snapshot.detections
          : entry.detections;
      final detectedCount = useSnapshotFallback
          ? snapshot.totalEggs
          : (entry.totalEggs ?? detections.length);
      records.add(
        CaptureRecord(
          id: entry.id ?? entry.imageUrl,
          filename: _filenameFrom(entry.imageUrl),
          image: image,
          capturedAt: entry.capturedAt,
          temperature: entry.temperature,
          humidity: entry.humidity,
          lamp: entry.lamp,
          motor: entry.motor,
          sizeKb: entry.sizeKb,
          eggCount: detectionStatus == 'success' ? detectedCount : null,
          detectionStatus: detectionStatus,
          detections: detections,
        ),
      );
    }
    return CaptureHistoryData(
      online: snapshot.online,
      records: records,
      temperature: snapshot.temperature,
      humidity: snapshot.humidity,
    );
  }

  /// Mengubah URL mentah (relatif/absolut/base64) menjadi [IncubatorImage].
  IncubatorImage _resolveImage(String? raw) {
    if (raw == null || raw.isEmpty) return const IncubatorImage.empty();
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return IncubatorImage.network(raw);
    }
    if (raw.startsWith('/')) {
      return IncubatorImage.network('${AppConfig.apiBaseUrl}$raw');
    }
    if (raw.contains(',')) raw = raw.split(',').last;
    return IncubatorImage.base64(raw);
  }

  String? _filenameFrom(String? url) {
    if (url == null || url.isEmpty) return null;
    final withoutQuery = url.split('?').first;
    final segments = withoutQuery.split('/');
    return segments.isEmpty ? null : segments.last;
  }
}

/// Provider data halaman History (autoDispose: berhenti saat layar ditutup).
final incubatorHistoryProvider =
    AsyncNotifierProvider.autoDispose<
      IncubatorHistoryNotifier,
      CaptureHistoryData
    >(IncubatorHistoryNotifier.new);

/// Status refresh manual sedang berjalan (untuk spinner tombol refresh).
class CaptureRefreshingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Mengubah status refresh.
  void set(bool value) {
    state = value;
  }
}

final captureRefreshingProvider =
    NotifierProvider<CaptureRefreshingNotifier, bool>(
      CaptureRefreshingNotifier.new,
    );

// ---------------------------------------------------------------------------
// Filter state
// ---------------------------------------------------------------------------

/// Notifier state filter daftar tangkapan.
class CaptureFilterNotifier extends Notifier<CaptureFilter> {
  @override
  CaptureFilter build() => CaptureFilter.semua;

  /// Mengubah filter aktif.
  void setFilter(CaptureFilter filter) {
    state = filter;
  }
}

/// Provider state filter daftar tangkapan.
final captureFilterProvider =
    NotifierProvider<CaptureFilterNotifier, CaptureFilter>(
      CaptureFilterNotifier.new,
    );

// ---------------------------------------------------------------------------
// Provider turunan
// ---------------------------------------------------------------------------

/// Jumlah tangkapan per filter (untuk label chip).
final captureFilterCountsProvider = Provider<Map<CaptureFilter, int>>((ref) {
  final records = ref.watch(incubatorHistoryProvider).value?.records;
  final list = records ?? const <CaptureRecord>[];
  return {
    CaptureFilter.semua: list.length,
    CaptureFilter.lampuNyala: list.where((r) => r.lamp == true).length,
    CaptureFilter.lampuMati: list.where((r) => r.lamp == false).length,
  };
});

/// Daftar tangkapan yang sudah difilter sesuai [captureFilterProvider].
final filteredCaptureRecordsProvider = Provider<List<CaptureRecord>>((ref) {
  final filter = ref.watch(captureFilterProvider);
  final data = ref.watch(incubatorHistoryProvider).value;
  final records = data?.records ?? const <CaptureRecord>[];
  return switch (filter) {
    CaptureFilter.semua => records,
    CaptureFilter.lampuNyala => records.where((r) => r.lamp == true).toList(),
    CaptureFilter.lampuMati => records.where((r) => r.lamp == false).toList(),
  };
});
