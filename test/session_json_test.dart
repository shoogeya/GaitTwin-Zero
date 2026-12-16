import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/metric_value.dart';
import 'package:gaittwin_zero/core/models/session.dart';

Session _analysed() => Session(
      sessionId: 'abc',
      createdAt: DateTime.utc(2026, 12, 16, 10, 42),
      appVersion: '0.1.0',
      recording: const RecordingInfo(
        source: VideoSource.camera,
        videoDurationSeconds: 12.4,
        sourceFps: 30,
        analysedFps: 30,
        width: 1080,
        height: 1920,
        rotationDegrees: 90,
        detectedView: DetectedView.sagittal,
        videoRetained: false,
        localVideoPath: '/data/private/abc.mp4',
      ),
      processing: const ProcessingInfo(
        modelName: 'mediapipe_pose_landmarker_full',
        processedFrames: 372,
        successfulFrames: 341,
        parameters: {'visibility_threshold': 0.5},
        status: ProcessingStatus.completed,
      ),
      gaitMetrics: GaitMetrics(
        detectedSteps: const MetricValue(
            value: 14, unit: 'count', metricClass: MetricClass.estimated, n: 14),
        cadenceStepsPerMinute: const MetricValue(
            value: 104.2,
            unit: 'steps/min',
            metricClass: MetricClass.estimated,
            n: 13,
            sd: 4.1),
        meanStepIntervalSeconds: const MetricValue(
            value: 0.576, unit: 's', metricClass: MetricClass.estimated, n: 13),
        meanStrideIntervalSeconds:
            const MetricValue.unavailable('s', 'fewer than 2 strides per side'),
      ),
      events: const [
        GaitEvent(t: 1.233, side: Side.left, type: GaitEventType.heelStrike, confidence: 0.82),
      ],
      quality: const QualityReport(
        successfulFrameRatio: 0.917,
        meanLandmarkVisibility: {'left_ankle': 0.91, 'right_ankle': 0.63},
        occlusionWarning: true,
        leftRightSwapCount: 2,
        qualityStatus: QualityStatus.fair,
        qualityReasons: ['far-side leg visibility < 0.7'],
      ),
    );

void main() {
  test('round-trips through JSON text without loss', () {
    final s = _analysed();
    final text = jsonEncode(s.toJson(includePrivate: true));
    final back = Session.fromJson(jsonDecode(text) as Map<String, dynamic>);
    expect(jsonEncode(back.toJson(includePrivate: true)), text);
    expect(back.gaitMetrics.cadenceStepsPerMinute.value, 104.2);
    expect(back.events.single.side, Side.left);
    expect(back.quality.qualityStatus, QualityStatus.fair);
  });

  test('unavailable metrics serialise as null, never zero', () {
    final j = _analysed().toJson();
    final stride = (j['gait_metrics'] as Map)['mean_stride_interval_seconds'] as Map;
    expect(stride['value'], isNull);
    expect(stride['class'], 'unavailable');
    expect(stride['reason'], isNotEmpty);
  });

  test('export JSON does not include the on-device video path', () {
    final text = jsonEncode(_analysed().toJson());
    expect(text.contains('/data/private'), isFalse);
    expect(text.contains('local_video_path'), isFalse);
  });

  test('a freshly captured session has no measurements', () {
    final s = Session.captured(
      sessionId: 'x',
      createdAt: DateTime.utc(2026),
      appVersion: '0.1.0',
      recording: const RecordingInfo(
          source: VideoSource.import, videoDurationSeconds: 9, videoRetained: true),
    );
    final m = s.gaitMetrics;
    for (final v in [
      m.detectedSteps,
      m.cadenceStepsPerMinute,
      m.meanStepIntervalSeconds,
      m.meanStrideIntervalSeconds,
    ]) {
      expect(v.value, isNull);
      expect(v.metricClass, MetricClass.unavailable);
    }
    expect(s.quality.qualityStatus, QualityStatus.insufficientData);
    expect(s.processing.status, ProcessingStatus.notProcessed);
  });

  group('rejects invalid or incomplete sessions', () {
    Map<String, dynamic> base() =>
        jsonDecode(jsonEncode(_analysed().toJson())) as Map<String, dynamic>;

    test('missing schema_version', () {
      expect(() => Session.fromJson(base()..remove('schema_version')),
          throwsFormatException);
    });
    test('unsupported major schema version', () {
      expect(() => Session.fromJson(base()..['schema_version'] = '2.0'),
          throwsFormatException);
    });
    test('missing gait metric', () {
      final j = base();
      (j['gait_metrics'] as Map).remove('cadence_steps_per_minute');
      expect(() => Session.fromJson(j), throwsFormatException);
    });
    test('unavailable metric carrying a value', () {
      final j = base();
      ((j['gait_metrics'] as Map)['mean_stride_interval_seconds'] as Map)['value'] = 0;
      expect(() => Session.fromJson(j), throwsFormatException);
    });
    test('unknown quality status', () {
      final j = base();
      (j['quality'] as Map)['quality_status'] = 'excellent';
      expect(() => Session.fromJson(j), throwsFormatException);
    });
    test('missing session_id', () {
      expect(() => Session.fromJson(base()..remove('session_id')), throwsFormatException);
    });
  });
}
