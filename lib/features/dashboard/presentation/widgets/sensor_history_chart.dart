import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/constants/app_spacing.dart';
import 'package:hatch_care/features/live/domain/models/incubator_models.dart';

class SensorHistoryChart extends StatelessWidget {
  const SensorHistoryChart({
    super.key,
    required this.serverHistory,
    required this.mqttHistory,
    this.tempMin,
    this.tempMax,
  });

  final List<IncubatorHistoryEntry> serverHistory;
  final List<IncubatorHistoryEntry> mqttHistory;
  final double? tempMin;
  final double? tempMax;

  @override
  Widget build(BuildContext context) {
    final temperatures = _merge((entry) => entry.temperature);
    final humidities = _merge((entry) => entry.humidity);
    final allTimes = {...temperatures.keys, ...humidities.keys};
    final times = allTimes.toList()..sort();
    final end = times.lastOrNull;
    final cutoff = end?.subtract(const Duration(hours: 2));
    final visibleTimes = times.where((t) => !t.isBefore(cutoff!)).toList();
    final start = visibleTimes.firstOrNull;
    final temperatureTarget = tempMin != null && tempMax != null
        ? (tempMin!, tempMax!)
        : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slateBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Riwayat kondisi inkubator', style: _heading),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              const Text('Jendela 2 jam · Waktu lokal', style: _muted),
              if (visibleTimes.isNotEmpty)
                Text('${visibleTimes.length} titik', style: _muted),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _SensorSeries(
            label: 'Suhu',
            unit: '°C',
            color: AppColors.blueAccent,
            step: 0.5,
            points: [
              for (final time in visibleTimes)
                if (temperatures[time] case final value?) (time, value),
            ],
            start: start,
            end: end,
            target: temperatureTarget,
          ),
          const Divider(height: AppSpacing.xxl, color: AppColors.slateBorder),
          _SensorSeries(
            label: 'Kelembapan',
            unit: '%',
            color: const Color(0xFF876009),
            step: 5,
            points: [
              for (final time in visibleTimes)
                if (humidities[time] case final value?) (time, value),
            ],
            start: start,
            end: end,
          ),
          if (visibleTimes.length >= 2) ...[
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Ketuk grafik untuk membaca nilai pada waktu tertentu.',
              style: _muted,
            ),
          ],
        ],
      ),
    );
  }

  // A later humidity sample on the server must not discard temperature MQTT
  // samples that followed the most recent server temperature, or vice versa.
  Map<DateTime, double> _merge(double? Function(IncubatorHistoryEntry) read) {
    final result = <DateTime, double>{};
    DateTime? latestServer;
    for (final entry in serverHistory) {
      final time = entry.capturedAt?.toUtc();
      final value = read(entry);
      if (time == null || value == null || !value.isFinite) continue;
      result[time] = value;
      if (latestServer == null || time.isAfter(latestServer))
        latestServer = time;
    }
    for (final entry in mqttHistory) {
      final time = entry.capturedAt?.toUtc();
      final value = read(entry);
      if (time == null ||
          value == null ||
          !value.isFinite ||
          (latestServer != null && !time.isAfter(latestServer))) {
        continue;
      }
      result[time] = value;
    }
    return result;
  }
}

const _heading = TextStyle(
  color: AppColors.deepNavy,
  fontSize: 16,
  fontWeight: FontWeight.w800,
);
const _muted = TextStyle(
  color: AppColors.textSlateDark,
  fontSize: 12,
  height: 1.3,
);
const _axis = TextStyle(
  color: AppColors.textSlateDark,
  fontSize: 10,
  fontFeatures: [FontFeature.tabularFigures()],
);
const _maxGap = Duration(minutes: 3);

class _SensorSeries extends StatefulWidget {
  const _SensorSeries({
    required this.label,
    required this.unit,
    required this.color,
    required this.step,
    required this.points,
    required this.start,
    required this.end,
    this.target,
  });

  final String label;
  final String unit;
  final Color color;
  final double step;
  final List<(DateTime, double)> points;
  final DateTime? start;
  final DateTime? end;
  final (double, double)? target;

  @override
  State<_SensorSeries> createState() => _SensorSeriesState();
}

class _SensorSeriesState extends State<_SensorSeries> {
  DateTime? _selectedAt;

  int get _precision => widget.unit == '%' ? 0 : 1;
  String _value(double v) => '${v.toStringAsFixed(_precision)}${widget.unit}';
  String _time(DateTime time, {bool seconds = false}) {
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}${seconds ? ':${two(local.second)}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final latest = points.lastOrNull;
    final selected = _selectedAt == null
        ? null
        : points.where((p) => p.$1 == _selectedAt).firstOrNull;
    final reading = selected ?? latest;
    final target = widget.target;
    final extremes = points.isEmpty
        ? null
        : (
            points.map((p) => p.$2).reduce(math.min),
            points.map((p) => p.$2).reduce(math.max),
          );
    final targetStatus = switch ((target, reading)) {
      ((final min, _), (_, final value)) when value < min => 'Di bawah target',
      ((_, final max), (_, final value)) when value > max => 'Di atas target',
      _ => null,
    };
    final readingCaption = reading == null
        ? 'Belum ada pembacaan'
        : '${selected == null ? 'Terakhir' : 'Dipilih'} · ${_time(reading.$1, seconds: true)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${widget.label} (${widget.unit == '%' ? '%RH' : widget.unit})',
              style: _heading.copyWith(color: widget.color, fontSize: 14),
            ),
            if (targetStatus != null)
              Text(
                targetStatus,
                style: _muted.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.badgeMortalitasText,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (reading != null)
              Text(
                _value(reading.$2),
                style: _heading.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            Text(readingCaption, style: _muted),
            if (selected != null)
              IconButton(
                onPressed: () => setState(() => _selectedAt = null),
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'Kembali ke pembacaan terakhir',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
          ],
        ),
        if (extremes != null || target != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              if (extremes != null)
                Text(
                  'Min ${_value(extremes.$1)} · Maks ${_value(extremes.$2)}',
                  style: _muted,
                ),
              if (target != null)
                Text(
                  'Target ${target.$1.toStringAsFixed(1)}–${target.$2.toStringAsFixed(1)} ${widget.unit}',
                  style: _muted,
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (points.length >= 2 && extremes != null)
          _plot(context, points, extremes, selected)
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.infoCardBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              points.isEmpty
                  ? 'Menunggu data sensor.'
                  : 'Menunggu satu pembacaan lagi untuk menggambar tren.',
              style: _muted,
            ),
          ),
      ],
    );
  }

  Widget _plot(
    BuildContext context,
    List<(DateTime, double)> points,
    (double, double) extremes,
    (DateTime, double)? selected,
  ) {
    final start = widget.start!;
    final end = widget.end!;
    double x(DateTime time) => time.difference(start).inMicroseconds / 1000000;
    final span = x(end);
    final (low, high) = extremes;
    final step =
        widget.step * math.max(1, ((high - low) / (3 * widget.step)).ceil());
    final minY = (low / step).floorToDouble() * step - step;
    final maxY = (high / step).ceilToDouble() * step + step;
    final target = widget.target;
    final bandStart = target == null ? null : math.max(minY, target.$1);
    final bandEnd = target == null ? null : math.min(maxY, target.$2);
    final spots = <FlSpot>[];
    final timesByX = <double, DateTime>{};
    final gapDots = <double>{};
    DateTime? previous;
    for (final (time, value) in points) {
      final spotX = x(time);
      if (previous != null && time.difference(previous) > _maxGap) {
        gapDots.add(x(previous));
        gapDots.add(spotX);
        spots.add(FlSpot.nullSpot);
      }
      spots.add(FlSpot(spotX, value));
      timesByX[spotX] = time;
      previous = time;
    }
    final axisWidth = MediaQuery.textScalerOf(context).scale(34) + 6;
    final selectedX = selected == null ? null : x(selected.$1);
    final lastX = x(points.last.$1);
    final color = widget.color;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 310;
        final showSeconds = span < 120;
        return Column(
          children: [
            SizedBox(
              height: 145,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: span,
                  minY: minY,
                  maxY: maxY,
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    bottomTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: axisWidth,
                        interval: step,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            value.toStringAsFixed(_precision),
                            style: _axis,
                          ),
                        ),
                      ),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: const Border(
                      bottom: BorderSide(color: AppColors.slateBorder),
                    ),
                  ),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppColors.slateBorder,
                      strokeWidth: 1,
                      dashArray: [3, 4],
                    ),
                  ),
                  rangeAnnotations:
                      bandStart != null &&
                          bandEnd != null &&
                          bandStart < bandEnd
                      ? RangeAnnotations(
                          horizontalRangeAnnotations: [
                            HorizontalRangeAnnotation(
                              y1: bandStart,
                              y2: bandEnd,
                              color: AppColors.badgeSuccessBg,
                            ),
                          ],
                        )
                      : null,
                  extraLinesData: ExtraLinesData(
                    verticalLines: [
                      if (selectedX != null)
                        VerticalLine(
                          x: selectedX,
                          color: color,
                          strokeWidth: 1,
                          dashArray: [3, 3],
                        ),
                    ],
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      color: color,
                      barWidth: 2.5,
                      isStrokeCapRound: true,
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withValues(alpha: 0.08),
                      ),
                      dotData: FlDotData(
                        show: true,
                        checkToShowDot: (spot, _) =>
                            spot.x == lastX ||
                            spot.x == selectedX ||
                            points.length <= 8 ||
                            gapDots.contains(spot.x),
                        getDotPainter: (spot, _, _, _) {
                          final emphasized =
                              spot.x == lastX || spot.x == selectedX;
                          return FlDotCirclePainter(
                            radius: emphasized ? 4 : 2,
                            color: color,
                            strokeWidth: emphasized ? 1.5 : 0,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                    ),
                  ],
                  lineTouchData: LineTouchData(
                    handleBuiltInTouches: false,
                    touchSpotThreshold: 60,
                    touchCallback: (event, response) {
                      if (event is! FlTapUpEvent) return;
                      final spot = response?.lineBarSpots?.firstOrNull;
                      final time = spot == null ? null : timesByX[spot.x];
                      if (_selectedAt != time)
                        setState(() => _selectedAt = time);
                    },
                  ),
                ),
                duration: Duration.zero,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: EdgeInsets.only(left: axisWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      _time(start, seconds: showSeconds),
                      style: _axis,
                    ),
                  ),
                  if (!compact && !showSeconds)
                    Flexible(
                      child: Text(
                        _time(start.add(end.difference(start) ~/ 2)),
                        style: _axis,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      _time(end, seconds: showSeconds),
                      textAlign: TextAlign.end,
                      style: _axis.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
