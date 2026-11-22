import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';

class SensorReadings {
  const SensorReadings({
    this.temperature,
    this.humidity,
    this.history = const [],
  });

  final double? temperature;
  final double? humidity;
  final List<IncubatorHistoryEntry> history;

  SensorReadings update(String topic, String payload) {
    final value = double.tryParse(payload.trim());
    if (value == null || !value.isFinite) return this;
    if (topic == 'incubator/temperature' && value >= -40 && value <= 80) {
      return SensorReadings(
        temperature: value,
        humidity: humidity,
        history: history,
      );
    }
    if (topic == 'incubator/humidity' && value >= 0 && value <= 100) {
      return SensorReadings(
        temperature: temperature,
        humidity: value,
        history: history,
      );
    }
    return this;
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
  Timer? temperatureExpiry;
  Timer? humidityExpiry;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? subscription;
  var disposed = false;
  var foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  var connecting = false;

  void clear() {
    temperatureExpiry?.cancel();
    humidityExpiry?.cancel();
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
      await client.connect();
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
          final next = readings.update(message.topic, text);
          if (!identical(next, readings)) {
            final now = DateTime.now();
            final history = readings.history
                .where(
                  (entry) => entry.capturedAt!.isAfter(
                    now.subtract(const Duration(hours: 1)),
                  ),
                )
                .toList();
            final isTemperature = message.topic == 'incubator/temperature';
            final previous = history.where(
              (entry) => isTemperature
                  ? entry.temperature != null
                  : entry.humidity != null,
            );
            if (previous.isEmpty ||
                now.difference(previous.last.capturedAt!) >=
                    const Duration(seconds: 10)) {
              history.add(
                IncubatorHistoryEntry(
                  capturedAt: now,
                  temperature: isTemperature ? next.temperature : null,
                  humidity: isTemperature ? null : next.humidity,
                ),
              );
            }
            readings = SensorReadings(
              temperature: next.temperature,
              humidity: next.humidity,
              history: history,
            );
            controller.add(readings);
            if (message.topic == 'incubator/temperature') {
              temperatureExpiry?.cancel();
              temperatureExpiry = Timer(const Duration(seconds: 10), () {
                readings = SensorReadings(
                  humidity: readings.humidity,
                  history: readings.history,
                );
                if (!disposed) controller.add(readings);
              });
            } else {
              humidityExpiry?.cancel();
              humidityExpiry = Timer(const Duration(seconds: 10), () {
                readings = SensorReadings(
                  temperature: readings.temperature,
                  history: readings.history,
                );
                if (!disposed) controller.add(readings);
              });
            }
          }
        }
      });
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
    temperatureExpiry?.cancel();
    humidityExpiry?.cancel();
    lifecycle.dispose();
    subscription?.cancel();
    client.disconnect();
    controller.close();
  });
  return controller.stream;
});
