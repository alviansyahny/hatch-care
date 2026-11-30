import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/domain/repositories/incubator_repository.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';

class FakeRepository implements IncubatorRepository {
  int calls = 0;
  int captures = 0;
  Future<IncubatorSnapshot> Function()? next;
  String? queriedCapture;

  @override
  Future<IncubatorSnapshot> fetchLatest({
    String? captureCommandId,
    bool includeHistory = false,
  }) {
    queriedCapture = captureCommandId;
    calls++;
    return next?.call() ?? Future.value(const IncubatorSnapshot.empty());
  }

  @override
  Future<String> triggerCapture() async {
    captures++;
    return 'requested';
  }

  @override
  Future<List<IncubatorHistoryEntry>> fetchHistory() async => [];

  @override
  Future<void> resumeMotor() async {}
}

void main() {
  testWidgets('polling berjalan setiap 30 detik dan berhenti saat dispose', (
    tester,
  ) async {
    final repo = FakeRepository();
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    await tester.pump();
    expect(repo.calls, 1);
    await tester.pump(const Duration(seconds: 10));
    expect(repo.calls, 1);
    await tester.pump(const Duration(seconds: 20));
    expect(repo.calls, 2);
    await tester.pump(const Duration(seconds: 30));
    expect(repo.calls, 3);
    subscription.close();
    container.dispose();
    await tester.pump(const Duration(seconds: 60));
    expect(repo.calls, 3);
  });

  testWidgets('request lambat tidak bertumpuk dan error polling dicoba lagi', (
    tester,
  ) async {
    final repo = FakeRepository();
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    await tester.pump();
    final pending = Completer<IncubatorSnapshot>();
    repo.next = () => pending.future;
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 60));
    expect(repo.calls, 2);
    pending.completeError(StateError('offline'));
    await tester.pump();
    expect(container.read(incubatorLatestProvider).hasError, isTrue);
    repo.next = null;
    await tester.pump(const Duration(seconds: 30));
    expect(repo.calls, 3);
    expect(container.read(incubatorLatestProvider).hasValue, isTrue);
    subscription.close();
    container.dispose();
  });

  testWidgets('background berhenti, resume langsung fetch sekali', (
    tester,
  ) async {
    final repo = FakeRepository();
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 90));
    expect(repo.calls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repo.calls, 2);
    await tester.pump(const Duration(seconds: 30));
    expect(repo.calls, 3);
    subscription.close();
    container.dispose();
  });

  testWidgets('resume tidak menumpuk request yang masih berjalan', (
    tester,
  ) async {
    final repo = FakeRepository();
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    await tester.pump();
    final pending = Completer<IncubatorSnapshot>();
    repo.next = () => pending.future;
    await tester.pump(const Duration(seconds: 30));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 60));
    expect(repo.calls, 2);
    pending.complete(const IncubatorSnapshot.empty());
    await tester.pump();
    repo.next = null;
    await tester.pump(const Duration(seconds: 30));
    expect(repo.calls, 3);
    subscription.close();
    container.dispose();
  });

  testWidgets('dispose saat request aktif menghentikan polling', (
    tester,
  ) async {
    final repo = FakeRepository();
    final pending = Completer<IncubatorSnapshot>();
    repo.next = () => pending.future;
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    await tester.pump();
    subscription.close();
    await tester.pump();
    await tester.pump();
    pending.complete(const IncubatorSnapshot.empty());
    await tester.pump(const Duration(seconds: 60));
    expect(repo.calls, 1);
    expect(tester.takeException(), isNull);
    container.dispose();
  });

  testWidgets('recapture menunggu request aktif dan melanjutkan polling', (
    tester,
  ) async {
    final repo = FakeRepository();
    final container = ProviderContainer(
      overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
    );
    final subscription = container.listen(incubatorLatestProvider, (_, _) {});
    final recaptureSubscription = container.listen(
      incubatorRecaptureProvider,
      (_, _) {},
    );
    await tester.pump();
    final pending = Completer<IncubatorSnapshot>();
    repo.next = () => pending.future;
    await tester.pump(const Duration(seconds: 30));
    final result = container.read(incubatorLatestProvider.notifier).recapture();
    await tester.pump();
    expect(repo.captures, 0);
    pending.complete(const IncubatorSnapshot.empty());
    repo.next = () async => const IncubatorSnapshot(
      online: true,
      image: IncubatorImage.network('new'),
      totalEggs: 0,
      detections: [],
      history: [],
    );
    await tester.pump();
    expect(repo.captures, 1);
    var finished = false;
    unawaited(result.then((_) => finished = true));
    await tester.pump(const Duration(seconds: 2));
    expect(repo.queriedCapture, 'requested');
    expect(finished, isFalse);
    repo.next = () async => const IncubatorSnapshot(
      online: true,
      image: IncubatorImage.network('other'),
      totalEggs: 0,
      detections: [],
      history: [],
      captureResult: IncubatorCaptureResult(
        commandId: 'requested',
        status: 'received',
        detectionStatus: 'success',
        totalEggs: 2,
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect((await result)?.totalEggs, 2);
    expect(container.read(incubatorRecaptureProvider), isFalse);
    final calls = repo.calls;
    await tester.pump(const Duration(seconds: 30));
    expect(repo.calls, calls + 1);
    recaptureSubscription.close();
    subscription.close();
    container.dispose();
  });

  testWidgets(
    'recapture selesai saat foto baru + YOLO masuk tanpa capture_result',
    (tester) async {
      final repo = FakeRepository();
      repo.next = () async => const IncubatorSnapshot(
        online: true,
        image: IncubatorImage.network('https://example.com/inc_1.jpg'),
        totalEggs: 2,
        detectionStatus: 'success',
        detections: [],
        history: [],
      );
      final container = ProviderContainer(
        overrides: [incubatorRepositoryProvider.overrideWithValue(repo)],
      );
      final subscription = container.listen(incubatorLatestProvider, (_, _) {});
      final recaptureSub = container.listen(
        incubatorRecaptureProvider,
        (_, _) {},
      );
      await tester.pump();

      final future = container.read(incubatorLatestProvider.notifier).recapture();
      var finished = false;
      unawaited(future.then((_) => finished = true));

      // Foto baru masuk tetapi YOLO masih pending -> tetap menunggu.
      repo.next = () async => const IncubatorSnapshot(
        online: true,
        image: IncubatorImage.network('https://example.com/inc_2.jpg'),
        totalEggs: 0,
        detectionStatus: 'pending',
        detections: [],
        history: [],
      );
      await tester.pump(const Duration(seconds: 2));
      expect(finished, isFalse);

      // YOLO selesai -> langsung berhenti tanpa menunggu timeout 50 detik.
      repo.next = () async => const IncubatorSnapshot(
        online: true,
        image: IncubatorImage.network('https://example.com/inc_2.jpg'),
        totalEggs: 4,
        detectionStatus: 'success',
        detections: [],
        history: [],
      );
      await tester.pump(const Duration(seconds: 2));
      final result = await future;
      expect(finished, isTrue);
      expect(result?.status, 'received');
      expect(result?.detectionStatus, 'success');
      expect(result?.totalEggs, 4);
      expect(container.read(incubatorRecaptureProvider), isFalse);

      recaptureSub.close();
      subscription.close();
      container.dispose();
    },
  );
}
