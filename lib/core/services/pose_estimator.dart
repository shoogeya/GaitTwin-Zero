import '../models/pose_track.dart';

/// Pose model bundled with the app: the MediaPipe BlazePose GHUM landmarker
/// (full, float16) from Google's official model storage. Kept as an enum so
/// another model can be added and evaluated behind the same interface.
enum PoseModel {
  full('pose_landmarker_full.task', 'MediaPipe Pose Landmarker (full)');

  final String asset;
  final String label;
  const PoseModel(this.asset, this.label);

  String get wireName => 'mediapipe_pose_landmarker_$name';
}

class PoseOptions {
  final PoseModel model;

  /// Frames are subsampled so the analysis rate is at most this value.
  final double targetFps;
  final double minDetectionConfidence;
  final double minPresenceConfidence;
  final double minTrackingConfidence;

  const PoseOptions({
    this.model = PoseModel.full,
    this.targetFps = 30,
    this.minDetectionConfidence = 0.5,
    this.minPresenceConfidence = 0.5,
    this.minTrackingConfidence = 0.5,
  });

  Map<String, num> toParameters() => {
        'target_fps': targetFps,
        'min_pose_detection_confidence': minDetectionConfidence,
        'min_pose_presence_confidence': minPresenceConfidence,
        'min_tracking_confidence': minTrackingConfidence,
      };
}

class PoseProgress {
  final int done;
  final int total;
  const PoseProgress(this.done, this.total);
  double get fraction => total == 0 ? 0 : done / total;
}

enum PoseErrorKind { cancelled, unsupportedVideo, outOfMemory, busy, failed }

class PoseEstimationException implements Exception {
  final PoseErrorKind kind;
  final String message;
  const PoseEstimationException(this.kind, this.message);
  @override
  String toString() => message;
}

/// Replaceable pose-estimation backend. The UI and gait analysis depend only
/// on this interface, so alternative models can be evaluated later.
abstract interface class PoseEstimator {
  /// Processes a local video file entirely on the device.
  /// Throws [PoseEstimationException] on failure or cancellation.
  Future<PoseTrack> processVideo(String path, PoseOptions options,
      {void Function(PoseProgress)? onProgress});

  Future<void> cancel();
}
