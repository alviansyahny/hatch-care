import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/live/presentation/providers/incubator_provider.dart';
import 'package:hatch_care/features/remote_control/remote_control_api.dart';

class RemoteControlPage extends ConsumerStatefulWidget {
  const RemoteControlPage({super.key});

  @override
  ConsumerState<RemoteControlPage> createState() => _RemoteControlPageState();
}

class _RemoteControlPageState extends ConsumerState<RemoteControlPage> {
  Map<String, dynamic>? camera;
  Map<String, dynamic>? incubator;
  String? error;
  bool busy = false;
  final _cameraForm = GlobalKey<FormState>();
  final _incubatorForm = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = ref.read(remoteControlApiProvider);
      final results = await Future.wait([
        api.request('candling/settings'),
        api.request('incubator/control'),
      ]);
      if (!mounted) return;
      setState(() {
        camera = results[0];
        incubator = Map<String, dynamic>.from(results[1]['control'] as Map);
        incubator!['crackConfidencePercent'] ??= 80;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiException
              ? e.message
              : 'Data pengaturan tidak valid.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _send(String path, Map<String, dynamic> data) async {
    setState(() => busy = true);
    try {
      final result = await ref
          .read(remoteControlApiProvider)
          .request(path, data: data);
      if (!mounted) return;
      setState(() {
        if (path == 'candling/settings') {
          camera = result;
        } else {
          incubator = Map<String, dynamic>.from(result['control'] as Map);
          incubator!['crackConfidencePercent'] ??= 80;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path == 'candling/settings'
                ? 'Pengaturan candling disimpan.'
                : 'Perintah diterima broker, menunggu telemetri perangkat.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is ApiException ? e.message : 'Gagal menyimpan pengaturan.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _numberField(
    String title,
    Map<String, dynamic> values,
    String key,
    double min,
    double max,
  ) {
    final decimal = key.startsWith('temp');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        initialValue: (values[key] as num).toString(),
        enabled: !busy,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        decoration: InputDecoration(
          labelText: title,
          helperText:
              'Rentang ${min.toStringAsFixed(0)}–${max.toStringAsFixed(0)}',
          border: const OutlineInputBorder(),
        ),
        validator: (text) {
          final value = num.tryParse((text ?? '').replaceAll(',', '.'));
          if (value == null ||
              !value.isFinite ||
              value < min ||
              value > max ||
              (!decimal && value != value.roundToDouble())) {
            return 'Masukkan ${decimal ? 'angka' : 'bilangan bulat'} antara ${min.toStringAsFixed(0)} dan ${max.toStringAsFixed(0)}.';
          }
          return null;
        },
        onSaved: (text) {
          final value = num.parse(text!.replaceAll(',', '.'));
          values[key] = decimal ? value.toDouble() : value.toInt();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final motorPaused = ref.watch(incubatorLatestProvider).value?.motorPaused;
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: const Text('Remote Control'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!),
                  TextButton(onPressed: _load, child: const Text('Coba lagi')),
                ],
              ),
            )
          : camera == null || incubator == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    const Text(
                      'Kamera & relay candling',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Form(
                      key: _cameraForm,
                      child: Column(
                        children: [
                          _numberField(
                            'Eksposur',
                            camera!,
                            'exposure',
                            0,
                            1200,
                          ),
                          _numberField('Gain sensor', camera!, 'gain', 0, 30),
                          _numberField(
                            'Kualitas JPEG',
                            camera!,
                            'quality',
                            4,
                            15,
                          ),
                          _numberField(
                            'Tunggu LED (ms)',
                            camera!,
                            'settle_ms',
                            100,
                            3000,
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () {
                              if (!_cameraForm.currentState!.validate()) return;
                              _cameraForm.currentState!.save();
                              _send('candling/settings', camera!);
                            },
                      child: const Text('Simpan pengaturan candling'),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Inkubator',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Pengaturan tersimpan di server, status perangkat dapat berbeda.',
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: incubator!['lampMode'] as String,
                      decoration: const InputDecoration(
                        labelText: 'Mode lampu',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text('Otomatis'),
                        ),
                        DropdownMenuItem(value: 'on', child: Text('Nyala')),
                        DropdownMenuItem(value: 'off', child: Text('Mati')),
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() => incubator!['lampMode'] = v),
                    ),
                    Form(
                      key: _incubatorForm,
                      child: Column(
                        children: [
                          _numberField(
                            'Suhu minimum (°C)',
                            incubator!,
                            'tempMin',
                            30,
                            40,
                          ),
                          _numberField(
                            'Suhu maksimum (°C)',
                            incubator!,
                            'tempMax',
                            30,
                            40,
                          ),
                          _numberField(
                            'Interval motor (jam)',
                            incubator!,
                            'motorIntervalHours',
                            1,
                            24,
                          ),
                          _numberField(
                            'Durasi motor (detik)',
                            incubator!,
                            'motorDurationSeconds',
                            1,
                            180,
                          ),
                          _numberField(
                            'Interval foto (detik)',
                            incubator!,
                            'captureIntervalSeconds',
                            15,
                            3600,
                          ),
                          _numberField(
                            'Ambang confidence retak (%)',
                            incubator!,
                            'crackConfidencePercent',
                            10,
                            99,
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () {
                              if (!_incubatorForm.currentState!.validate()) {
                                return;
                              }
                              _incubatorForm.currentState!.save();
                              if ((incubator!['tempMin'] as num) >=
                                  (incubator!['tempMax'] as num)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Suhu maksimum harus lebih besar dari suhu minimum.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              _send('incubator/control', {
                                for (final key in [
                                  'lampMode',
                                  'tempMin',
                                  'tempMax',
                                  'motorIntervalHours',
                                  'motorDurationSeconds',
                                  'captureIntervalSeconds',
                                  'crackConfidencePercent',
                                ])
                                  key: incubator![key],
                              });
                            },
                      child: const Text('Simpan pengaturan inkubator'),
                    ),
                    const SizedBox(height: 12),
                    if (motorPaused == true || incubator!['motorPaused'] == true)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3D7),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'MOTOR DIJEDA',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF743C00),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              motorPaused == true
                                  ? 'Perangkat mengonfirmasi rotasi motor sedang dijeda.'
                                  : 'Server mengatur motor dijeda (menunggu konfirmasi perangkat).',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF743C00),
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton(
                              onPressed: busy
                                  ? null
                                  : () => _send('incubator/control', {
                                      'motorPaused': false,
                                    }),
                              child: const Text('Lanjutkan motor'),
                            ),
                          ],
                        ),
                      ),
                    SwitchListTile(
                      title: const Text('Pengaturan jeda motor'),
                      subtitle: Text(switch (motorPaused) {
                        true => 'Perangkat mengonfirmasi motor dijeda.',
                        false => 'Perangkat melaporkan jeda tidak aktif.',
                        null => 'Status motor belum dikonfirmasi perangkat.',
                      }),
                      value: incubator!['motorPaused'] == true,
                      onChanged: busy
                          ? null
                          : (value) => _send('incubator/control', {
                              'motorPaused': value,
                            }),
                    ),
                    OutlinedButton(
                      onPressed:
                          busy ||
                              motorPaused != false ||
                              incubator!['motorPaused'] == true
                          ? null
                          : () => _send('incubator/control', {
                              'triggerMotor': true,
                            }),
                      child: const Text('Jalankan motor sekali'),
                    ),
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => _send('incubator/control', {
                              'triggerCapture': true,
                            }),
                      child: const Text('Ambil foto inkubator'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
