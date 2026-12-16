import 'dart:math' as math;

import '../../core/models/metric_value.dart';
import '../../core/models/pose_track.dart';
import '../../core/models/session.dart';
import '../../core/utilities/signal.dart';
import 'gait_config.dart';
import 'quality_assessor.dart';

/// Everything the gait engine produces for one pose track.
class GaitAnalysisResult {
  final GaitMetrics metrics;
  final List<GaitEvent> events;
  final QualityReport quality;
  final DetectedView view;

  /// Session-specific notes (e.g. which landmark was used for events).
  final List<String> notes;

  /// Counters useful for debugging and research (stored with the session).
  final Map<String, num> diagnostics;

  const GaitAnalysisResult({
    required this.metrics,
    required this.events,
    required this.quality,
    required this.view,
    required this.notes,
    required this.diagnostics,
  });
}

/// One detected heel-strike candidate that passed all checks.
class _Event {
  final int frame;
  final double t;
  final Side side;
  final double confidence;
  const _Event(this.frame, this.t, this.side, this.confidence);
}

/// Intermediate per-track measurements shared with [QualityAssessor].
class TrackFeatures {
  final int frames;
  final List<double> t;
  final double sampleHz;
  final double durationSeconds;
  final double legLengthPx;
  final double hipWidthRatio;
  final double travelLegLengths;
  final DetectedView view;
  final int leftRightSwaps;
  const TrackFeatures({
    required this.frames,
    required this.t,
    required this.sampleHz,
    required this.durationSeconds,
    required this.legLengthPx,
    required this.hipWidthRatio,
    required this.travelLegLengths,
    required this.view,
    required this.leftRightSwaps,
  });
}

/// Transparent, testable step-timing engine operating on 2D pose landmarks.
///
/// Method (side-on view only):
///  1. Keep landmarks whose visibility/presence pass [GaitConfig] thresholds.
///  2. Convert to pixels, express heel position relative to the pelvis
///     (hip midpoint) along the walking direction, and divide by leg length.
///  3. Interpolate gaps of ≤ N frames; longer gaps split the signal.
///  4. Zero-phase 2nd-order Butterworth low-pass (default 6 Hz).
///  5. Heel strike ≈ local maximum of the relative heel position
///     (coordinate-based method of Zeni et al., 2008), subject to prominence,
///     same-foot separation, edge, interpolation and visibility checks.
///  6. Steps are consecutive opposite-foot heel strikes with no untracked gap
///     between them and a plausible duration; strides are same-foot pairs with
///     exactly one opposite-foot event between them.
///
/// Values that do not meet the evidence thresholds are reported as
/// unavailable with a reason — never as zero.
class GaitAnalyzer {
  final GaitConfig config;
  const GaitAnalyzer([this.config = const GaitConfig()]);

  GaitAnalysisResult analyze(PoseTrack track) {
    final c = config;
    final n = track.length;
    final t = [for (var i = 0; i < n; i++) track.timeSeconds(i)];
    final diag = <String, num>{};
    final notes = <String>[];

    if (n < 3) {
      return _empty(track, 'fewer than 3 analysed frames', diag);
    }
    if (track.detectedCount == 0) {
      return _empty(track, 'no person was detected in any frame', diag);
    }
    final dts = [for (var i = 1; i < n; i++) t[i] - t[i - 1]];
    final fs = 1 / median(dts);
    final duration = t.last - t.first;
    final w = track.meta.width.toDouble();
    final h = track.meta.height.toDouble();

    // --- 1. Confidence-filtered pixel coordinates -------------------------
    bool ok(LandmarkSample s) =>
        !s.isMissing &&
        !s.visibility.isNaN &&
        s.visibility >= c.minVisibility &&
        (s.presence.isNaN || s.presence >= c.minPresence);
    List<double> xs(PoseLandmark lm) => [
          for (var i = 0; i < n; i++)
            ok(track.sample(i, lm)) ? track.sample(i, lm).x * w : double.nan
        ];
    List<double> ys(PoseLandmark lm) => [
          for (var i = 0; i < n; i++)
            ok(track.sample(i, lm)) ? track.sample(i, lm).y * h : double.nan
        ];

    final lhx = xs(PoseLandmark.leftHip), rhx = xs(PoseLandmark.rightHip);
    final lhy = ys(PoseLandmark.leftHip), rhy = ys(PoseLandmark.rightHip);
    final lax = xs(PoseLandmark.leftAnkle), rax = xs(PoseLandmark.rightAnkle);
    final lay = ys(PoseLandmark.leftAnkle), ray = ys(PoseLandmark.rightAnkle);

    // Pelvis: hip midpoint, or the single visible hip (in a side view the two
    // hips nearly overlap, so one hip is an acceptable stand-in).
    double avg2(double a, double b) =>
        a.isNaN ? b : (b.isNaN ? a : (a + b) / 2);
    final pelvisX = [for (var i = 0; i < n; i++) avg2(lhx[i], rhx[i])];

    // --- 2. Body scale ----------------------------------------------------
    final legs = <double>[
      for (var i = 0; i < n; i++) ...[
        if (!lhx[i].isNaN && !lax[i].isNaN)
          math.sqrt(math.pow(lhx[i] - lax[i], 2) + math.pow(lhy[i] - lay[i], 2)),
        if (!rhx[i].isNaN && !rax[i].isNaN)
          math.sqrt(math.pow(rhx[i] - rax[i], 2) + math.pow(rhy[i] - ray[i], 2)),
      ]
    ];
    final leg = median(legs);
    diag['leg_length_px'] = leg.isNaN ? -1 : leg;
    if (leg.isNaN || leg < 1) {
      return _empty(track, 'leg length could not be estimated (hips/ankles not tracked)', diag);
    }

    // --- 3. View classification -------------------------------------------
    final hipWidth = median([
      for (var i = 0; i < n; i++)
        if (!lhx[i].isNaN && !rhx[i].isNaN) (lhx[i] - rhx[i]).abs() / leg
    ]);
    final pelvisValid = [for (var i = 0; i < n; i++) if (!pelvisX[i].isNaN) i];
    final travel = pelvisValid.length < 2
        ? double.nan
        : (pelvisX[pelvisValid.last] - pelvisX[pelvisValid.first]) / leg;
    final direction = travel.isNaN || travel >= 0 ? 1.0 : -1.0;
    final DetectedView view;
    if (hipWidth.isNaN || travel.isNaN) {
      view = DetectedView.unknown;
    } else if (hipWidth < c.sagittalMaxHipWidth && travel.abs() >= c.sagittalMinTravel) {
      view = DetectedView.sagittal;
    } else if (hipWidth >= c.frontalMinHipWidth) {
      view = DetectedView.frontal;
    } else {
      view = DetectedView.unknown;
    }
    diag['hip_width_leg_lengths'] = hipWidth.isNaN ? -1 : hipWidth;
    diag['travel_leg_lengths'] = travel.isNaN ? 0 : travel.abs();

    // --- 4. Left/right swap detection -------------------------------------
    var swaps = 0;
    for (var i = 1; i < n; i++) {
      if ([lax[i], lay[i], rax[i], ray[i], lax[i - 1], lay[i - 1], rax[i - 1], ray[i - 1]]
          .any((v) => v.isNaN)) {
        continue;
      }
      double d(double x1, double y1, double x2, double y2) =>
          math.sqrt(math.pow(x1 - x2, 2) + math.pow(y1 - y2, 2));
      final same = d(lax[i], lay[i], lax[i - 1], lay[i - 1]) +
          d(rax[i], ray[i], rax[i - 1], ray[i - 1]);
      final cross = d(lax[i], lay[i], rax[i - 1], ray[i - 1]) +
          d(rax[i], ray[i], lax[i - 1], lay[i - 1]);
      if (same > 0.3 * leg && cross < 0.5 * same) swaps++;
    }
    diag['lr_swaps'] = swaps;

    final features = TrackFeatures(
      frames: n,
      t: t,
      sampleHz: fs,
      durationSeconds: duration,
      legLengthPx: leg,
      hipWidthRatio: hipWidth,
      travelLegLengths: travel.isNaN ? double.nan : travel.abs(),
      view: view,
      leftRightSwaps: swaps,
    );

    final cutoff = math.min(c.lowPassHz, 0.4 * fs);
    final filter = Biquad.butterworthLowPass(cutoff, fs);
    diag['effective_lowpass_hz'] = cutoff;
    diag['sample_hz'] = fs;

    // --- 5. Heel-strike events (side view only) ---------------------------
    // Events come from the forward-most heel, max(left, right), relative to
    // the pelvis. This signal does not depend on which leg the pose model
    // calls "left", so left/right label swaps cannot create or remove steps.
    // Labels are used only afterwards, to say which side each event belongs to.
    final events = <_Event>[];
    var covered = List<double>.filled(n, double.nan);
    var rejected = 0;
    if (view == DetectedView.sagittal) {
      final lHeel = xs(PoseLandmark.leftHeel), rHeel = xs(PoseLandmark.rightHeel);
      int count(List<double> v) => v.where((e) => !e.isNaN).length;
      final useHeel = math.min(count(lHeel), count(rHeel)) >=
          0.8 * math.min(count(lax), count(rax));
      if (!useHeel) notes.add('Heels poorly tracked; ankles used for event detection.');
      final srcL = useHeel ? lHeel : lax, srcR = useHeel ? rHeel : rax;
      final lmL = useHeel ? PoseLandmark.leftHeel : PoseLandmark.leftAnkle;
      final lmR = useHeel ? PoseLandmark.rightHeel : PoseLandmark.rightAnkle;
      double rel(List<double> src, int i) =>
          (src[i].isNaN || pelvisX[i].isNaN) ? double.nan : direction * (src[i] - pelvisX[i]) / leg;
      final relL = [for (var i = 0; i < n; i++) rel(srcL, i)];
      final relR = [for (var i = 0; i < n; i++) rel(srcR, i)];
      // Both heels must be tracked: if one is missing, the maximum would
      // silently follow the other foot only.
      final front = [
        for (var i = 0; i < n; i++)
          (relL[i].isNaN || relR[i].isNaN) ? double.nan : math.max(relL[i], relR[i])
      ];
      final (filled, nFilled) = fillShortGaps(front, t, c.maxInterpolatedGapFrames);
      diag['interpolated_frames'] = nFilled;
      final interpolated = [for (var i = 0; i < n; i++) front[i].isNaN && !filled[i].isNaN];
      final smooth = smoothSegments(filled, filter);
      covered = smooth;
      final minLen = (c.minSegmentSeconds * fs).ceil();
      for (final seg in validSegments(smooth, minLength: minLen)) {
        for (final p in findPeaks(smooth, t, seg,
            minProminence: c.minPeakProminence, minDistance: c.minStepSeconds)) {
          // Side = whichever labelled heel is forward at the peak.
          var k0 = p.index;
          while (k0 > seg.start && (relL[k0].isNaN || relR[k0].isNaN)) {
            k0--;
          }
          final side = (relL[k0].isNaN || relR[k0].isNaN || relL[k0] >= relR[k0])
              ? Side.left
              : Side.right;
          final lm = side == Side.left ? lmL : lmR;
          final lo = math.max(0, p.index - 2), hi = math.min(n - 1, p.index + 2);
          var visSum = 0.0;
          var nearInterp = false;
          for (var k = lo; k <= hi; k++) {
            final v = track.sample(k, lm).visibility;
            visSum += v.isNaN ? 0 : v;
            if (interpolated[k] && (k - p.index).abs() <= 1) nearInterp = true;
          }
          final conf = visSum / (hi - lo + 1);
          if (conf < c.minVisibility || nearInterp) {
            rejected++;
            continue;
          }
          // Same foot again too soon: keep the first, reject the duplicate.
          final prevSame = events.lastWhere((e) => e.side == side,
              orElse: () => const _Event(-1, double.negativeInfinity, Side.left, 0));
          if (prevSame.frame >= 0 &&
              t[p.index] - prevSame.t < c.minSameFootSeparationSeconds) {
            rejected++;
            continue;
          }
          events.add(_Event(p.index, t[p.index], side, conf));
        }
      }
    }
    diag['rejected_candidates'] = rejected;
    events.sort((a, b) => a.t.compareTo(b.t));

    bool tracked(int a, int b) {
      for (var k = a; k <= b; k++) {
        if (covered[k].isNaN) return false;
      }
      return true;
    }

    // --- 6. Steps and strides ---------------------------------------------
    final candidates = <(double, int)>[]; // (interval, index of ending event)
    var alternationViolations = 0;
    var implausibleSteps = 0;
    for (var k = 0; k + 1 < events.length; k++) {
      final a = events[k], b = events[k + 1];
      if (!tracked(a.frame, b.frame)) continue;
      if (a.side == b.side) {
        alternationViolations++;
        continue;
      }
      final dt = b.t - a.t;
      if (dt < c.minStepSeconds || dt > c.maxStepSeconds) {
        implausibleSteps++;
        continue;
      }
      candidates.add((dt, k + 1));
    }
    // Robustness: an interval far from the typical step (e.g. a missed event
    // doubling it) is excluded rather than averaged in.
    final typical = median([for (final cnd in candidates) cnd.$1]);
    final steps = <double>[];
    final stepEndingAt = <int, double>{}; // event index -> accepted step interval
    for (final (dt, end) in candidates) {
      if (candidates.length >= 3 && (dt < 0.6 * typical || dt > 1.6 * typical)) {
        implausibleSteps++;
        continue;
      }
      steps.add(dt);
      stepEndingAt[end] = dt;
    }
    final strides = <Side, List<double>>{Side.left: [], Side.right: []};
    for (final side in Side.values) {
      final idx = [for (var k = 0; k < events.length; k++) if (events[k].side == side) k];
      for (var j = 0; j + 1 < idx.length; j++) {
        final a = events[idx[j]], b = events[idx[j + 1]];
        final between = idx[j + 1] - idx[j] - 1; // opposite-side events between
        final dt = b.t - a.t;
        if (between == 1 &&
            tracked(a.frame, b.frame) &&
            dt >= c.minStrideSeconds &&
            dt <= c.maxStrideSeconds) {
          strides[side]!.add(dt);
        }
      }
    }
    diag['step_intervals'] = steps.length;
    diag['alternation_violations'] = alternationViolations;
    diag['implausible_steps'] = implausibleSteps;
    diag['left_strides'] = strides[Side.left]!.length;
    diag['right_strides'] = strides[Side.right]!.length;

    // --- 8. Metrics -------------------------------------------------------
    const notSide = 'step events require a side-on (sagittal) view';
    final viewReason = view == DetectedView.frontal
        ? '$notSide; walking towards/away from the camera was detected'
        : '$notSide; the camera view could not be classified as side-on';

    MetricValue stepCount;
    if (view != DetectedView.sagittal) {
      stepCount = MetricValue.unavailable('count', viewReason);
    } else {
      stepCount = MetricValue(
          value: events.length.toDouble(),
          unit: 'count',
          metricClass: MetricClass.estimated,
          n: events.length);
    }

    MetricValue cadence, stepInterval;
    if (view != DetectedView.sagittal) {
      cadence = MetricValue.unavailable('steps/min', viewReason);
      stepInterval = MetricValue.unavailable('s', viewReason);
    } else if (steps.length < c.minStepIntervals) {
      final r = 'only ${steps.length} valid step interval(s); at least ${c.minStepIntervals} required';
      cadence = MetricValue.unavailable('steps/min', r);
      stepInterval = MetricValue.unavailable('s', r);
    } else {
      final m = mean(steps);
      cadence = MetricValue(
        value: 60 / m,
        unit: 'steps/min',
        metricClass: MetricClass.estimated,
        n: steps.length,
        sd: sampleSd([for (final s in steps) 60 / s]),
      );
      stepInterval = MetricValue(
          value: m,
          unit: 's',
          metricClass: MetricClass.estimated,
          n: steps.length,
          sd: sampleSd(steps));
    }

    MetricValue stride;
    final ls = strides[Side.left]!, rs = strides[Side.right]!;
    if (view != DetectedView.sagittal) {
      stride = MetricValue.unavailable('s', viewReason);
    } else if (ls.length < c.minStridesPerSide || rs.length < c.minStridesPerSide) {
      stride = MetricValue.unavailable('s',
          'fewer than ${c.minStridesPerSide} valid strides per side (left ${ls.length}, right ${rs.length})');
    } else {
      final all = [...ls, ...rs];
      stride = MetricValue(
          value: mean(all),
          unit: 's',
          metricClass: MetricClass.estimated,
          n: all.length,
          sd: sampleSd(all));
    }

    final metrics = GaitMetrics(
      detectedSteps: stepCount,
      cadenceStepsPerMinute: cadence,
      meanStepIntervalSeconds: stepInterval,
      meanStrideIntervalSeconds: stride,
    );

    if (view == DetectedView.sagittal) {
      notes.add('Heel strikes estimated as maxima of heel position relative to the '
          'pelvis along the walking direction (coordinate-based method after Zeni et al., 2008). '
          'These are 2D video estimates, not measured ground contacts.');
    }

    final quality = QualityAssessor(c).assess(
      track: track,
      features: features,
      metrics: metrics,
      validStepIntervals: steps.length,
      alternationViolations: alternationViolations,
    );

    return GaitAnalysisResult(
      metrics: metrics,
      events: [
        for (var k = 0; k < events.length; k++)
          GaitEvent(
              t: events[k].t,
              side: events[k].side,
              type: GaitEventType.heelStrike,
              confidence: events[k].confidence,
              stepIntervalSeconds: stepEndingAt[k])
      ],
      quality: quality,
      view: view,
      notes: notes,
      diagnostics: diag,
    );
  }

  GaitAnalysisResult _empty(PoseTrack track, String reason, Map<String, num> diag) =>
      GaitAnalysisResult(
        metrics: GaitMetrics.allUnavailable(reason),
        events: const [],
        quality: QualityAssessor(config).assessInsufficient(track, reason),
        view: DetectedView.unknown,
        notes: const [],
        diagnostics: diag,
      );
}
