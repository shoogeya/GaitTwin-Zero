import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../core/models/pose_track.dart';
import '../../core/services/pose_estimator.dart';

/// [PoseEstimator] backed by the native Android MediaPipe implementation in
/// android/app/src/main/kotlin/.../pose/.
class MediaPipePoseEstimator implements PoseEstimator {
  static const _method = MethodChannel('gaittwin/pose');
  static const _progress = EventChannel('gaittwin/pose_progress');

  @override
  Future<PoseTrack> processVideo(String path, PoseOptions options,
      {void Function(PoseProgress)? onProgress}) async {
    StreamSubscription<dynamic>? sub;
    if (onProgress != null) {
      sub = _progress.receiveBroadcastStream().listen((e) {
        final m = e as Map;
        onProgress(PoseProgress(m['done'] as int, m['total'] as int));
      });
    }
    try {
      final r = await _method.invokeMapMethod<String, Object?>('processVideo', {
        'path': path,
        'modelAsset': options.model.asset,
        'targetFps': options.targetFps,
        'minDetectionConfidence': options.minDetectionConfidence,
        'minPresenceConfidence': options.minPresenceConfidence,
        'minTrackingConfidence': options.minTrackingConfidence,
      });
      if (r == null) {
        throw const PoseEstimationException(
            PoseErrorKind.failed, 'The pose backend returned no result.');
      }
      return _toTrack(r);
    } on PlatformException catch (e) {
      throw PoseEstimationException(
        switch (e.code) {
          'CANCELLED' => PoseErrorKind.cancelled,
          'UNSUPPORTED_VIDEO' => PoseErrorKind.unsupportedVideo,
          'OUT_OF_MEMORY' => PoseErrorKind.outOfMemory,
          'BUSY' => PoseErrorKind.busy,
          _ => PoseErrorKind.failed,
        },
        e.message ?? e.code,
      );
    } on MissingPluginException {
      throw const PoseEstimationException(PoseErrorKind.failed,
          'On-device pose estimation is not available on this platform yet.');
    } finally {
      await sub?.cancel();
    }
  }

  @override
  Future<void> cancel() => _method.invokeMethod<void>('cancel');

  static PoseTrack _toTrack(Map<String, Object?> r) {
    int i(String k) => (r[k] as num).toInt();
    double d(String k) => (r[k] as num).toDouble();
    return PoseTrack(
      meta: PoseTrackMeta(
        modelAsset: r['modelAsset'] as String,
        modelSha256: r['modelSha256'] as String,
        runtime: r['runtime'] as String,
        sourceFps: d('sourceFps'),
        analysedFps: d('analysedFps'),
        frameStride: i('frameStride'),
        sourceFrameCount: i('sourceFrameCount'),
        durationMs: i('durationMs'),
        width: i('width'),
        height: i('height'),
        rotationDegrees: i('rotationDegrees'),
        timestampSource: r['timestampSource'] as String,
        decodeMs: i('decodeMs'),
        inferenceMs: i('inferenceMs'),
        totalMs: i('totalMs'),
      ),
      timestampsMs: r['timestampsMs'] as Int64List,
      detected: r['detected'] as Uint8List,
      landmarks: r['landmarks'] as Float32List,
      luma: r['luma'] as Float32List,
      backgroundMotion: r['backgroundMotion'] as Float32List,
    );
  }
}
