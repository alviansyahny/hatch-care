/// DTO mentah dari backend IoT untuk monitoring inkubator (fitur Live).
///
/// Parsing tahan null dan field hilang; konversi ke model domain dilakukan
/// di repository.
library;

/// Satu entri riwayat foto inkubator (dari `history` atau `/incubator/history`).
class IncubatorHistoryEntryDto {
  const IncubatorHistoryEntryDto({
    this.id,
    this.filename,
    this.url,
    this.timestamp,
    this.at,
    this.temperature,
    this.humidity,
    this.lamp,
    this.motor,
    this.sizeKb,
    this.detection,
  });

  /// ID foto dari server, mis. `20261118_225721_l2wt`.
  final String? id;
  final String? filename;
  final String? url;
  final int? timestamp;
  final String? at;
  final double? temperature;
  final double? humidity;
  final bool? lamp;
  final bool? motor;

  /// Ukuran file foto (KB) bila server melaporkannya.
  final int? sizeKb;

  /// Hasil inferensi YOLO untuk foto ini (null untuk data lama).
  final EggDetectionSummaryDto? detection;

  factory IncubatorHistoryEntryDto.fromJson(Object? json) {
    if (json is! Map) return const IncubatorHistoryEntryDto();
    return IncubatorHistoryEntryDto(
      id: _asId(json['id']),
      filename: json['filename'] is String ? json['filename'] as String : null,
      url: json['url'] is String ? json['url'] as String : null,
      timestamp: _asInt(json['timestamp'] ?? json['t']),
      at: json['at'] is String ? json['at'] as String : null,
      temperature: _asDouble(json['temperature'] ?? json['temp']),
      humidity: _asDouble(json['humidity'] ?? json['hum']),
      lamp: json['lamp'] is bool ? json['lamp'] as bool : null,
      motor: json['motor'] is bool ? json['motor'] as bool : null,
      sizeKb: json['size_kb'] is num ? (json['size_kb'] as num).toInt() : null,
      detection: EggDetectionSummaryDto.tryFromJson(json['detection']),
    );
  }

  static String? _asId(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    if (value is num) return value.toString();
    return null;
  }

  static int? _asInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}

/// Ringkasan inferensi YOLO untuk satu foto (`detection`).
class EggDetectionSummaryDto {
  const EggDetectionSummaryDto({
    this.status,
    this.totalEggs,
    this.detections = const [],
    this.photoId,
  });

  /// Status inferensi: `success`, `pending`, atau `failed`.
  final String? status;

  /// Jumlah telur hasil hitung server.
  final int? totalEggs;

  /// Deteksi per telur beserta bounding box dan keyakinan.
  final List<EggDetectionDto> detections;

  /// ID foto yang dianalisis (bila dikirim server).
  final String? photoId;

  bool get hasData =>
      status != null ||
      totalEggs != null ||
      detections.isNotEmpty ||
      photoId != null;

  factory EggDetectionSummaryDto.fromJson(Object? json) {
    if (json is! Map) return const EggDetectionSummaryDto();
    final detections = <EggDetectionDto>[];
    final rawDetections = json['detections'];
    if (rawDetections is List) {
      for (final item in rawDetections) {
        if (item is num) {
          detections.add(EggDetectionDto(confidence: item.toDouble()));
          continue;
        }
        final detection = EggDetectionDto.fromJson(item);
        if (detection.className != null ||
            detection.confidence != null ||
            detection.box != null) {
          detections.add(detection);
        }
      }
    }
    return EggDetectionSummaryDto(
      status: json['status'] is String ? json['status'] as String : null,
      totalEggs: json['total_eggs'] is num
          ? (json['total_eggs'] as num).toInt()
          : null,
      detections: detections,
      photoId: json['photo_id'] is String ? json['photo_id'] as String : null,
    );
  }

  /// Null jika objek `detection` tidak ada di response (data lama).
  static EggDetectionSummaryDto? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final summary = EggDetectionSummaryDto.fromJson(json);
    return summary.hasData ? summary : null;
  }
}

/// Satu deteksi telur dari model YOLO (`detections[]`).
class EggDetectionDto {
  const EggDetectionDto({this.id, this.className, this.confidence, this.box});

  final int? id;
  final String? className;
  final double? confidence;

  /// Koordinat `[x, y, width, height]` dalam piksel citra asli.
  final List<double>? box;

  factory EggDetectionDto.fromJson(Object? json) {
    if (json is! Map) return const EggDetectionDto();
    final rawBox = json['box'];
    List<double>? box;
    if (rawBox is List &&
        rawBox.length == 4 &&
        rawBox.every((value) => value is num)) {
      box = rawBox
          .map((value) => (value as num).toDouble())
          .toList(growable: false);
    }
    return EggDetectionDto(
      id: json['id'] is num ? (json['id'] as num).toInt() : null,
      className: json['class'] is String ? json['class'] as String : null,
      confidence: _asDouble(json['confidence']),
      box: box,
    );
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}

/// Isi response `GET /incubator/latest`.
class IncubatorLatestDto {
  const IncubatorLatestDto({
    this.status,
    required this.online,
    this.imageUrl,
    required this.totalEggs,
    required this.detections,
    this.detectionStatus,
    this.detectionPhotoId,
    this.photoId,
    this.temperature,
    this.humidity,
    this.lamp,
    this.motor,
    this.rssi,
    this.motorPaused,
    this.turnCountdownSec,
    this.lampMode,
    this.controlMotorPaused,
    this.motorDurationSeconds,
    this.motorIntervalHours,
    this.captureIntervalSeconds,
    this.tempMin,
    this.tempMax,
    this.crackConfidencePercent,
    this.lastUpdated,
    this.timestamp,
    this.lastSeenSec,
    this.photoTimestamp,
    this.sensorTimestamp,
    this.photoFresh = false,
    this.captureResult,
    required this.history,
    this.sensorHistory = const [],
  });

  /// Status versi backend terbaru: online / idle / no_data.
  final String? status;

  final bool online;

  /// Foto tray — bisa path relatif ("/incubator/photo/x.jpg"),
  /// URL absolut (http/https), atau data-URI base64.
  final String? imageUrl;

  final int totalEggs;

  /// Deteksi telur terbaru beserta bounding box dari YOLO.
  final List<EggDetectionDto> detections;

  /// Status inferensi YOLO: `success`, `pending`, atau `failed`.
  final String? detectionStatus;

  /// ID foto yang dianalisis YOLO pada `detection` teratas (bila dikirim).
  final String? detectionPhotoId;

  /// ID foto yang sedang ditampilkan, terpisah dari ID hasil deteksi.
  final String? photoId;

  final double? temperature;
  final double? humidity;
  final bool? lamp;
  final bool? motor;
  final int? rssi;
  final bool? motorPaused;
  final int? turnCountdownSec;
  final String? lampMode;
  final bool? controlMotorPaused;
  final int? motorDurationSeconds;
  final int? motorIntervalHours;
  final int? captureIntervalSeconds;
  final double? tempMin;
  final double? tempMax;
  final int? crackConfidencePercent;
  final String? lastUpdated;
  final int? timestamp;
  final int? lastSeenSec;
  final int? photoTimestamp;
  final int? sensorTimestamp;
  final bool photoFresh;
  final Map? captureResult;

  final List<IncubatorHistoryEntryDto> history;
  final List<IncubatorHistoryEntryDto> sensorHistory;

  factory IncubatorLatestDto.fromJson(Object? json) {
    if (json is! Map) {
      return const IncubatorLatestDto(
        online: false,
        totalEggs: 0,
        detections: [],
        history: [],
        sensorHistory: [],
      );
    }
    final detection = EggDetectionSummaryDto.tryFromJson(json['detection']);
    final rawDetections = json['detections'];
    final detections = rawDetections is List
        ? EggDetectionSummaryDto.fromJson({
            'detections': rawDetections,
          }).detections
        : detection?.detections ?? const <EggDetectionDto>[];
    final rawTotalEggs = json['total_eggs'] ?? detection?.totalEggs;
    final history = <IncubatorHistoryEntryDto>[];
    final rawHistory = json['history'];
    if (rawHistory is List) {
      for (final item in rawHistory) {
        history.add(IncubatorHistoryEntryDto.fromJson(item));
      }
    }
    final sensorHistory = <IncubatorHistoryEntryDto>[];
    final rawSensorHistory = json['sensor_history'];
    if (rawSensorHistory is List) {
      for (final item in rawSensorHistory) {
        sensorHistory.add(IncubatorHistoryEntryDto.fromJson(item));
      }
    }
    final control = json['control'] is Map ? json['control'] as Map : const {};
    final minTemp = _asDouble(control['tempMin']);
    final maxTemp = _asDouble(control['tempMax']);
    final hasTempRange =
        minTemp != null &&
        maxTemp != null &&
        minTemp.isFinite &&
        maxTemp.isFinite &&
        minTemp < maxTemp;
    return IncubatorLatestDto(
      status: json['status'] is String ? json['status'] as String : null,
      online: json['online'] == true,
      imageUrl: _imageUrl(json),
      totalEggs: rawTotalEggs is num ? rawTotalEggs.toInt() : detections.length,
      detections: detections,
      detectionStatus: detection?.status,
      detectionPhotoId: detection?.photoId,
      photoId: _asId(json['photo_id']),
      temperature: _asDouble(json['temperature']),
      humidity: _asDouble(json['humidity']),
      lamp: json['lamp'] is bool ? json['lamp'] as bool : null,
      motor: json['motor'] is bool ? json['motor'] as bool : null,
      motorPaused: json['motorPaused'] is bool
          ? json['motorPaused'] as bool
          : null,
      turnCountdownSec: _boundedInt(json['turnCountdownSec'], 0, 86400 * 7),
      lampMode: _lampMode(control['lampMode']),
      controlMotorPaused: control['motorPaused'] is bool
          ? control['motorPaused'] as bool
          : null,
      motorDurationSeconds: _boundedInt(
        control['motorDurationSeconds'],
        1,
        180,
      ),
      motorIntervalHours: _boundedInt(control['motorIntervalHours'], 1, 24),
      captureIntervalSeconds: _boundedInt(
        control['captureIntervalSeconds'],
        15,
        3600,
      ),
      tempMin: hasTempRange ? minTemp : null,
      tempMax: hasTempRange ? maxTemp : null,
      crackConfidencePercent: _boundedInt(
        control['crackConfidencePercent'],
        10,
        99,
      ),
      rssi: json['rssi'] is num ? (json['rssi'] as num).toInt() : null,
      lastUpdated: json['last_updated'] is String
          ? json['last_updated'] as String
          : null,
      timestamp: json['timestamp'] is num
          ? (json['timestamp'] as num).toInt()
          : null,
      lastSeenSec: json['last_seen_sec'] is num
          ? (json['last_seen_sec'] as num).toInt()
          : null,
      photoTimestamp: (json['photo_timestamp'] as num?)?.toInt(),
      sensorTimestamp: (json['sensor_timestamp'] as num?)?.toInt(),
      photoFresh: json['photo_fresh'] == true,
      captureResult: json['capture_result'] is Map
          ? json['capture_result'] as Map
          : null,
      history: history,
      sensorHistory: sensorHistory,
    );
  }

  static String? _imageUrl(Object? json) {
    final image = (json as Map)['image'] ?? json['url'];
    return image is String && image.isNotEmpty ? image : null;
  }

  static String? _asId(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    if (value is num) return value.toString();
    return null;
  }

  static String? _lampMode(Object? raw) {
    if (raw is! String) return null;
    final mode = raw.trim().toLowerCase();
    return mode == 'auto' || mode == 'on' || mode == 'off' ? mode : null;
  }

  static int? _boundedInt(Object? raw, int min, int max) {
    if (raw is! num || !raw.isFinite || raw < min || raw > max) return null;
    final value = raw.toInt();
    return raw == value ? value : null;
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
