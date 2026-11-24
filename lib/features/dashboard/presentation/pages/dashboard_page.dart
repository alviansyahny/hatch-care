import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/live/presentation/providers/sensor_mqtt_provider.dart';
import 'package:hatch_care/features/notification/presentation/providers/notification_provider.dart';
import 'package:hatch_care/features/remote_control/incubator_manual_control_card.dart';
import 'package:hatch_care/features/remote_control/remote_control_api.dart';

/// Halaman Dashboard HATCH-CARE sesuai tampilan dan tata letak versi tim backend.
///
/// Data sensor nyata diambil dari backend IoT (provider inkubator yang sama
/// dengan halaman Live — satu sumber polling, tidak ada HTTP di layar).
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _resumingMotor = false;
  bool _sendingControl = false;
  String? _optimisticLampMode;

  Future<void> _sendManualControl(
    Map<String, dynamic> payload,
    String successMessage,
  ) async {
    setState(() => _sendingControl = true);
    try {
      final result = await ref
          .read(remoteControlApiProvider)
          .request('incubator/control', data: payload);
      final control = result['control'];
      final nextLampMode = control is Map && control['lampMode'] is String
          ? control['lampMode'] as String
          : null;
      if (mounted && nextLampMode != null) {
        setState(() => _optimisticLampMode = nextLampMode);
      }
      try {
        await ref.read(incubatorLatestProvider.notifier).refresh();
        if (mounted &&
            ref.read(incubatorLatestProvider).value?.lampMode != null) {
          setState(() => _optimisticLampMode = null);
        }
      } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is ApiException
                  ? e.message
                  : 'Perintah gagal dikirim. Coba lagi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingControl = false);
    }
  }

  final Color navy = const Color(0xFF0D3158);
  final Color blue = const Color(0xFF315F9B);
  final Color yellow = const Color(0xFFFFDF72);

  void showFeature(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature sedang disiapkan'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncSnapshot = ref.watch(incubatorLatestProvider);
    final snapshot = asyncSnapshot.value ?? const IncubatorSnapshot.empty();
    final sensor = ref.watch(sensorMqttProvider).value;
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    final temperature = snapshot.temperature;
    final humidity = snapshot.humidity;
    final sensorAt = snapshot.lastSensorAt;
    final updateTime = sensorAt == null
        ? null
        : TimeOfDay.fromDateTime(sensorAt).format(context);
    final temperatureText = temperature != null
        ? '${temperature.toStringAsFixed(1)}°C'
        : '--';
    final humidityText = humidity != null
        ? '${humidity.toStringAsFixed(0)}%'
        : '--';
    final isConnected = snapshot.online;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // HEADER
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Selamat Datang!',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Pantau kondisi inkubator dan perkembangan telur hari ini',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  // TOMBOL NOTIFIKASI
                  Material(
                    color: const Color(0xFFFFF3C4),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => context.push('/notifications'),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              color: Color(0xFF0D3158),
                              size: 22,
                            ),
                            if (unreadCount > 0)
                              Positioned(
                                top: 5,
                                right: 5,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFDC2626),
                                    shape: BoxShape.rectangle,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(8),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    unreadCount > 9 ? '9+' : '$unreadCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              if (snapshot.crackAlerts.isNotEmpty ||
                  snapshot.motorPaused == true) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3D7),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        snapshot.crackAlerts.isNotEmpty
                            ? 'Peringatan telur retak'
                            : 'Rotasi motor dijeda',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF743C00),
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        snapshot.crackAlerts.isNotEmpty
                            ? '${snapshot.crackAlerts.length} telur terdeteksi retak dengan confidence di atas ${snapshot.crackConfidencePercent}%. Periksa dan pindahkan telur yang retak, lalu periksa ulang.'
                            : 'Tidak ada telur retak di atas ambang ${snapshot.crackConfidencePercent}% pada foto terbaru, tetapi rotasi motor masih dijeda.',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        !snapshot.online
                            ? 'Status motor tidak dapat dipastikan saat inkubator terputus.'
                            : switch (snapshot.motorPaused) {
                                true => 'Telemetri: rotasi motor dijeda.',
                                false =>
                                  'Telemetri: jeda rotasi motor tidak aktif.',
                                null => 'Telemetri jeda motor belum tersedia.',
                              },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: ref.watch(incubatorRecaptureProvider)
                                ? null
                                : () async {
                                    try {
                                      final result = await ref
                                          .read(
                                            incubatorLatestProvider.notifier,
                                          )
                                          .recapture();
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(switch (result
                                                ?.status) {
                                              'received' =>
                                                'Foto baru diterima. Periksa hasil analisis.',
                                              'failed' =>
                                                'Perangkat gagal mengambil atau mengunggah foto.',
                                              _ =>
                                                'Perangkat belum mengonfirmasi hasil foto.',
                                            }),
                                          ),
                                        );
                                      }
                                    } catch (_) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Pemeriksaan ulang gagal. Coba lagi.',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            child: Text(
                              ref.watch(incubatorRecaptureProvider)
                                  ? 'Memeriksa...'
                                  : 'Periksa ulang',
                            ),
                          ),
                          if (snapshot.motorPaused != false)
                            FilledButton(
                              onPressed: _resumingMotor
                                  ? null
                                  : () async {
                                      setState(() => _resumingMotor = true);
                                      try {
                                        await ref
                                            .read(incubatorRepositoryProvider)
                                            .resumeMotor();
                                        try {
                                          await ref
                                              .read(
                                                incubatorLatestProvider
                                                    .notifier,
                                              )
                                              .refresh();
                                        } catch (_) {}
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Perintah melanjutkan dikirim. Tunggu telemetri perangkat untuk konfirmasi.',
                                              ),
                                            ),
                                          );
                                        }
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Perintah gagal dikirim. Coba lagi.',
                                              ),
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(
                                            () => _resumingMotor = false,
                                          );
                                        }
                                      }
                                    },
                              child: Text(
                                _resumingMotor
                                    ? 'Mengirim...'
                                    : 'Lanjutkan motor',
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // STATUS INKUBATOR
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D2747), Color(0xFF08203D)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: navy.withValues(alpha: 0.15),
                      blurRadius: 15,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 15,
                          backgroundColor: Color(0xFF294664),
                          child: Icon(
                            Icons.egg_alt,
                            color: Color(0xFFFFDF72),
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 9),
                        const Expanded(
                          child: Text(
                            'Status Inkubator',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  color: isConnected
                                      ? const Color(0xFF42D994)
                                      : const Color(0xFFEF4444),
                                  size: 8,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isConnected ? 'Terhubung' : 'Terputus',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 17),
                    const Text(
                      'Sistem PID aktif, parameter termal & sirkulasi udara beroperasi normal.',
                      style: TextStyle(
                        color: Color(0xFFB8D0F4),
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // MONITORING REAL TIME
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Expanded(
                    child: Text(
                      'Monitoring Real-Time',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF17395F),
                      ),
                    ),
                  ),
                  Icon(Icons.sensors, color: Color(0xFF4779B7)),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                updateTime == null
                    ? 'Bacaan sensor terbaru belum tersedia'
                    : 'Pembacaan sensor terakhir: $updateTime',
                style: const TextStyle(color: Color(0xFF8493A9), fontSize: 10),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: sensorCard(
                      title: 'Suhu Inkubator',
                      value: temperatureText,
                      icon: Icons.thermostat,
                      color: const Color(0xFF3976B8),
                      background: const Color(0xFFEAF3FF),
                      status: 'Sesuai target',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: sensorCard(
                      title: 'Kelembapan',
                      value: humidityText,
                      icon: Icons.water_drop_outlined,
                      color: const Color(0xFFB38A23),
                      background: const Color(0xFFFFF5D9),
                      status: 'Sesuai target',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),
              Text(
                isConnected
                    ? '*Data sensor real-time dari backend IoT. '
                          'Pembacaan diperbarui otomatis tiap 20 detik.'
                    : '*Inkubator tidak terhubung — nilai "--" berarti sensor '
                          'belum melapor. Data diperbarui otomatis tiap 20 detik.',
                style: const TextStyle(fontSize: 9, color: Color(0xFF8996A9)),
              ),

              const SizedBox(height: 22),

              _SensorHistoryChart(
                serverHistory: snapshot.sensorHistory,
                mqttHistory: sensor?.history ?? const [],
              ),

              const SizedBox(height: 20),

              // STATISTIK TELUR
              Row(
                children: [
                  Expanded(
                    child: eggStat(
                      icon: Icons.grid_view_rounded,
                      title: 'Total Telur',
                      count: snapshot.detectionStatus == 'success'
                          ? '${snapshot.totalEggs}'
                          : (snapshot.totalEggs > 0
                                ? '${snapshot.totalEggs}'
                                : '--'),
                      color: const Color(0xFFEAF1FF),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: eggStat(
                      image: 'assets/images/egg_736313.png',
                      title: 'Utuh',
                      count: snapshot.detectionStatus == 'success'
                          ? '${snapshot.detections.where((d) => d.label.trim().toLowerCase() == 'utuh').length}'
                          : '--',
                      color: const Color(0xFFFFF0B5),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: eggStat(
                      image: 'assets/images/cracked-egg_18041325.png',
                      title: 'Retak',
                      count: snapshot.detectionStatus == 'success'
                          ? '${snapshot.crackedEggCount}'
                          : '--',
                      color: const Color(0xFFDCE8FF),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              IncubatorManualControlCard(
                lampMode: _optimisticLampMode ?? snapshot.lampMode,
                lampOn: snapshot.lamp,
                motorRunning: snapshot.motor,
                motorPaused: snapshot.motorPaused,
                serverMotorPaused: snapshot.controlMotorPaused == true,
                busy: _sendingControl,
                onLampModeChanged: (mode) => _sendManualControl({
                  'lampMode': mode,
                }, 'Mode lampu ${mode.toUpperCase()} dikirim ke perangkat.'),
                onTriggerMotor: () => _sendManualControl({
                  'triggerMotor': true,
                }, 'Perintah putar dinamo dikirim ke perangkat.'),
              ),

              const SizedBox(height: 23),

              // FITUR UTAMA
              const Text(
                'Fitur Utama',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF17395F),
                ),
              ),
              const SizedBox(height: 12),

              featureTile(
                icon: Icons.videocam_outlined,
                title: 'Live Monitoring',
                subtitle: 'Pantau visual inkubator secara langsung 24/7',
                tag: 'ESP32-CAM',
                onTap: () => context.go('/home/live'),
              ),
              const SizedBox(height: 9),
              featureTile(
                icon: Icons.tune,
                title: 'Remote Control',
                subtitle: 'Atur kamera candling, lampu, dan motor',
                tag: 'PID Relay',
                onTap: () => context.push('/remote-control'),
              ),
              const SizedBox(height: 9),
              featureTile(
                icon: Icons.lightbulb_outline,
                title: 'Egg Checking',
                subtitle: 'Periksa kondisi embrio melalui proses candling',
                tag: 'AI Vision',
                onTap: () => context.go('/home/egg-check'),
              ),
              const SizedBox(height: 9),
              featureTile(
                icon: Icons.history,
                title: 'History',
                subtitle: 'Lihat riwayat monitoring dan perkembangan telur',
                tag: 'Data',
                onTap: () => context.go('/home/history'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // SENSOR CARD
  Widget sensorCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required Color background,
    required String status,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(title, style: TextStyle(fontSize: 10, color: color)),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(status, style: TextStyle(fontSize: 9, color: color)),
          ),
        ],
      ),
    );
  }

  // EGG STATISTIC
  Widget eggStat({
    IconData? icon,
    String? image,
    required String title,
    required String count,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: color,
            child: image == null
                ? Icon(icon, size: 15, color: navy)
                : Image.asset(
                    image,
                    width: 18,
                    height: 18,
                    excludeFromSemantics: true,
                  ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              style: const TextStyle(fontSize: 10, color: Color(0xFF60799F)),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              count,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: Color(0xFF17395F),
              ),
            ),
          ),
          const Text(
            'butir',
            style: TextStyle(fontSize: 9, color: Colors.blueGrey),
          ),
        ],
      ),
    );
  }

  // FEATURE TILE
  Widget featureTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required String tag,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: const Color(0xFFEAF2FC),
                child: Icon(icon, color: blue, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: Color(0xFF17395F),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE5F5EE),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            tag,
                            style: const TextStyle(
                              fontSize: 8,
                              color: Color(0xFF27865D),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF71839E),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFF82A4D2)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SensorHistoryChart extends StatelessWidget {
  const _SensorHistoryChart({
    required this.serverHistory,
    required this.mqttHistory,
  });

  final List<IncubatorHistoryEntry> serverHistory;
  final List<IncubatorHistoryEntry> mqttHistory;

  List<IncubatorHistoryEntry> _mergedEntries() {
    final server = serverHistory.where((e) => e.capturedAt != null).toList()
      ..sort((a, b) => a.capturedAt!.compareTo(b.capturedAt!));
    final lastServerAt = server.isEmpty ? null : server.last.capturedAt!;
    final merged = <IncubatorHistoryEntry>[
      ...server,
      ...mqttHistory.where(
        (e) =>
            e.capturedAt != null &&
            (lastServerAt == null || e.capturedAt!.isAfter(lastServerAt)),
      ),
    ]..sort((a, b) => a.capturedAt!.compareTo(b.capturedAt!));
    if (merged.isEmpty) return merged;
    final cutoff = merged.last.capturedAt!.subtract(const Duration(hours: 2));
    return merged.where((e) => !e.capturedAt!.isBefore(cutoff)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _mergedEntries();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Riwayat kondisi inkubator',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF17395F),
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Riwayat 2 jam terakhir dari server + update realtime MQTT',
                      style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
                    ),
                  ],
                ),
              ),
              if (entries.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF4FB),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${entries.length} titik',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF315F9B),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _SensorSeriesPanel(
            entries: entries,
            label: 'Suhu',
            unit: '°C',
            icon: Icons.thermostat,
            color: const Color(0xFF315F9B),
            targetMin: 37.0,
            targetMax: 38.0,
            valueOf: (e) => e.temperature,
          ),
          const SizedBox(height: 14),
          _SensorSeriesPanel(
            entries: entries,
            label: 'Kelembapan',
            unit: '%',
            icon: Icons.water_drop_outlined,
            color: const Color(0xFF8A5C00),
            targetMin: 55.0,
            targetMax: 65.0,
            valueOf: (e) => e.humidity,
          ),
        ],
      ),
    );
  }
}

class _SensorSeriesPanel extends StatelessWidget {
  const _SensorSeriesPanel({
    required this.entries,
    required this.label,
    required this.unit,
    required this.icon,
    required this.color,
    required this.targetMin,
    required this.targetMax,
    required this.valueOf,
  });

  final List<IncubatorHistoryEntry> entries;
  final String label;
  final String unit;
  final IconData icon;
  final Color color;
  final double targetMin;
  final double targetMax;
  final double? Function(IncubatorHistoryEntry) valueOf;

  String _formatNumber(double value) =>
      value.toStringAsFixed(unit == '%' ? 0 : 1);

  String _formatTime(DateTime date, {bool includeSeconds = false}) {
    final local = date.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    if (!includeSeconds) return '$hh:$mm';
    final ss = local.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final available = entries
        .where((e) => valueOf(e)?.isFinite ?? false)
        .toList();
    final hasSeries =
        available.length >= 2 &&
        available.first.capturedAt != available.last.capturedAt;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6EDF5)),
      ),
      child: hasSeries ? _buildChart(available) : _buildWaiting(available),
    );
  }

  Widget _buildWaiting(List<IncubatorHistoryEntry> available) {
    final singleValue = available.isNotEmpty ? valueOf(available.last) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            if (singleValue != null)
              Text(
                '${_formatNumber(singleValue)}$unit',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(Icons.show_chart, size: 18, color: Color(0xFF475569)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  singleValue == null
                      ? 'Menunggu sedikitnya dua pembacaan pada waktu berbeda.'
                      : '1 pembacaan diterima (${_formatNumber(singleValue)}$unit). Menunggu titik berikutnya.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChart(List<IncubatorHistoryEntry> available) {
    final values = available.map((e) => valueOf(e)!).toList();
    final low = values.reduce((a, b) => a < b ? a : b);
    final high = values.reduce((a, b) => a > b ? a : b);
    final latest = values.last;
    final inTarget = latest >= targetMin && latest <= targetMax;

    // Beri ruang vertikal cukup agar garis tidak menempel tepi atas/bawah.
    final span = (high - low).abs();
    final pad = (span < 1.0 ? 1.0 : span * 0.25);
    final minY = low - pad;
    final maxY = high + pad;
    final yInterval = (maxY - minY) / 2;

    final start = available.first.capturedAt!;
    final end = available.last.capturedAt!;
    final duration = end.difference(start).inMilliseconds.toDouble();
    final showSeconds = end.difference(start).inMinutes < 2;

    final spots = available
        .map(
          (e) => FlSpot(
            e.capturedAt!.difference(start).inMilliseconds.toDouble(),
            valueOf(e)!,
          ),
        )
        .toList();

    // Pita zona ideal hanya digambar jika beririsan dengan rentang sumbu Y.
    final bandStart = targetMin.clamp(minY, maxY);
    final bandEnd = targetMax.clamp(minY, maxY);
    final hasTargetBand = bandEnd > bandStart;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Baris atas: nama metrik + nilai terakhir
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${_formatNumber(latest)}$unit',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xFF17395F),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Ringkasan Min/Maks & Target ideal
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Min ${_formatNumber(low)} · Maks ${_formatNumber(high)}$unit',
              style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
            ),
            Text(
              'Target ${_formatNumber(targetMin)}–${_formatNumber(targetMax)}$unit${inTarget ? ' (Ideal)' : ''}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: inTarget ? FontWeight.w600 : FontWeight.normal,
                color: inTarget
                    ? const Color(0xFF1B6F40)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 136,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: duration,
              minY: minY,
              maxY: maxY,
              clipData: const FlClipData.all(),
              rangeAnnotations: hasTargetBand
                  ? RangeAnnotations(
                      horizontalRangeAnnotations: [
                        HorizontalRangeAnnotation(
                          y1: bandStart,
                          y2: bandEnd,
                          color: const Color(0xFF10B981).withValues(alpha: 0.1),
                        ),
                      ],
                    )
                  : null,
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    interval: yInterval,
                    getTitlesWidget: (value, meta) {
                      final isEdgeOrMid =
                          (value - minY).abs() < yInterval * 0.15 ||
                          (value - maxY).abs() < yInterval * 0.15 ||
                          (value - (minY + yInterval)).abs() < yInterval * 0.15;
                      if (!isEdgeOrMid) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        space: 6,
                        child: Text(
                          _formatNumber(value),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF475569),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(
                show: true,
                border: const Border(
                  bottom: BorderSide(color: Color(0xFFD5E0EC)),
                ),
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: yInterval,
                getDrawingHorizontalLine: (_) => const FlLine(
                  color: Color(0xFFDCE4EE),
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              lineTouchData: LineTouchData(
                handleBuiltInTouches: true,
                getTouchedSpotIndicator: (barData, spotIndexes) => spotIndexes
                    .map(
                      (_) => TouchedSpotIndicatorData(
                        FlLine(
                          color: color.withValues(alpha: 0.5),
                          strokeWidth: 1.5,
                          dashArray: [3, 3],
                        ),
                        FlDotData(
                          show: true,
                          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                            radius: 5,
                            color: Colors.white,
                            strokeWidth: 2.5,
                            strokeColor: color,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  tooltipBorderRadius: BorderRadius.circular(8),
                  getTooltipColor: (_) => const Color(0xFF0D3158),
                  getTooltipItems: (spots) => spots
                      .map(
                        (spot) => LineTooltipItem(
                          '${_formatTime(start.add(Duration(milliseconds: spot.x.round())), includeSeconds: showSeconds)}\n${_formatNumber(spot.y)}$unit',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  color: color,
                  barWidth: 2.5,
                  isStrokeCapRound: true,
                  isCurved: true,
                  curveSmoothness: 0.25,
                  preventCurveOverShooting: true,
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        color.withValues(alpha: 0.18),
                        color.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  dotData: FlDotData(
                    show: true,
                    checkToShowDot: (spot, barData) =>
                        available.length <= 8 || spot == barData.spots.last,
                    getDotPainter: (spot, _, barData, _) {
                      final isLast = spot == barData.spots.last;
                      return FlDotCirclePainter(
                        radius: isLast ? 4 : 2.5,
                        color: isLast ? Colors.white : color,
                        strokeWidth: isLast ? 2.5 : 0,
                        strokeColor: color,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 40),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _formatTime(start, includeSeconds: showSeconds),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ),
              if (available.length >= 3 && !showSeconds) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatTime(
                        start.add(
                          Duration(milliseconds: (duration / 2).round()),
                        ),
                      ),
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _formatTime(end, includeSeconds: showSeconds),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
