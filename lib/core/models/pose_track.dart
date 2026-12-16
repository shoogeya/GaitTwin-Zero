import 'dart:typed_data';

/// BlazePose 33-landmark topology as returned by MediaPipe Pose Landmarker.
enum PoseLandmark {
  nose,
  leftEyeInner,
  leftEye,
  leftEyeOuter,
  rightEyeInner,
  rightEye,
  rightEyeOuter,
  leftEar,
  rightEar,
  mouthLeft,
  mouthRight,
  leftShoulder,
  rightShoulder,
  leftElbow,
  rightElbow,
  leftWrist,
  rightWrist,
  leftPinky,
  rightPinky,
  leftIndex,
  rightIndex,
  leftThumb,
  rightThumb,
  leftHip,
  rightHip,
  leftKnee,
  rightKnee,
  leftAnkle,
  rightAnkle,
  leftHeel,
  rightHeel,
  leftFootIndex,
  rightFootIndex;

  /// snake_case name used in CSV headers and JSON keys.
  String get key => name.replaceAllMapped(
      RegExp(r'[A-Z]'), (m) => '_${m.group(0)!.toLowerCase()}');
}

const int kNumLandmarks = 33;

/// Values per landmark: x, y, z, visibility, presence.
const int kLandmarkStride = 5;

/// Lower-limb landmarks that gait analysis relies on.
const List<PoseLandmark> kLowerLimb = [
  PoseLandmark.leftHip,
  PoseLandmark.rightHip,
  PoseLandmark.leftKnee,
  PoseLandmark.rightKnee,
  PoseLandmark.leftAnkle,
  PoseLandmark.rightAnkle,
  PoseLandmark.leftHeel,
  PoseLandmark.rightHeel,
  PoseLandmark.leftFootIndex,
  PoseLandmark.rightFootIndex,
];

/// Skeleton edges used for drawing.
const List<(PoseLandmark, PoseLandmark)> kSkeleton = [
  (PoseLandmark.leftShoulder, PoseLandmark.rightShoulder),
  (PoseLandmark.leftShoulder, PoseLandmark.leftHip),
  (PoseLandmark.rightShoulder, PoseLandmark.rightHip),
  (PoseLandmark.leftHip, PoseLandmark.rightHip),
  (PoseLandmark.leftShoulder, PoseLandmark.leftElbow),
  (PoseLandmark.leftElbow, PoseLandmark.leftWrist),
  (PoseLandmark.rightShoulder, PoseLandmark.rightElbow),
  (PoseLandmark.rightElbow, PoseLandmark.rightWrist),
  (PoseLandmark.leftHip, PoseLandmark.leftKnee),
  (PoseLandmark.leftKnee, PoseLandmark.leftAnkle),
  (PoseLandmark.leftAnkle, PoseLandmark.leftHeel),
  (PoseLandmark.leftHeel, PoseLandmark.leftFootIndex),
  (PoseLandmark.leftAnkle, PoseLandmark.leftFootIndex),
  (PoseLandmark.rightHip, PoseLandmark.rightKnee),
  (PoseLandmark.rightKnee, PoseLandmark.rightAnkle),
  (PoseLandmark.rightAnkle, PoseLandmark.rightHeel),
  (PoseLandmark.rightHeel, PoseLandmark.rightFootIndex),
  (PoseLandmark.rightAnkle, PoseLandmark.rightFootIndex),
];

/// One landmark observation. Coordinates are normalised to the upright image
/// (x right, y down, both 0..1). Fields are NaN when the pose was not detected.
class LandmarkSample {
  final double x, y, z, visibility, presence;
  const LandmarkSample(this.x, this.y, this.z, this.visibility, this.presence);
  bool get isMissing => x.isNaN || y.isNaN;
}

/// Processing metadata reported by the pose backend.
class PoseTrackMeta {
  final String modelAsset;
  final String modelSha256;
  final String runtime;
  final double sourceFps;
  final double analysedFps;
  final int frameStride;
  final int sourceFrameCount;
  final int durationMs;
  final int width;
  final int height;
  final int rotationDegrees;

  /// "container_pts" (real per-frame timestamps) or "nominal_frame_rate".
  final String timestampSource;
  final int decodeMs;
  final int inferenceMs;
  final int totalMs;

  const PoseTrackMeta({
    required this.modelAsset,
    required this.modelSha256,
    required this.runtime,
    required this.sourceFps,
    required this.analysedFps,
    required this.frameStride,
    required this.sourceFrameCount,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.rotationDegrees,
    required this.timestampSource,
    required this.decodeMs,
    required this.inferenceMs,
    required this.totalMs,
  });

  Map<String, Object> toMap() => {
        'model_asset': modelAsset,
        'model_sha256': modelSha256,
        'runtime': runtime,
        'source_fps': sourceFps,
        'analysed_fps': analysedFps,
        'frame_stride': frameStride,
        'source_frame_count': sourceFrameCount,
        'duration_ms': durationMs,
        'width': width,
        'height': height,
        'rotation_degrees': rotationDegrees,
        'timestamp_source': timestampSource,
        'decode_ms': decodeMs,
        'inference_ms': inferenceMs,
        'total_ms': totalMs,
      };

  factory PoseTrackMeta.fromMap(Map<String, String> m) {
    String s(String k) =>
        m[k] ?? (throw FormatException('Pose track metadata "$k" missing'));
    return PoseTrackMeta(
      modelAsset: s('model_asset'),
      modelSha256: s('model_sha256'),
      runtime: s('runtime'),
      sourceFps: double.parse(s('source_fps')),
      analysedFps: double.parse(s('analysed_fps')),
      frameStride: int.parse(s('frame_stride')),
      sourceFrameCount: int.parse(s('source_frame_count')),
      durationMs: int.parse(s('duration_ms')),
      width: int.parse(s('width')),
      height: int.parse(s('height')),
      rotationDegrees: int.parse(s('rotation_degrees')),
      timestampSource: s('timestamp_source'),
      decodeMs: int.parse(s('decode_ms')),
      inferenceMs: int.parse(s('inference_ms')),
      totalMs: int.parse(s('total_ms')),
    );
  }
}

/// Per-frame pose output for one video. Backed by flat typed arrays so a
/// 60-second clip stays small in memory.
class PoseTrack {
  final PoseTrackMeta meta;

  /// Frame timestamps in ms from the first frame (strictly increasing).
  final Int64List timestampsMs;

  /// 1 if a pose was detected in the frame, else 0.
  final Uint8List detected;

  /// [frame][landmark][x,y,z,visibility,presence], NaN where missing.
  final Float32List landmarks;

  /// Mean luma per frame (0..1).
  final Float32List luma;

  /// Background-motion heuristic per frame; NaN where not computable.
  final Float32List backgroundMotion;

  PoseTrack({
    required this.meta,
    required this.timestampsMs,
    required this.detected,
    required this.landmarks,
    required this.luma,
    required this.backgroundMotion,
  }) {
    final n = timestampsMs.length;
    if (detected.length != n ||
        luma.length != n ||
        backgroundMotion.length != n ||
        landmarks.length != n * kNumLandmarks * kLandmarkStride) {
      throw ArgumentError('PoseTrack arrays have inconsistent lengths');
    }
    for (var i = 1; i < n; i++) {
      if (timestampsMs[i] <= timestampsMs[i - 1]) {
        throw ArgumentError('Timestamps must be strictly increasing (frame $i)');
      }
    }
  }

  int get length => timestampsMs.length;
  int get detectedCount => detected.where((d) => d == 1).length;

  double timeSeconds(int frame) => timestampsMs[frame] / 1000.0;

  LandmarkSample sample(int frame, PoseLandmark lm) {
    final o = (frame * kNumLandmarks + lm.index) * kLandmarkStride;
    return LandmarkSample(landmarks[o], landmarks[o + 1], landmarks[o + 2],
        landmarks[o + 3], landmarks[o + 4]);
  }

  /// Index of the frame closest to [ms], or -1 for an empty track.
  int frameAt(int ms) {
    if (length == 0) return -1;
    var lo = 0, hi = length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (timestampsMs[mid] < ms) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (ms - timestampsMs[lo - 1]) < (timestampsMs[lo] - ms)) {
      return lo - 1;
    }
    return lo;
  }
}
