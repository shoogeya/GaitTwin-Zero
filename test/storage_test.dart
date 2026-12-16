import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/session.dart';
import 'package:gaittwin_zero/core/services/session_service.dart';
import 'package:gaittwin_zero/core/storage/local_files.dart';
import 'package:gaittwin_zero/core/storage/session_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:gaittwin_zero/core/services/pose_estimator.dart';

import 'pose_track_test.dart' as fixtures;
import 'support/synthetic_gait.dart';

void main() {
  sqfliteFfiInit();
  late Directory tmp;
  late SessionService svc;
  late Directory pluginTemp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('gaittwin_test');
    pluginTemp = await Directory(p.join(tmp.path, 'cache')).create();
    final files = LocalFiles(Directory(p.join(tmp.path, 'root')));
    await files.ensure();
    final repo = await SessionRepository.open(
        factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    svc = SessionService(repo: repo, files: files, tempDir: pluginTemp);
  });

  tearDown(() async {
    await svc.repo.close();
    await tmp.delete(recursive: true);
  });

  Future<File> fakePluginVideo(String name) =>
      File(p.join(pluginTemp.path, name)).writeAsBytes([0, 1, 2, 3]);

  test('creating a session copies the video privately and removes the temp copy',
      () async {
    final src = await fakePluginVideo('rec.mp4');
    final s = await svc.createFromVideo(
        videoPath: src.path, source: VideoSource.camera, durationSeconds: 10);
    expect(await src.exists(), isFalse);
    expect(File(s.recording.localVideoPath!).existsSync(), isTrue);
    expect(p.isWithin(svc.files.videos.path, s.recording.localVideoPath!), isTrue);
    final loaded = await svc.repo.get(s.sessionId);
    expect(loaded!.processing.status, ProcessingStatus.notProcessed);
  });

  test('files outside the plugin temp directory are never deleted', () async {
    final outside = await File(p.join(tmp.path, 'gallery.mp4')).writeAsBytes([1]);
    await svc.createFromVideo(
        videoPath: outside.path, source: VideoSource.import, durationSeconds: 5);
    expect(await outside.exists(), isTrue);
  });

  test('list is newest first and delete removes row and video', () async {
    final a = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('a.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 8);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final b = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('b.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 9);
    final list = await svc.repo.list();
    expect(list.sessions.map((s) => s.sessionId), [b.sessionId, a.sessionId]);

    await svc.deleteSession(a);
    expect(await svc.repo.get(a.sessionId), isNull);
    expect(File(a.recording.localVideoPath!).existsSync(), isFalse);
  });

  test('deleteVideo keeps the summary but clears the path', () async {
    final s = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('c.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 8);
    final u = await svc.deleteVideo(s);
    expect(u.recording.localVideoPath, isNull);
    expect(u.recording.videoRetained, isFalse);
    expect(File(s.recording.localVideoPath!).existsSync(), isFalse);
    expect((await svc.repo.get(s.sessionId))!.recording.localVideoPath, isNull);
  });

  test('deleteAllData removes everything', () async {
    for (final n in ['d.mp4', 'e.mp4']) {
      await svc.createFromVideo(
          videoPath: (await fakePluginVideo(n)).path,
          source: VideoSource.camera,
          durationSeconds: 8);
    }
    await fakePluginVideo('leftover.mp4');
    await svc.deleteAllData();
    expect((await svc.repo.list()).sessions, isEmpty);
    expect(svc.files.videos.listSync(), isEmpty);
    expect(pluginTemp.listSync(), isEmpty);
  });

  test('pose results are stored, video deleted unless retained, and removed with the session',
      () async {
    final s = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('p.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 3);
    final u = await svc.recordPoseResult(s, fixtures.track(), const PoseOptions(),
        retainVideo: false);
    expect(u.processing.status, ProcessingStatus.completed);
    expect(u.recording.localVideoPath, isNull);
    expect(File(s.recording.localVideoPath!).existsSync(), isFalse);
    final loaded = await svc.loadTrack(s.sessionId);
    expect(loaded!.length, 3);

    await svc.deleteSession(u);
    expect(svc.files.trackFile(s.sessionId).existsSync(), isFalse);
  });

  test('a synthetic walk is analysed and stored', () async {
    final s = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('w.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 10);
    final u = await svc.recordPoseResult(s, SyntheticGait().build(), const PoseOptions(),
        retainVideo: true);
    expect(u.gaitMetrics.cadenceStepsPerMinute.value, closeTo(109.1, 1));
    expect(u.recording.detectedView, DetectedView.sagittal);
    final stored = (await svc.repo.get(s.sessionId))!;
    expect(stored.events.length, u.events.length);
  });

  test('failed analysis keeps the video for a retry', () async {
    final s = await svc.createFromVideo(
        videoPath: (await fakePluginVideo('f.mp4')).path,
        source: VideoSource.camera,
        durationSeconds: 3);
    final u = await svc.recordPoseFailure(s, const PoseOptions(),
        cancelled: false, message: 'boom');
    expect(u.processing.status, ProcessingStatus.failed);
    expect(u.processing.error, 'boom');
    expect(u.recording.localVideoPath, isNotNull);
    expect(File(u.recording.localVideoPath!).existsSync(), isTrue);
  });
}
