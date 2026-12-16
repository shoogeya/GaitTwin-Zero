import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/metric_value.dart';
import 'package:gaittwin_zero/core/models/pose_track.dart';
import 'package:gaittwin_zero/core/models/session.dart';
import 'package:gaittwin_zero/features/gait_analysis/gait_analyzer.dart';

import 'support/synthetic_gait.dart';

const analyzer = GaitAnalyzer();

/// Asserts every detected heel strike lies within [tol] s of a true one.
void expectEventsMatchTruth(GaitAnalysisResult r, SyntheticGait g, {double tol = 0.04}) {
  for (final e in r.events) {
    final truth = g.trueHeelStrikes(e.side == Side.left);
    final nearest = truth.map((x) => (x - e.t).abs()).reduce((a, b) => a < b ? a : b);
    expect(nearest, lessThan(tol), reason: '${e.side.name} event at ${e.t}');
  }
}

void main() {
  group('clean side-on walking', () {
    final g = SyntheticGait(strideSeconds: 1.1);
    final r = analyzer.analyze(g.build());

    test('classifies the view as side-on', () {
      expect(r.view, DetectedView.sagittal);
    });

    test('detects heel strikes at the true times', () {
      // Interior strikes only: the first/last cycle can be lost at segment edges.
      final expected = g.trueHeelStrikes(true).length + g.trueHeelStrikes(false).length;
      expect(r.events.length, inInclusiveRange(expected - 2, expected));
      expectEventsMatchTruth(r, g);
    });

    test('cadence = 60 / mean step interval', () {
      final m = r.metrics;
      expect(m.meanStepIntervalSeconds.value, closeTo(0.55, 0.01));
      expect(m.cadenceStepsPerMinute.value, closeTo(60 / 0.55, 1.0));
      expect(m.cadenceStepsPerMinute.metricClass, MetricClass.estimated);
      expect(m.cadenceStepsPerMinute.n, greaterThanOrEqualTo(14));
    });

    test('stride interval from same-foot events', () {
      expect(r.metrics.meanStrideIntervalSeconds.value, closeTo(1.1, 0.01));
    });

    test('quality is good with no warnings', () {
      expect(r.quality.qualityStatus, QualityStatus.good, reason: r.quality.qualityReasons.join('; '));
      expect(r.quality.successfulFrameRatio, 1.0);
      expect(r.quality.leftRightSwapCount, 0);
      expect(r.quality.lightingWarning, isFalse);
      expect(r.quality.cameraStabilityWarning, isFalse);
    });
  });

  test('walking right-to-left gives the same timing', () {
    final g = SyntheticGait(direction: -1);
    final r = analyzer.analyze(g.build());
    expect(r.view, DetectedView.sagittal);
    expect(r.metrics.meanStepIntervalSeconds.value, closeTo(0.55, 0.01));
    expectEventsMatchTruth(r, g);
  });

  test('different cadences are recovered', () {
    for (final stride in [0.9, 1.3, 1.7]) {
      final r = analyzer.analyze(SyntheticGait(strideSeconds: stride, durationSeconds: 12).build());
      expect(r.metrics.cadenceStepsPerMinute.value, closeTo(120 / stride, 120 / stride * 0.015),
          reason: 'stride $stride s');
    }
  });

  test('landmark noise is tolerated after smoothing', () {
    final g = SyntheticGait(noiseSd: 0.004, seed: 7);
    final r = analyzer.analyze(g.build());
    expect(r.metrics.cadenceStepsPerMinute.value, closeTo(60 / 0.55, 60 / 0.55 * 0.02));
    expectEventsMatchTruth(r, g, tol: 0.07);
  });

  test('variable frame timing uses real timestamps', () {
    final g = SyntheticGait(timestampJitterMs: 6, seed: 3);
    final r = analyzer.analyze(g.build());
    expect(r.metrics.meanStepIntervalSeconds.value, closeTo(0.55, 0.012));
  });

  test('asymmetric step timing still gives correct cadence and stride', () {
    final g = SyntheticGait(strideSeconds: 1.2, leftToRightStep: 0.5, durationSeconds: 12);
    final r = analyzer.analyze(g.build());
    // Cadence = 60 / mean step interval; with unequal step types the mean
    // depends on how many of each were captured, so allow ~1.5%.
    expect(r.metrics.cadenceStepsPerMinute.value, closeTo(100, 1.5));
    expect(r.metrics.meanStrideIntervalSeconds.value, closeTo(1.2, 0.015));
  });

  group('missing landmarks', () {
    test('a long detection gap splits segments; no step spans it', () {
      final g = SyntheticGait(undetectedWindows: [(4.0, 5.6)], durationSeconds: 12);
      final r = analyzer.analyze(g.build());
      // A step spanning the gap would be ~1.1–1.65 s and inflate the mean.
      expect(r.metrics.meanStepIntervalSeconds.value, closeTo(0.55, 0.01));
      expect(r.events.every((e) => e.t < 4.0 || e.t >= 5.6), isTrue);
      expect(r.quality.successfulFrameRatio, lessThan(1));
      expect(r.quality.qualityReasons.join(), contains('of frames'));
    });

    test('mostly undetected video is insufficient data, not zeros', () {
      final g = SyntheticGait(undetectedWindows: [(0, 3), (3.5, 6.5), (7, 10)]);
      final r = analyzer.analyze(g.build());
      expect(r.quality.qualityStatus, QualityStatus.insufficientData);
      expect(r.metrics.cadenceStepsPerMinute.value, isNull);
      expect(r.metrics.cadenceStepsPerMinute.metricClass, MetricClass.unavailable);
      expect(r.metrics.cadenceStepsPerMinute.reason, isNotEmpty);
    });

    test('a track with no detections at all is handled', () {
      final g = SyntheticGait(undetectedWindows: [(0, 100)], durationSeconds: 3);
      final r = analyzer.analyze(g.build());
      expect(r.view, DetectedView.unknown);
      expect(r.events, isEmpty);
      expect(r.quality.qualityStatus, QualityStatus.insufficientData);
      expect(r.metrics.detectedSteps.value, isNull);
      expect(r.metrics.cadenceStepsPerMinute.reason, 'no person was detected in any frame');
    });
  });

  group('low-confidence landmarks', () {
    test('a heel strike hidden by a short visibility dip is not bridged', () {
      final g = SyntheticGait();
      final hidden = g.trueHeelStrikes(false)[4]; // one right heel strike
      final r = analyzer.analyze(
          SyntheticGait(rightDimWindows: [(hidden - 0.05, hidden + 0.05)]).build());
      expect(r.events.any((e) => (e.t - hidden).abs() < 0.1), isFalse);
      // The L→L interval around the missing event must not be counted as a step.
      expect(r.metrics.meanStepIntervalSeconds.value, closeTo(0.55, 0.01));
    });

    test('a poorly visible far leg yields no steps and no cadence', () {
      final g = SyntheticGait(farVisibility: 0.3);
      final r = analyzer.analyze(g.build());
      expect(r.events.where((e) => e.side == Side.right), isEmpty);
      expect(r.metrics.cadenceStepsPerMinute.metricClass, MetricClass.unavailable);
      expect(r.quality.occlusionWarning, isTrue);
      expect(r.quality.qualityStatus, QualityStatus.insufficientData);
    });

    test('moderately low visibility is flagged but still measured', () {
      final g = SyntheticGait(farVisibility: 0.6);
      final r = analyzer.analyze(g.build());
      expect(r.metrics.cadenceStepsPerMinute.value, closeTo(60 / 0.55, 1.5));
      expect(r.quality.occlusionWarning, isTrue);
      expect(r.quality.qualityStatus, isNot(QualityStatus.good));
    });
  });

  group('insufficient data', () {
    test('a 2-second clip does not report cadence', () {
      final r = analyzer.analyze(SyntheticGait(durationSeconds: 2).build());
      expect(r.metrics.cadenceStepsPerMinute.value, isNull);
      expect(r.metrics.cadenceStepsPerMinute.reason, contains('valid step interval'));
      expect(r.quality.durationWarning, isTrue);
      expect(r.quality.insufficientStepsWarning, isTrue);
      expect(r.quality.qualityStatus, QualityStatus.insufficientData);
    });

    test('fewer than 3 frames', () {
      final r = analyzer.analyze(SyntheticGait(durationSeconds: 0.05).build());
      expect(r.quality.qualityStatus, QualityStatus.insufficientData);
      expect(r.events, isEmpty);
    });
  });

  test('frontal view: no step events and every metric unavailable', () {
    final g = SyntheticGait(sideView: false, strideSeconds: 1.1);
    final r = analyzer.analyze(g.build());
    expect(r.view, DetectedView.frontal);
    expect(r.events, isEmpty);
    for (final m in [
      r.metrics.detectedSteps,
      r.metrics.cadenceStepsPerMinute,
      r.metrics.meanStrideIntervalSeconds,
    ]) {
      expect(m.value, isNull);
      expect(m.reason, contains('side-on'));
    }
    expect(r.quality.qualityStatus, QualityStatus.insufficientData);
  });

  test('left/right label swaps are counted and create no spurious steps', () {
    final g = SyntheticGait(swappedWindows: [(4.0, 5.0)], durationSeconds: 12);
    final r = analyzer.analyze(g.build());
    expect(r.quality.leftRightSwapCount, greaterThanOrEqualTo(1));
    expect(r.metrics.cadenceStepsPerMinute.value, closeTo(60 / 0.55, 60 / 0.55 * 0.02));
    expect(r.quality.qualityStatus, isNot(QualityStatus.good));
  });

  test('dark video triggers the lighting warning', () {
    final t = SyntheticGait().build();
    final dark = PoseTrack(
      meta: t.meta,
      timestampsMs: t.timestampsMs,
      detected: t.detected,
      landmarks: t.landmarks,
      luma: Float32List.fromList(List.filled(t.length, 0.08)),
      backgroundMotion: t.backgroundMotion,
    );
    final r = analyzer.analyze(dark);
    expect(r.quality.lightingWarning, isTrue);
    expect(r.quality.qualityStatus, QualityStatus.fair);
  });

  test('moving background triggers the camera-stability warning', () {
    final t = SyntheticGait().build();
    final shaky = PoseTrack(
      meta: t.meta,
      timestampsMs: t.timestampsMs,
      detected: t.detected,
      landmarks: t.landmarks,
      luma: t.luma,
      backgroundMotion: Float32List.fromList(List.filled(t.length, 0.08)),
    );
    final r = analyzer.analyze(shaky);
    expect(r.quality.cameraStabilityWarning, isTrue);
    expect(r.quality.qualityStatus, QualityStatus.poor);
  });

  test('results are deterministic', () {
    final t = SyntheticGait(noiseSd: 0.003).build();
    final a = analyzer.analyze(t), b = analyzer.analyze(t);
    expect(a.metrics.toJson(), b.metrics.toJson());
    expect(a.events.map((e) => e.t), b.events.map((e) => e.t));
  });
}
