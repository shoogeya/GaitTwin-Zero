import 'dart:math' as math;
import 'dart:typed_data';

import 'package:gaittwin_zero/core/models/pose_track.dart';

/// Generates pose tracks with known ground truth, so the gait engine can be
/// validated independently of any pose model or video.
///
/// Side view model: the pelvis translates at constant speed; each heel moves
/// relative to the pelvis as `A·cos(2π(t − t_HS)/T)` along the walking
/// direction, so its maxima are exactly the true heel-strike times. The right
/// foot's heel strikes follow the left's by [leftToRightStep] seconds.
///
/// Frontal view model: no horizontal travel, hips wide apart, and each ankle
/// lifts vertically during its swing phase.
///
/// This is a kinematic caricature for algorithm testing only; it is not a
/// biomechanical gait model.
class SyntheticGait {
  final double durationSeconds;
  final double fps;
  final double strideSeconds;
  final double leftToRightStep;
  final double firstLeftHeelStrike;
  final bool sideView;
  final double direction; // +1 walks right, −1 walks left
  final double speedLegLengthsPerSecond;
  final double noiseSd; // normalised-coordinate noise
  final double nearVisibility; // left side
  final double farVisibility; // right side
  final double timestampJitterMs;
  final List<(double, double)> undetectedWindows; // seconds [start, end)
  final List<(double, double)> swappedWindows; // L/R labels exchanged
  final List<(double, double)> rightDimWindows; // right-side visibility 0.2
  final int seed;
  final int width, height;

  SyntheticGait({
    this.durationSeconds = 10,
    this.fps = 30,
    this.strideSeconds = 1.1,
    double? leftToRightStep,
    this.firstLeftHeelStrike = 0.3,
    this.sideView = true,
    this.direction = 1,
    this.speedLegLengthsPerSecond = 1.2,
    this.noiseSd = 0,
    this.nearVisibility = 0.95,
    this.farVisibility = 0.85,
    this.timestampJitterMs = 0,
    this.undetectedWindows = const [],
    this.swappedWindows = const [],
    this.rightDimWindows = const [],
    this.seed = 1,
    this.width = 1920,
    this.height = 1080,
  }) : leftToRightStep = leftToRightStep ?? strideSeconds / 2;

  double get legPx => 0.45 * height;

  /// True heel-strike times within the clip.
  List<double> trueHeelStrikes(bool left) {
    final first = left ? firstLeftHeelStrike : firstLeftHeelStrike + leftToRightStep;
    return [
      for (var t = first - strideSeconds * 3; t < durationSeconds; t += strideSeconds)
        if (t >= 0) t
    ];
  }

  PoseTrack build() {
    final rnd = math.Random(seed);
    double noise() {
      if (noiseSd == 0) return 0;
      // Box–Muller
      final u1 = rnd.nextDouble().clamp(1e-12, 1.0), u2 = rnd.nextDouble();
      return noiseSd * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
    }

    final n = (durationSeconds * fps).floor();
    final ts = Int64List(n);
    var last = -1;
    for (var i = 0; i < n; i++) {
      var ms = (i * 1000 / fps).round();
      if (timestampJitterMs > 0) {
        ms += ((rnd.nextDouble() * 2 - 1) * timestampJitterMs).round();
      }
      if (ms <= last) ms = last + 1;
      ts[i] = last = ms;
    }

    const per = kNumLandmarks * kLandmarkStride;
    final lms = Float32List(n * per)..fillRange(0, n * per, double.nan);
    final det = Uint8List(n);
    final L = legPx;
    const amp = 0.4; // heel excursion relative to pelvis, leg lengths

    for (var i = 0; i < n; i++) {
      final t = ts[i] / 1000.0;
      if (undetectedWindows.any((w) => t >= w.$1 && t < w.$2)) continue;
      det[i] = 1;
      final swapped = swappedWindows.any((w) => t >= w.$1 && t < w.$2);

      final pelvisX = sideView
          ? width * 0.1 + direction * speedLegLengthsPerSecond * L * t + (direction < 0 ? width * 0.8 : 0)
          : width * 0.5;
      final pelvisY = height * 0.45;

      // Per-side positions in pixels.
      Map<PoseLandmark, (double, double)> sidePoints(bool left) {
        final tHs = left ? firstLeftHeelStrike : firstLeftHeelStrike + leftToRightStep;
        final phase = 2 * math.pi * (t - tHs) / strideSeconds;
        final lateral = sideView ? (left ? 0.02 : -0.02) * L : (left ? 0.18 : -0.18) * L;
        final hipX = pelvisX + lateral;
        final double heelX, lift;
        if (sideView) {
          heelX = pelvisX + direction * amp * L * math.cos(phase);
          // Foot lifts during the second half of the cycle (swing).
          lift = 0.08 * L * math.max(0, -math.sin(phase));
        } else {
          heelX = hipX;
          lift = 0.12 * L * math.max(0, -math.sin(phase));
        }
        final ankleY = pelvisY + 0.95 * L - lift;
        return {
          left ? PoseLandmark.leftHip : PoseLandmark.rightHip: (hipX, pelvisY),
          left ? PoseLandmark.leftKnee : PoseLandmark.rightKnee:
              ((hipX + heelX) / 2 + direction * 0.05 * L, pelvisY + 0.5 * L),
          left ? PoseLandmark.leftAnkle : PoseLandmark.rightAnkle:
              (heelX + (sideView ? direction * 0.05 * L : 0), ankleY),
          left ? PoseLandmark.leftHeel : PoseLandmark.rightHeel: (heelX, ankleY + 0.05 * L),
          left ? PoseLandmark.leftFootIndex : PoseLandmark.rightFootIndex:
              (heelX + (sideView ? direction * 0.25 * L : 0), ankleY + 0.06 * L),
          left ? PoseLandmark.leftShoulder : PoseLandmark.rightShoulder:
              (hipX, pelvisY - 0.75 * L),
        };
      }

      final left = sidePoints(!swapped);
      final right = sidePoints(swapped);
      // When swapped, the model labels the left leg's points as "right" etc.
      final points = <PoseLandmark, (double, double)>{};
      left.forEach((k, v) => points[_asSide(k, true)] = v);
      right.forEach((k, v) => points[_asSide(k, false)] = v);

      final head = (pelvisX, pelvisY - 0.95 * L);
      for (final lm in PoseLandmark.values) {
        final p = points[lm] ?? (lm.index <= 10 ? head : points[_nearest(lm)]!);
        final dim = rightDimWindows.any((w) => t >= w.$1 && t < w.$2);
        final vis = lm.name.startsWith('right')
            ? (dim ? 0.2 : farVisibility)
            : nearVisibility;
        final o = (i * kNumLandmarks + lm.index) * kLandmarkStride;
        lms[o] = p.$1 / width + noise();
        lms[o + 1] = p.$2 / height + noise();
        lms[o + 2] = 0;
        lms[o + 3] = vis;
        lms[o + 4] = vis;
      }
    }

    return PoseTrack(
      meta: PoseTrackMeta(
        modelAsset: 'synthetic',
        modelSha256: 'synthetic',
        runtime: 'synthetic',
        sourceFps: fps,
        analysedFps: fps,
        frameStride: 1,
        sourceFrameCount: n,
        durationMs: (durationSeconds * 1000).round(),
        width: width,
        height: height,
        rotationDegrees: 0,
        timestampSource: 'container_pts',
        decodeMs: 0,
        inferenceMs: 0,
        totalMs: 0,
      ),
      timestampsMs: ts,
      detected: det,
      landmarks: lms,
      luma: Float32List.fromList(List.filled(n, 0.5)),
      backgroundMotion: Float32List.fromList(List.filled(n, 0.005)),
    );
  }

  /// Maps a landmark generated for one leg onto the label [left]/right.
  static PoseLandmark _asSide(PoseLandmark lm, bool left) {
    final base = lm.name.replaceFirst(RegExp(r'^(left|right)'), '');
    return PoseLandmark.values.byName('${left ? 'left' : 'right'}$base');
  }

  /// Arm/hand landmarks are placed at the same-side hip.
  static PoseLandmark _nearest(PoseLandmark lm) =>
      lm.name.startsWith('left') ? PoseLandmark.leftHip : PoseLandmark.rightHip;
}
