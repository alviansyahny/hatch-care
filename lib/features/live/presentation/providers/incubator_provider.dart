import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/live/data/repositories/incubator_repository_impl.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/domain/repositories/incubator_repository.dart';

/// Provider repository inkubator — dibuat dari klien HTTP bersama.
final incubatorRepositoryProvider = Provider<IncubatorRepository>((ref) {
  return IncubatorRepositoryImpl(
    ref.watch(apiClientProvider),
    token: ref.watch(authSessionProvider)?.token,
  );
});

// ---------------------------------------------------------------------------
// Polling snapshot server (30 detik; sensor live datang dari MQTT)
// ---------------------------------------------------------------------------

/// State polling `GET /incubator/latest` tiap 30 detik untuk foto, YOLO, dan
/// sinkronisasi riwayat/kontrol (telemetri sensor live dipasok oleh MQTT).
///
/// - Timer berhenti saat layar ditutup (autoDispose) dan saat app di
///   background.
/// - Saat kembali ke foreground: fetch langsung, lalu timer lanjut.
/// - Tick dilewati jika request sebelumnya belum selesai (tidak menumpuk).
/// - Semua kegagalan dipetakan ke pesan Indonesia.
class IncubatorLatestNotifier extends AsyncNotifier<IncubatorSnapshot> {
  static const _pollInterval = Duration(seconds: 30);
  static const _recaptureTimeout = Duration(seconds: 50);
  static const _recapturePollInterval = Duration(seconds: 2);

  Timer? _timer;
  Future<IncubatorSnapshot>? _inFlight;
  bool _recapturing = false;
  bool _disposed = false;
  bool _foreground = true;
  AppLifecycleListener? _lifecycle;

  @override
  FutureOr<IncubatorSnapshot> build() {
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
          if (!_recapturing) unawaited(_poll());
        } else {
          _stopTimer();
        }
      },
    );
    _startTimer();
    return _fetch();
  }

  /// Fetch manual (tombol refresh / periksa ulang).
  Future<void> refresh() async {
    if (!_recapturing && !_disposed) await _fetch();
  }

  /// Meminta capture baru lalu menunggu foto + hasil YOLO terbaru.
  ///
  /// Mengembalikan hasil permintaan ini, atau null jika belum dikonfirmasi.
  Future<IncubatorCaptureResult?> recapture() async {
    if (_disposed || _recapturing) return null;
    _recapturing = true;
    _stopTimer();
    ref.read(incubatorRecaptureProvider.notifier).set(true);
    IncubatorCaptureResult? result;
    try {
      final pending = _inFlight;
      if (pending != null) {
        try {
          await pending;
        } catch (_) {
          // A failed earlier refresh does not prevent a new capture.
        }
      }
      if (_disposed) return null;
      final previousPhotoUrl = state.value?.image.networkUrl;
      final previousCaptureAt = state.value?.lastCaptureAt;
      final repo = ref.read(incubatorRepositoryProvider);
      final commandId = await repo.triggerCapture();
      final stopwatch = Stopwatch()..start();
      while (!_disposed && stopwatch.elapsed < _recaptureTimeout) {
        await Future<void>.delayed(_recapturePollInterval);
        if (_disposed) return null;
        if (!_foreground) continue;
        final IncubatorSnapshot snapshot;
        try {
          snapshot = await repo.fetchLatest(captureCommandId: commandId);
        } catch (_) {
          continue;
        }
        if (_disposed) return null;
        state = AsyncData(snapshot);
        final candidate = snapshot.captureResult;
        if (candidate?.commandId == commandId) {
          result = candidate;
          if (result!.status == 'failed' ||
              result.detectionStatus != 'pending') {
            return result;
          }
          continue;
        }
        // Fallback untuk backend yang belum mengirim field `capture_result`.
        final photoChanged =
            (snapshot.image.networkUrl != null &&
                snapshot.image.networkUrl != previousPhotoUrl) ||
            (snapshot.lastCaptureAt != null &&
                snapshot.lastCaptureAt != previousCaptureAt);
        if (photoChanged &&
            (snapshot.detectionStatus == 'success' ||
                snapshot.detectionStatus == 'failed')) {
          return IncubatorCaptureResult(
            commandId: commandId,
            status: 'received',
            detectionStatus: snapshot.detectionStatus,
            totalEggs: snapshot.totalEggs,
          );
        }
      }
      return result;
    } finally {
      _recapturing = false;
      if (!_disposed) {
        ref.read(incubatorRecaptureProvider.notifier).set(false);
        _startTimer();
      }
    }
  }

  Future<void> _poll() async {
    if (_disposed || !_foreground || _recapturing || _inFlight != null) return;
    try {
      await _fetch();
    } catch (_) {
      // _fetch publishes the error; the next tick retries.
    }
  }

  Future<IncubatorSnapshot> _fetch() => _inFlight ??= _fetchOnce();

  Future<IncubatorSnapshot> _fetchOnce() async {
    try {
      final snapshot = await ref
          .read(incubatorRepositoryProvider)
          .fetchLatest();
      if (!_disposed) {
        state = AsyncData(snapshot);
      }
      return snapshot;
    } catch (e, stack) {
      if (!_disposed) state = AsyncError(e, stack);
      rethrow;
    } finally {
      _inFlight = null;
    }
  }

  void _startTimer() {
    if (_disposed || !_foreground || _recapturing) return;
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
}

/// Provider snapshot inkubator (autoDispose: berhenti saat layar ditutup).
final incubatorLatestProvider =
    AsyncNotifierProvider.autoDispose<
      IncubatorLatestNotifier,
      IncubatorSnapshot
    >(IncubatorLatestNotifier.new);

/// Status tombol "Periksa Ulang Telur" sedang menunggu capture + YOLO.
class IncubatorRecaptureNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Mengubah status proses periksa ulang.
  void set(bool value) {
    state = value;
  }
}

final incubatorRecaptureProvider =
    NotifierProvider.autoDispose<IncubatorRecaptureNotifier, bool>(
      IncubatorRecaptureNotifier.new,
    );
