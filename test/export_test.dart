import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/session.dart';
import 'package:gaittwin_zero/core/services/export_service.dart';
import 'package:gaittwin_zero/core/storage/local_files.dart';

import 'support/analysed_sessions.dart';
import 'support/synthetic_gait.dart';

void main() {
  final good = analysedSession('aaaaaaaa-1111', SyntheticGait());

  test('JSON export round-trips and carries no private video path', () {
    final withPath = good.copyWith(
        recording: good.recording.copyWith(localVideoPath: () => '/data/private/video.mp4'));
    final text = SessionExport.json(withPath);
    expect(text, isNot(contains('/data/private')));
    final back = Session.fromJson(jsonDecode(text) as Map<String, dynamic>);
    expect(back.gaitMetrics.cadenceStepsPerMinute.value,
        good.gaitMetrics.cadenceStepsPerMinute.value);
    expect(back.events.map((e) => e.stepIntervalSeconds),
        good.events.map((e) => e.stepIntervalSeconds));
  });

  test('counted step intervals in the export average to the reported metric', () {
    final steps = good.events.map((e) => e.stepIntervalSeconds).whereType<double>().toList();
    expect(steps.length, good.gaitMetrics.meanStepIntervalSeconds.n);
    expect(steps.reduce((a, b) => a + b) / steps.length,
        closeTo(good.gaitMetrics.meanStepIntervalSeconds.value!, 1e-9));
  });

  test('writeJson writes one file in app storage and replaces earlier exports', () async {
    final dir = await Directory.systemTemp.createTemp('gt_export');
    addTearDown(() => dir.delete(recursive: true));
    final files = LocalFiles(dir);
    await files.ensure();
    await SessionExport.writeJson(files, good);
    final f = await SessionExport.writeJson(files, good);
    expect(f.path, startsWith(files.exports.path));
    expect(files.exports.listSync().length, 1);
    expect(jsonDecode(await f.readAsString())['session_id'], good.sessionId);
  });
}
