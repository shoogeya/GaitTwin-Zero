import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/metric_value.dart';
import 'package:gaittwin_zero/core/models/pose_track.dart';
import 'package:gaittwin_zero/core/models/session.dart';
import 'package:gaittwin_zero/core/services/pose_estimator.dart';
import 'package:gaittwin_zero/core/services/pose_track_csv.dart';
import 'package:gaittwin_zero/core/services/session_service.dart';
import 'package:gaittwin_zero/features/gait_analysis/gait_analyzer.dart';
import 'package:gaittwin_zero/features/gait_analysis/gait_config.dart';

const _meta = PoseTrackMeta(
  modelAsset: 'pose_landmarker_full.task',
  modelSha256: 'abc',
  runtime: 'test',
  sourceFps: 30,
  analysedFps: 30,
  frameStride: 1,
  sourceFrameCount: 3,
  durationMs: 100,
  width: 720,
  height: 1280,
  rotationDegrees: 90,
  timestampSource: 'container_pts',
  decodeMs: 1,
  inferenceMs: 2,
  totalMs: 3,
);

PoseTrack track({List<int> ts = const [0, 33, 67], List<int> det = const [1, 0, 1]}) {
  const per = kNumLandmarks * kLandmarkStride;
  final lm = Float32List(ts.length * per)..fillRange(0, ts.length * per, double.nan);
  for (var f = 0; f < ts.length; f++) {
    if (det[f] == 0) continue;
    for (var j = 0; j < kNumLandmarks; j++) {
      final o = (f * kNumLandmarks + j) * kLandmarkStride;
      lm[o] = 0.1 + 0.01 * j;
      lm[o + 1] = 0.5 + 0.001 * f;
      lm[o + 2] = -0.2;
      lm[o + 3] = 0.9;
      lm[o + 4] = 0.95;
    }
  }
  return PoseTrack(
    meta: _meta,
    timestampsMs: Int64List.fromList(ts),
    detected: Uint8List.fromList(det),
    landmarks: lm,
    luma: Float32List.fromList(List.filled(ts.length, 0.4)),
    backgroundMotion: Float32List.fromList([double.nan, ...List.filled(ts.length - 1, 0.01)]),
  );
}

void main() {
  test('landmark keys use snake_case BlazePose names', () {
    expect(PoseLandmark.leftFootIndex.key, 'left_foot_index');
    expect(PoseLandmark.values.length, kNumLandmarks);
    expect(PoseLandmark.leftHip.index, 23);
    expect(PoseLandmark.rightFootIndex.index, 32);
  });

  test('CSV round-trip keeps timestamps, detections and NaN gaps', () {
    final t = track();
    final back = PoseTrackCsv.decode(PoseTrackCsv.encode(t));
    expect(back.timestampsMs, t.timestampsMs);
    expect(back.detected, t.detected);
    expect(back.sample(1, PoseLandmark.leftAnkle).isMissing, isTrue);
    expect(back.sample(2, PoseLandmark.leftAnkle).x, closeTo(t.sample(2, PoseLandmark.leftAnkle).x, 1e-5));
    expect(back.backgroundMotion[0].isNaN, isTrue);
    expect(back.meta.modelSha256, 'abc');
    expect(back.meta.timestampSource, 'container_pts');
  });

  test('CSV decoding rejects foreign or truncated files', () {
    expect(() => PoseTrackCsv.decode('hello'), throwsFormatException);
    final text = PoseTrackCsv.encode(track());
    final broken = text.replaceFirst(RegExp(r',[^,\n]*\n$'), '\n');
    expect(() => PoseTrackCsv.decode(broken), throwsFormatException);
  });

  test('rejects non-increasing timestamps and inconsistent arrays', () {
    expect(() => track(ts: [0, 33, 33]), throwsArgumentError);
    expect(
      () => PoseTrack(
        meta: _meta,
        timestampsMs: Int64List.fromList([0, 1]),
        detected: Uint8List(1),
        landmarks: Float32List(2 * kNumLandmarks * kLandmarkStride),
        luma: Float32List(2),
        backgroundMotion: Float32List(2),
      ),
      throwsArgumentError,
    );
  });

  test('frameAt finds the nearest frame', () {
    final t = track();
    expect(t.frameAt(-10), 0);
    expect(t.frameAt(15), 0);
    expect(t.frameAt(20), 1);
    expect(t.frameAt(60), 2);
    expect(t.frameAt(10000), 2);
  });

  test('applyPoseResult records processing facts and the gait analysis', () {
    final s = Session.captured(
      sessionId: 'x',
      createdAt: DateTime.utc(2026),
      appVersion: '0.1.0',
      recording: const RecordingInfo(
          source: VideoSource.camera, videoDurationSeconds: 3, videoRetained: true),
    );
    final t = track();
    final u = applyPoseResult(
        s, t, const PoseOptions(), const GaitAnalyzer().analyze(t), const GaitConfig());
    expect(u.processing.status, ProcessingStatus.completed);
    expect(u.processing.processedFrames, 3);
    expect(u.processing.successfulFrames, 2);
    expect(u.processing.modelName, 'mediapipe_pose_landmarker_full');
    expect(u.processing.parameters['timestamps_from_container'], 1);
    expect(u.recording.rotationDegrees, 90);
    // Three frames cannot support any gait metric.
    expect(u.gaitMetrics.cadenceStepsPerMinute.metricClass, MetricClass.unavailable);
    expect(u.gaitMetrics.cadenceStepsPerMinute.value, isNull);
    expect(u.quality.qualityStatus, QualityStatus.insufficientData);
    expect(u.processing.parameters['lowpass_hz'], 6.0);
  });
}
