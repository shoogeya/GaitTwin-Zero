import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/session.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/chart_axis.dart';

/// Measured data only: each dot is one accepted step, plotted at the time of
/// the heel strike that ended it, against its duration. Heel strikes whose
/// preceding interval was rejected are drawn as ticks on the time axis so the
/// reader can see where events exist but no step was counted.
class StepIntervalChart extends StatelessWidget {
  final Session session;
  const StepIntervalChart({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final events = session.events;
    final steps = events.where((e) => e.stepIntervalSeconds != null).toList();
    if (steps.length < 2) return const SizedBox.shrink();
    final duration =
        session.recording.videoDurationSeconds ??
        (events.isEmpty ? 1.0 : events.last.t + 0.5);
    final ys = steps.map((e) => e.stepIntervalSeconds!).toList();
    final yAxis = NiceAxis.of(
      0,
      (ys.reduce((a, b) => a > b ? a : b) * 1.15).clamp(0.6, 2.5),
    );
    final yMax = yAxis.max;
    final xAxis = NiceAxis.of(0, duration, ticks: 5);
    final mean = session.gaitMetrics.meanStepIntervalSeconds.value;
    Color side(Side s) =>
        s == Side.left ? AppTheme.leftSide : AppTheme.rightSide;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Step durations over the clip', style: t.titleSmall),
        const SizedBox(height: 2),
        Text(
          'Each dot is one counted step, coloured by the foot that landed. '
          'Ticks at the bottom are heel strikes whose preceding interval was not counted.',
          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 200,
          child: ScatterChart(
            ScatterChartData(
              minX: 0,
              maxX: xAxis.max,
              minY: 0,
              maxY: yMax,
              scatterSpots: [
                for (final e in steps)
                  ScatterSpot(
                    e.t,
                    e.stepIntervalSeconds!,
                    dotPainter: FlDotCirclePainter(
                      radius: 5,
                      color: side(e.side),
                    ),
                  ),
                for (final e in events.where(
                  (e) => e.stepIntervalSeconds == null,
                ))
                  ScatterSpot(
                    e.t,
                    yMax * 0.02,
                    dotPainter: FlDotSquarePainter(
                      size: 6,
                      color: side(e.side).withValues(alpha: 0.5),
                      strokeWidth: 0,
                    ),
                  ),
              ],
              scatterTouchData: ScatterTouchData(enabled: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: yAxis.interval,
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  axisNameWidget: Text('time in clip (s)', style: t.labelSmall),
                  sideTitles: xAxis.titles(t.labelSmall, reservedSize: 24),
                ),
                leftTitles: AxisTitles(
                  axisNameWidget: Text(
                    'step duration (s)',
                    style: t.labelSmall,
                  ),
                  sideTitles: yAxis.titles(t.labelSmall),
                ),
              ),
            ),
          ),
        ),
        if (mean != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Mean of counted steps: ${mean.toStringAsFixed(3)} s',
              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            _legend(context, AppTheme.leftSide, 'Left foot landed'),
            _legend(context, AppTheme.rightSide, 'Right foot landed'),
          ],
        ),
      ],
    );
  }

  Widget _legend(BuildContext context, Color c, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
