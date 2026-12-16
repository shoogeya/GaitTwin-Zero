import 'package:material_ui/material_ui.dart';

import '../../core/models/metric_value.dart';

String metricClassLabel(MetricClass c) => switch (c) {
  MetricClass.measured => 'Measured',
  MetricClass.estimated => 'Estimated',
  MetricClass.exploratory => 'Exploratory',
  MetricClass.unavailable => 'Unavailable',
};

/// One gait metric: value with unit, its class, and spread or the reason it
/// is unavailable. Unavailable values are shown as "—", never as zero.
class MetricTile extends StatelessWidget {
  final String label;
  final MetricValue metric;
  final int digits;
  const MetricTile({
    super.key,
    required this.label,
    required this.metric,
    this.digits = 2,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final v = metric.value;
    final unit = metric.unit == 'count' ? '' : ' ${metric.unit}';
    final (bg, fg) = switch (metric.metricClass) {
      MetricClass.measured ||
      MetricClass.estimated => (cs.primaryContainer, cs.onPrimaryContainer),
      MetricClass.exploratory => (cs.tertiaryContainer, cs.onTertiaryContainer),
      MetricClass.unavailable => (
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
      ),
    };
    final detail = <String>[
      if (v != null && metric.sd != null && !metric.sd!.isNaN)
        'SD ${metric.sd!.toStringAsFixed(digits)}$unit',
      if (v != null && metric.n != null) 'n = ${metric.n}',
      if (metric.reason != null) metric.reason!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Text(label, style: t.bodyLarge)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  metricClassLabel(metric.metricClass),
                  style: t.labelSmall?.copyWith(color: fg),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  v == null
                      ? '—'
                      : '${v.toStringAsFixed(digits)}$unit',
                  textAlign: TextAlign.end,
                  style: t.titleMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: v == null ? cs.onSurfaceVariant : null,
                  ),
                ),
              ),
            ],
          ),
          if (detail.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                detail,
                style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}
