import 'package:gaittwin_zero/core/models/session.dart';
import 'package:gaittwin_zero/core/services/pose_estimator.dart';
import 'package:gaittwin_zero/core/services/session_service.dart';
import 'package:gaittwin_zero/features/gait_analysis/gait_analyzer.dart';
import 'package:gaittwin_zero/features/gait_analysis/gait_config.dart';

import 'synthetic_gait.dart';

/// A completed session built from a synthetic walk, through the real pipeline.
Session analysedSession(String id, SyntheticGait g, {DateTime? at}) {
  final track = g.build();
  final s = Session.captured(
    sessionId: id,
    createdAt: at ?? DateTime.utc(2026, 12, 1),
    appVersion: '0.1.0',
    recording: RecordingInfo(
        source: VideoSource.camera,
        videoDurationSeconds: g.durationSeconds.toDouble(),
        videoRetained: false),
  );
  return applyPoseResult(
      s, track, const PoseOptions(), const GaitAnalyzer().analyze(track), const GaitConfig());
}
