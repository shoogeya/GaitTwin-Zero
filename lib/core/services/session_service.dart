import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/pose_track.dart';
import '../models/session.dart';
import 'pose_estimator.dart';
import 'pose_track_csv.dart';
import '../../features/gait_analysis/gait_analyzer.dart';
import '../../features/gait_analysis/gait_config.dart';
import '../storage/local_files.dart';
import '../storage/session_repository.dart';

const String kAppVersion = '0.1.0';

/// Coordinates the database and app-private files so that a session and its
/// local data are always created and deleted together.
class SessionService {
  final SessionRepository repo;
  final LocalFiles files;

  /// Directory where camera/picker plugins leave temporary copies.
  final Directory tempDir;

  SessionService(
      {required this.repo, required this.files, required this.tempDir});

  /// Stores a captured or imported video as a new, not-yet-processed session.
  Future<Session> createFromVideo({
    required String videoPath,
    required VideoSource source,
    required double? durationSeconds,
    int? width,
    int? height,
  }) async {
    final id = const Uuid().v4();
    final stored = await files.importVideo(videoPath, id);
    await discardTemporary(videoPath);
    final session = Session.captured(
      sessionId: id,
      createdAt: DateTime.now(),
      appVersion: kAppVersion,
      recording: RecordingInfo(
        source: source,
        videoDurationSeconds: durationSeconds,
        width: width,
        height: height,
        videoRetained: true, // kept until processing finishes
        localVideoPath: stored.path,
      ),
    );
    await repo.upsert(session);
    return session;
  }

  /// Deletes a plugin-created temporary copy. Never touches files outside the
  /// app's temporary directory (e.g. the user's gallery originals).
  Future<void> discardTemporary(String path) async {
    if (!p.isWithin(tempDir.path, path)) return;
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  /// Removes the raw video of a session but keeps its summary.
  Future<Session> deleteVideo(Session s) async {
    await files.deleteOwnedFile(s.recording.localVideoPath);
    final updated = s.copyWith(
        recording: s.recording
            .copyWith(videoRetained: false, localVideoPath: () => null));
    await repo.upsert(updated);
    return updated;
  }

  Future<void> deleteSession(Session s) async {
    await files.deleteOwnedFile(s.recording.localVideoPath);
    final track = files.trackFile(s.sessionId);
    if (await track.exists()) await track.delete();
    await repo.delete(s.sessionId);
  }

  Future<PoseTrack?> loadTrack(String sessionId) async {
    final f = files.trackFile(sessionId);
    if (!await f.exists()) return null;
    return PoseTrackCsv.decode(await f.readAsString());
  }

  /// Stores the pose output of a successful run and updates the session.
  /// The raw video is deleted afterwards unless [retainVideo] is set.
  Future<Session> recordPoseResult(
    Session s,
    PoseTrack track,
    PoseOptions options, {
    required bool retainVideo,
  }) async {
    await files.tracks.create(recursive: true);
    await files.trackFile(s.sessionId).writeAsString(PoseTrackCsv.encode(track));
    const config = GaitConfig();
    final analysis = await Isolate.run(() => const GaitAnalyzer(config).analyze(track));
    var updated = applyPoseResult(s, track, options, analysis, config);
    await repo.upsert(updated);
    if (!retainVideo) updated = await deleteVideo(updated);
    return updated;
  }

  /// Records a failed or cancelled run. The video is kept so it can be retried.
  Future<Session> recordPoseFailure(Session s, PoseOptions options,
      {required bool cancelled, required String message}) async {
    final updated = s.copyWith(
      processing: ProcessingInfo(
        modelName: options.model.wireName,
        parameters: options.toParameters(),
        status: cancelled ? ProcessingStatus.cancelled : ProcessingStatus.failed,
        error: cancelled ? null : message,
      ),
    );
    await repo.upsert(updated);
    return updated;
  }

  /// Deletes every session, video and export file stored by the app.
  Future<void> deleteAllData() async {
    await repo.deleteAll();
    await files.wipe();
    if (await tempDir.exists()) {
      await for (final e in tempDir.list()) {
        await e.delete(recursive: true);
      }
    }
  }
}

/// Pure mapping from a pose run and its gait analysis to the session record
/// (unit-tested).
Session applyPoseResult(Session s, PoseTrack track, PoseOptions options,
    GaitAnalysisResult analysis, GaitConfig config) {
  final m = track.meta;
  return s.copyWith(
    recording: s.recording.copyWith(
      sourceFps: m.sourceFps,
      analysedFps: m.analysedFps,
      width: m.width,
      height: m.height,
      rotationDegrees: m.rotationDegrees,
      detectedView: analysis.view,
    ),
    processing: ProcessingInfo(
      modelName: options.model.wireName,
      modelSha256: m.modelSha256,
      runtime: m.runtime,
      processedFrames: track.length,
      successfulFrames: track.detectedCount,
      processingSeconds: m.totalMs / 1000.0,
      parameters: {
        ...options.toParameters(),
        'frame_stride': m.frameStride,
        'timestamps_from_container': m.timestampSource == 'container_pts' ? 1 : 0,
        ...config.toParameters(),
        for (final e in analysis.diagnostics.entries) 'diag_${e.key}': e.value,
      },
      status: ProcessingStatus.completed,
    ),
    gaitMetrics: analysis.metrics,
    events: analysis.events,
    quality: analysis.quality,
    notes: analysis.notes,
  );
}
