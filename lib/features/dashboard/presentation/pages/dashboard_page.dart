import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/dashboard/presentation/widgets/sensor_history_chart.dart';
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

    final mqttOnline = sensor?.hasLiveTelemetry == true;
    final isConnected = snapshot.online || mqttOnline;
    final temperature = sensor?.temperature ?? snapshot.temperature;
    final humidity = sensor?.humidity ?? snapshot.humidity;
    final sensorAt = sensor?.updatedAt ?? snapshot.lastSensorAt;
    final updateTime = sensorAt == null
        ? null
        : TimeOfDay.fromDateTime(sensorAt).format(context);
    final temperatureText = temperature != null
        ? '${temperature.toStringAsFixed(1)}°C'
        : '--';
    final humidityText = humidity != null
        ? '${humidity.toStringAsFixed(0)}%'
        : '--';
    final tempStatus = temperature == null
        ? 'Belum ada data'
        : 'Pembacaan terakhir';
    final humidityStatus = humidity == null
        ? 'Belum ada data'
        : 'Pembacaan terakhir';
    final lamp = isConnected ? (sensor?.lamp ?? snapshot.lamp) : null;
    final motor = isConnected ? (sensor?.motor ?? snapshot.motor) : null;
    final paused =
        isConnected && (sensor?.motorPaused ?? snapshot.motorPaused) == true;
    final pendingPause =
        isConnected && !paused && snapshot.controlMotorPaused == true;
    final countdown = isConnected
        ? (sensor?.turnCountdownSec ?? snapshot.turnCountdownSec)
        : null;
    final activeLampMode =
        _optimisticLampMode ?? sensor?.lampMode ?? snapshot.lampMode;
    final lampModeLabel = switch (activeLampMode) {
      'auto' => 'Otomatis',
      'on' => 'Manual nyala',
      'off' => 'Manual mati',
      _ => null,
    };
    final lampValue = switch (lamp) {
      true => 'Nyala',
      false => 'Mati',
      null => '--',
    };
    final lampStatus = !isConnected
        ? 'Tidak diketahui'
        : lamp == null
        ? 'Belum melapor'
        : lampModeLabel != null
        ? 'Mode: $lampModeLabel'
        : 'Status perangkat';
    final motorValue = switch ((motor, paused)) {
      (true, _) => 'Berputar',
      (_, true) => 'Dijeda',
      (false, false) => 'Standby',
      _ => '--',
    };
    final motorStatus = !isConnected
        ? 'Tidak diketahui'
        : pendingPause
        ? 'Jeda diminta'
        : motor == true
        ? (snapshot.motorDurationSeconds != null
              ? 'Durasi ${snapshot.motorDurationSeconds} detik'
              : 'Sedang memutar')
        : paused
        ? 'Rotasi dijeda'
        : countdown != null
        ? (countdown == 0
              ? 'Segera berputar'
              : 'Putar lagi ${_formatCountdown(countdown)}')
        : snapshot.motorIntervalHours != null
        ? 'Setiap ${snapshot.motorIntervalHours} jam'
        : motor == null
        ? 'Belum melapor'
        : 'Jadwal aktif';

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
                  Semantics(
                    button: true,
                    label: unreadCount > 0
                        ? 'Notifikasi, $unreadCount belum dibaca'
                        : 'Notifikasi',
                    child: Tooltip(
                      message: 'Notifikasi',
                      child: Material(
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
                                        color: Color(0xFFB91C1C),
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
                    Text(
                      isConnected
                          ? 'Inkubator aktif mengirim telemetri sensor dan status perangkat.'
                          : 'Inkubator belum mengirim telemetri terbaru.',
                      style: const TextStyle(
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
                style: const TextStyle(color: Color(0xFF475569), fontSize: 11),
              ),
              const SizedBox(height: 12),

              _buildMonitoringGrid(
                tempCard: sensorCard(
                  title: 'Suhu Inkubator',
                  value: temperatureText,
                  icon: Icons.thermostat,
                  color: const Color(0xFF24538A),
                  background: const Color(0xFFEAF3FF),
                  status: tempStatus,
                ),
                humidityCard: sensorCard(
                  title: 'Kelembapan',
                  value: humidityText,
                  icon: Icons.water_drop_outlined,
                  color: const Color(0xFF7A5600),
                  background: const Color(0xFFFFF5D9),
                  status: humidityStatus,
                ),
                lampCard: sensorCard(
                  title: 'Lampu Pemanas',
                  value: lampValue,
                  icon: lamp == true
                      ? Icons.lightbulb_rounded
                      : Icons.lightbulb_outline_rounded,
                  color: lamp == true
                      ? const Color(0xFF9A4206)
                      : const Color(0xFF475569),
                  background: lamp == true
                      ? const Color(0xFFFFF1E0)
                      : const Color(0xFFF1F5F9),
                  status: lampStatus,
                ),
                motorCard: sensorCard(
                  title: 'Motor Pembalik',
                  value: motorValue,
                  icon: Icons.sync_rounded,
                  color: motor == true
                      ? const Color(0xFF1B6F40)
                      : paused
                      ? const Color(0xFF9B2D2D)
                      : isConnected && motor == false
                      ? const Color(0xFF315F9B)
                      : const Color(0xFF475569),
                  background: motor == true
                      ? const Color(0xFFE8F7EE)
                      : paused
                      ? const Color(0xFFFDEAEA)
                      : isConnected && motor == false
                      ? const Color(0xFFEEF4FB)
                      : const Color(0xFFF1F5F9),
                  status: motorStatus,
                ),
              ),

              const SizedBox(height: 8),
              Text(
                isConnected
                    ? 'Data sensor dan perangkat diperbarui otomatis.'
                    : 'Inkubator terputus. Angka yang terlihat adalah data terakhir.',
                style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
              ),

              const SizedBox(height: 22),

              SensorHistoryChart(
                serverHistory: snapshot.sensorHistory,
                mqttHistory: sensor?.history ?? const [],
                tempMin: snapshot.tempMin,
                tempMax: snapshot.tempMax,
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
                lampMode: activeLampMode,
                lampOn: lamp,
                motorRunning: motor,
                motorPaused: isConnected
                    ? (sensor?.motorPaused ?? snapshot.motorPaused)
                    : null,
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

  static String _formatCountdown(int seconds) {
    if (seconds < 60) return '$seconds detik';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours == 0) return '$minutes menit';
    return minutes == 0 ? '$hours jam' : '$hours jam $minutes menit';
  }

  Widget _buildMonitoringGrid({
    required Widget tempCard,
    required Widget humidityCard,
    required Widget lampCard,
    required Widget motorCard,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 640) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tempCard),
                const SizedBox(width: 12),
                Expanded(child: humidityCard),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Row(
                    key: const ValueKey('incubator-device-status'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: lampCard),
                      const SizedBox(width: 12),
                      Expanded(child: motorCard),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        if (constraints.maxWidth < 260) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tempCard,
              const SizedBox(height: 10),
              humidityCard,
              const SizedBox(height: 10),
              Column(
                key: const ValueKey('incubator-device-status'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [lampCard, const SizedBox(height: 10), motorCard],
              ),
            ],
          );
        }
        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tempCard),
                  const SizedBox(width: 12),
                  Expanded(child: humidityCard),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              key: const ValueKey('incubator-device-status'),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: lampCard),
                  const SizedBox(width: 12),
                  Expanded(child: motorCard),
                ],
              ),
            ),
          ],
        );
      },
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
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            status,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: color),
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
