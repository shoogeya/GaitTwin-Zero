import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

/// Axis bounds rounded outward to a "nice" tick interval, so tick labels are
/// round numbers and never collide with fl_chart's automatic min/max labels.
class NiceAxis {
  final double min, max, interval;
  const NiceAxis._(this.min, this.max, this.interval);

  factory NiceAxis.of(double lo, double hi, {int ticks = 4}) {
    if (hi <= lo) hi = lo + 1;
    final raw = (hi - lo) / ticks;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step = [1.0, 2.0, 2.5, 5.0, 10.0].map((m) => m * mag).firstWhere((s) => s >= raw);
    return NiceAxis._((lo / step).floor() * step, (hi / step).ceil() * step, step);
  }

  int get digits => interval >= 1 ? 0 : (interval >= 0.1 ? 1 : 2);

  /// Labels only on exact multiples of [interval].
  SideTitles titles(TextStyle? style, {double reservedSize = 44}) => SideTitles(
        showTitles: true,
        reservedSize: reservedSize,
        interval: interval,
        getTitlesWidget: (v, meta) {
          final k = v / interval;
          if ((k - k.roundToDouble()).abs() > 1e-6) return const SizedBox.shrink();
          return SideTitleWidget(meta: meta, child: Text(v.toStringAsFixed(digits), style: style));
        },
      );
}
