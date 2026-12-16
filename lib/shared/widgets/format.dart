import 'package:intl/intl.dart';

import '../../core/models/session.dart';
import '../../core/services/pose_estimator.dart';

final _dateFmt = DateFormat('d MMM y · HH:mm');
String formatDate(DateTime d) => _dateFmt.format(d.toLocal());

String formatSeconds(double? s, {int digits = 1}) =>
    s == null ? '—' : '${s.toStringAsFixed(digits)} s';

String processingLabel(ProcessingStatus s) => switch (s) {
      ProcessingStatus.notProcessed => 'Not analysed yet',
      ProcessingStatus.completed => 'Analysed',
      ProcessingStatus.cancelled => 'Analysis cancelled',
      ProcessingStatus.failed => 'Analysis failed',
    };

String qualityLabel(QualityStatus q) => switch (q) {
      QualityStatus.good => 'Good data quality',
      QualityStatus.fair => 'Fair data quality',
      QualityStatus.poor => 'Poor data quality',
      QualityStatus.insufficientData => 'Insufficient data',
    };

/// Human-readable model name for a stored wire name; unknown names shown as-is.
String modelLabel(String? wire) {
  if (wire == null) return 'unknown';
  for (final m in PoseModel.values) {
    if (m.wireName == wire) return m.label;
  }
  return wire;
}
