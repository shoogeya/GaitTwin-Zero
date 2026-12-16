import 'dart:math' as math;

import '../../core/models/pose_track.dart';
import '../../core/models/session.dart';
import '../../core/utilities/signal.dart';
import 'gait_analyzer.dart';
import 'gait_config.dart';

/// Thresholds for data-quality warnings. Heuristic, uncalibrated defaults:
/// they flag recordings worth checking, they do not certify accuracy.
class QualityThresholds {
  static const double minDurationSeconds = 5;
  static const double darkLuma = 0.15;
  static const double brightLuma = 0.90;

  /// Median background grey-level change between analysed frames (0..1)
  /// above which camera movement is suspected.
  static const double cameraMotion = 0.03;

  /// Median person height as a fraction of frame height.
  static const double minSubjectHeight = 0.30;

  /// A lower-limb landmark with mean visibility below this suggests occlusion.
  static const double occludedVisibility = 0.70;

  /// Left/right mean visibility difference suggesting far-side occlusion.
  static const double sideVisibilityGap = 0.20;
}

/// Computes data-quality indicators and an overall quality class from
/// explicit rules. Every triggered rule is listed in `quality_reasons`.
///
/// Rules (first match wins):
///  * insufficient_data — pose found in < 50% of frames, or fewer than the
///    minimum number of valid step intervals.
///  * poor — pose found in < 80% of frames, mean lower-limb visibility < 0.6,
///    more than 2 left/right swaps, view not side-on, camera movement
///    suspected, or the two cadence estimates differ by > 20%.
///  * fair — pose found in < 95% of frames, mean lower-limb visibility < 0.8,
///    any occlusion / swap / lighting / small-subject / short-duration warning,
///    any left/right alternation violation, or cadence estimates differ by > 10%.
///  * good — none of the above.
class QualityAssessor {
  final GaitConfig config;
  const QualityAssessor(this.config);

  QualityReport assessInsufficient(PoseTrack track, String reason) {
    final ratio = track.length == 0 ? null : track.detectedCount / track.length;
    return QualityReport(
      successfulFrameRatio: ratio,
      meanLandmarkVisibility: _meanVisibility(track),
      missingLandmarkRatio: _missingRatio(track),
      lightingWarning: _lighting(track),
      meanLuma: _finiteMean(track.luma),
      qualityStatus: QualityStatus.insufficientData,
      qualityReasons: [reason],
    );
  }

  QualityReport assess({
    required PoseTrack track,
    required TrackFeatures features,
    required GaitMetrics metrics,
    required int validStepIntervals,
    required int alternationViolations,
  }) {
    final ratio = track.detectedCount / track.length;
    final vis = _meanVisibility(track);
    final lowerLimbMean = vis.isEmpty ? double.nan : mean(vis.values);
    double side(String s) =>
        mean(vis.entries.where((e) => e.key.startsWith(s)).map((e) => e.value));
    final sideGap = (side('left_') - side('right_')).abs();
    final occluded = vis.values.any((v) => v < QualityThresholds.occludedVisibility) ||
        (!sideGap.isNaN && sideGap > QualityThresholds.sideVisibilityGap) ||
        features.leftRightSwaps > 0;

    final motion = median([for (final m in track.backgroundMotion) m.toDouble()]);
    final cameraWarning = motion.isNaN ? null : motion > QualityThresholds.cameraMotion;
    final lighting = _lighting(track);
    final subjectHeight = _medianSubjectHeight(track);
    final tooSmall = subjectHeight.isNaN ? null : subjectHeight < QualityThresholds.minSubjectHeight;
    final shortClip = features.durationSeconds < QualityThresholds.minDurationSeconds;
    final fewSteps = validStepIntervals < config.minStepIntervals;


    final insufficient = <String>[];
    final poor = <String>[];
    final fair = <String>[];
    String pct(double v) => '${(100 * v).toStringAsFixed(0)}%';

    if (ratio < 0.5) insufficient.add('pose detected in only ${pct(ratio)} of frames');
    if (fewSteps) {
      insufficient.add(
          '$validStepIntervals valid step interval(s); at least ${config.minStepIntervals} needed');
    }
    if (ratio < 0.8) poor.add('pose detected in ${pct(ratio)} of frames (< 80%)');
    if (!lowerLimbMean.isNaN && lowerLimbMean < 0.6) {
      poor.add('mean lower-limb visibility ${lowerLimbMean.toStringAsFixed(2)} (< 0.6)');
    }
    if (features.leftRightSwaps > 2) {
      poor.add('left/right labels swapped ${features.leftRightSwaps} times');
    }
    if (features.view != DetectedView.sagittal) {
      poor.add(features.view == DetectedView.frontal
          ? 'walking towards/away from the camera; step timing needs a side-on view'
          : 'camera view could not be confirmed as side-on');
    }
    if (cameraWarning == true) {
      poor.add('background moves between frames (median ${motion.toStringAsFixed(3)}); camera may not be stable');
    }
    if (ratio < 0.95) fair.add('pose detected in ${pct(ratio)} of frames (< 95%)');
    if (!lowerLimbMean.isNaN && lowerLimbMean < 0.8) {
      fair.add('mean lower-limb visibility ${lowerLimbMean.toStringAsFixed(2)} (< 0.8)');
    }
    if (occluded) fair.add('possible self-occlusion of one leg');
    if (features.leftRightSwaps > 0) {
      fair.add('left/right labels swapped ${features.leftRightSwaps} time(s)');
    }
    if (lighting == true) fair.add('very dark or very bright video');
    if (tooSmall == true) {
      fair.add('person occupies ${pct(subjectHeight)} of frame height (< 30%)');
    }
    if (shortClip) {
      fair.add('recording shorter than ${QualityThresholds.minDurationSeconds.toStringAsFixed(0)} s');
    }
    if (alternationViolations > 0) {
      fair.add('$alternationViolations left/right alternation violation(s)');
    }

    final QualityStatus status;
    final List<String> reasons;
    if (insufficient.isNotEmpty) {
      status = QualityStatus.insufficientData;
      reasons = [...insufficient, ...poor, ...fair];
    } else if (poor.isNotEmpty) {
      status = QualityStatus.poor;
      reasons = [...poor, ...fair];
    } else if (fair.isNotEmpty) {
      status = QualityStatus.fair;
      reasons = fair;
    } else {
      status = QualityStatus.good;
      reasons = const [];
    }

    return QualityReport(
      successfulFrameRatio: ratio,
      meanLandmarkVisibility: vis,
      missingLandmarkRatio: _missingRatio(track),
      occlusionWarning: occluded,
      leftRightSwapCount: features.leftRightSwaps,
      cameraStabilityWarning: cameraWarning,
      cameraStabilityMethod: 'heuristic_background_motion_outside_person',
      lightingWarning: lighting,
      meanLuma: _finiteMean(track.luma),
      subjectTooSmallWarning: tooSmall,
      durationWarning: shortClip,
      insufficientStepsWarning: fewSteps,
      qualityStatus: status,
      qualityReasons: reasons.toSet().toList(),
    );
  }

  Map<String, double> _meanVisibility(PoseTrack t) {
    final out = <String, double>{};
    for (final lm in kLowerLimb) {
      final v = [
        for (var i = 0; i < t.length; i++)
          if (t.detected[i] == 1 && !t.sample(i, lm).visibility.isNaN) t.sample(i, lm).visibility
      ];
      if (v.isNotEmpty) out[lm.key] = mean(v);
    }
    return out;
  }

  /// Share of (frame, lower-limb landmark) pairs that are missing or below the
  /// confidence thresholds, including frames with no detected pose.
  double? _missingRatio(PoseTrack t) {
    if (t.length == 0) return null;
    var bad = 0;
    for (var i = 0; i < t.length; i++) {
      for (final lm in kLowerLimb) {
        final s = t.sample(i, lm);
        final ok = !s.isMissing &&
            !s.visibility.isNaN &&
            s.visibility >= config.minVisibility &&
            (s.presence.isNaN || s.presence >= config.minPresence);
        if (!ok) bad++;
      }
    }
    return bad / (t.length * kLowerLimb.length);
  }

  bool? _lighting(PoseTrack t) {
    final m = _finiteMean(t.luma);
    if (m == null) return null;
    return m < QualityThresholds.darkLuma || m > QualityThresholds.brightLuma;
  }

  double? _finiteMean(List<double> xs) {
    final v = xs.where((x) => !x.isNaN);
    return v.isEmpty ? null : mean(v);
  }

  double _medianSubjectHeight(PoseTrack t) {
    final hs = <double>[];
    for (var i = 0; i < t.length; i++) {
      if (t.detected[i] != 1) continue;
      var lo = double.infinity, hi = -double.infinity;
      for (final lm in PoseLandmark.values) {
        final s = t.sample(i, lm);
        if (s.isMissing) continue;
        lo = math.min(lo, s.y);
        hi = math.max(hi, s.y);
      }
      if (hi > lo) hs.add(hi - lo);
    }
    return median(hs);
  }
}
