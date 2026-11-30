import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:hatch_care/core/config/app_config.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';

class SensorReadings {
  const SensorReadings({
    this.temperature,
    this.humidity,
    this.lamp,
    this.motor,
    this.motorPaused,
    this.lampMode,
    this.turnCountdownSec,
    this.updatedAt,
    this.history = const [],
  });

  final double? temperature;
  final double? humidity;
  final bool? lamp;
  final bool? motor;
  final bool? motorPaused;
  final String? lampMode;
  final int? turnCountdownSec;
  final DateTime? updatedAt;
  final List<IncubatorHistoryEntry> history;

  bool get hasLiveTelemetry =>
      temperature != null ||
      humidity != null ||
      lamp != null ||
      motor != null ||
      updatedAt != null;

  SensorReadings update(String topic, String payload, {DateTime? now}) {
    if (topic == 'incubator/telemetry') {
      return _updateTelemetry(payload, now: now);
    }
    final value = double.tryParse(payload.trim());
    if (value == null || !value.isFinite) return this;
    if (topic == 'incubator/temperature' && value >= -40 && value <= 80) {
      return _withReading(temperature: value, now: now);
    }
    if (topic == 'incubator/humidity' && value >= 0 && value <= 100) {
      return _withReading(humidity: value, now: now);
    }
    return this;
  }

  SensorReadings _updateTelemetry(String payload, {DateTime? now}) {
    Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } catch (_) {
      return this;
    }
    if (decoded is! Map) return this;

    final tempRaw = _asDouble(decoded['temperature'] ?? decoded['temp']);
    final nextTemp = tempRaw != null && tempRaw >= -40 && tempRaw <= 80
        ? tempRaw
        : null;
    final humRaw = _asDouble(decoded['humidity'] ?? decoded['hum']);
    final nextHum = humRaw != null && humRaw >= 0 && humRaw <= 100
        ? humRaw
        : null;
    final rawLamp = decoded['heater'] ?? decoded['lamp'];
    final nextLamp = rawLamp is bool ? rawLamp : null;
    final nextMotor = decoded['motor'] is bool
        ? decoded['motor'] as bool
        : null;
    final nextPaused = decoded['motorPaused'] is bool
        ? decoded['motorPaused'] as bool
        : null;
    final nextLampMode = _lampMode(decoded['lampMode']);
    final nextCountdown = _boundedInt(
      decoded['turnCountdownSec'],
      0,
      86400 * 7,
    );

    final recognized =
        nextTemp != null ||
        nextHum != null ||
        nextLamp != null ||
        nextMotor != null ||
        nextPaused != null ||
        nextLampMode != null ||
        nextCountdown != null;
    if (!recognized) return this;

    return _withReading(
      temperature: nextTemp,
      humidity: nextHum,
      lamp: nextLamp,
      motor: nextMotor,
      motorPaused: nextPaused,
      lampMode: nextLampMode,
      turnCountdownSec: nextCountdown,
      now: now,
    );
  }

  SensorReadings _withReading({
    double? temperature,
    double? humidity,
    bool? lamp,
    bool? motor,
    bool? motorPaused,
    String? lampMode,
    int? turnCountdownSec,
    DateTime? now,
  }) {
    var nextHistory = history;
    if (now != null && (temperature != null || humidity != null)) {
      final cutoff = now.subtract(const Duration(hours: 2));
      final kept = history
          .where((e) => e.capturedAt != null && e.capturedAt!.isAfter(cutoff))
          .toList();
      if (kept.isNotEmpty &&
          now.difference(kept.last.capturedAt!) < const Duration(seconds: 10)) {
        final last = kept.last;
        kept[kept.length - 1] = IncubatorHistoryEntry(
          capturedAt: now,
          temperature: temperature ?? last.temperature,
          humidity: humidity ?? last.humidity,
        );
      } else {
        kept.add(
          IncubatorHistoryEntry(
            capturedAt: now,
            temperature: temperature,
            humidity: humidity,
          ),
        );
      }
      nextHistory = kept;
    }

    return SensorReadings(
      temperature: temperature ?? this.temperature,
      humidity: humidity ?? this.humidity,
      lamp: lamp ?? this.lamp,
      motor: motor ?? this.motor,
      motorPaused: motorPaused ?? this.motorPaused,
      lampMode: lampMode ?? this.lampMode,
      turnCountdownSec: turnCountdownSec ?? this.turnCountdownSec,
      updatedAt: now ?? updatedAt,
      history: nextHistory,
    );
  }

  static double? _asDouble(Object? value) {
    if (value is num && value.isFinite) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null && parsed.isFinite) return parsed;
    }
    return null;
  }

  static int? _boundedInt(Object? raw, int min, int max) {
    if (raw is! num || !raw.isFinite || raw < min || raw > max) return null;
    final value = raw.toInt();
    return raw == value ? value : null;
  }

  static String? _lampMode(Object? raw) {
    if (raw is! String) return null;
    final mode = raw.trim().toLowerCase();
    return mode == 'auto' || mode == 'on' || mode == 'off' ? mode : null;
  }
}

final sensorMqttProvider = StreamProvider.autoDispose<SensorReadings>((ref) {
  final controller = StreamController<SensorReadings>();
  final client = MqttServerClient.withPort(
    'wss://mqtt.walker880.my.id/mqtt',
    'hatchcare-${DateTime.now().microsecondsSinceEpoch}',
    443,
  );
  client.useWebSocket = true;
  client.keepAlivePeriod = 20;
  client.autoReconnect = true;
  client.resubscribeOnAutoReconnect = true;
  var readings = const SensorReadings();
  Timer? retry;
  Timer? staleExpiry;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? subscription;
  var disposed = false;
  var foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  var connecting = false;

  void clear() {
    staleExpiry?.cancel();
    readings = SensorReadings(history: readings.history);
    if (!disposed) controller.add(readings);
  }

  Future<void> connect() async {
    if (disposed ||
        !foreground ||
        connecting ||
        client.connectionStatus?.state == MqttConnectionState.connected) {
      return;
    }
    connecting = true;
    try {
      await client.connect(
        AppConfig.mqttUsername.isEmpty ? null : AppConfig.mqttUsername,
        AppConfig.mqttPassword.isEmpty ? null : AppConfig.mqttPassword,
      );
      if (disposed || !foreground) {
        client.disconnect();
        return;
      }
      if (client.connectionStatus?.state != MqttConnectionState.connected) {
        throw StateError('MQTT tidak terhubung');
      }
      await subscription?.cancel();
      subscription = client.updates?.listen((messages) {
        for (final message in messages) {
          final payload = message.payload as MqttPublishMessage;
          final text = MqttPublishPayload.bytesToStringAsString(
            payload.payload.message,
          );
          final next = readings.update(
            message.topic,
            text,
            now: DateTime.now(),
          );
          if (!identical(next, readings)) {
            readings = next;
            controller.add(readings);
            staleExpiry?.cancel();
            staleExpiry = Timer(const Duration(seconds: 30), clear);
          }
        }
      });
      client.subscribe('incubator/telemetry', MqttQos.atMostOnce);
      client.subscribe('incubator/temperature', MqttQos.atMostOnce);
      client.subscribe('incubator/humidity', MqttQos.atMostOnce);
    } catch (_) {
      client.disconnect();
      clear();
      if (!disposed && foreground) {
        retry?.cancel();
        retry = Timer(const Duration(seconds: 5), connect);
      }
    } finally {
      connecting = false;
    }
  }

  client.onDisconnected = () {
    clear();
  };
  final lifecycle = AppLifecycleListener(
    onStateChange: (state) {
      foreground = state == AppLifecycleState.resumed;
      if (foreground) {
        unawaited(connect());
      } else {
        retry?.cancel();
        client.disconnect();
        clear();
      }
    },
  );
  unawaited(connect());
  ref.onDispose(() {
    disposed = true;
    retry?.cancel();
    staleExpiry?.cancel();
    lifecycle.dispose();
    subscription?.cancel();
    client.disconnect();
    controller.close();
  });
  return controller.stream;
});
