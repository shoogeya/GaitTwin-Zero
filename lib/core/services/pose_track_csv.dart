import 'dart:typed_data';

import '../models/pose_track.dart';

/// Plain-text CSV encoding of a [PoseTrack].
///
/// Format:
///   # gaittwin_pose_track v1
///   # key=value              (one line per metadata field)
///   t_ms,detected,luma,background_motion,nose_x,nose_y,nose_z,nose_visibility,nose_presence,...
///   0,1,0.4512,,0.512,...
///
/// Missing values (NaN) are written as empty fields.
class PoseTrackCsv {
  static const _magic = '# gaittwin_pose_track v1';
  static const _fields = ['x', 'y', 'z', 'visibility', 'presence'];

  static String header() => [
        't_ms',
        'detected',
        'luma',
        'background_motion',
        for (final lm in PoseLandmark.values)
          for (final f in _fields) '${lm.key}_$f',
      ].join(',');

  static String _num(double v) => v.isNaN ? '' : _trim(v.toStringAsFixed(5));

  static String _trim(String s) {
    if (!s.contains('.')) return s;
    s = s.replaceFirst(RegExp(r'0+$'), '');
    return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
  }

  static String encode(PoseTrack t) {
    final b = StringBuffer()..writeln(_magic);
    t.meta.toMap().forEach((k, v) => b.writeln('# $k=$v'));
    b.writeln(header());
    const per = kNumLandmarks * kLandmarkStride;
    for (var i = 0; i < t.length; i++) {
      b
        ..write(t.timestampsMs[i])
        ..write(',')
        ..write(t.detected[i])
        ..write(',')
        ..write(_num(t.luma[i]))
        ..write(',')
        ..write(_num(t.backgroundMotion[i]));
      for (var j = 0; j < per; j++) {
        b
          ..write(',')
          ..write(_num(t.landmarks[i * per + j]));
      }
      b.writeln();
    }
    return b.toString();
  }

  static PoseTrack decode(String text) {
    final lines = text.split('\n').where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty || lines.first != _magic) {
      throw const FormatException('Not a GaitTwin pose track file');
    }
    final meta = <String, String>{};
    var i = 1;
    while (i < lines.length && lines[i].startsWith('# ')) {
      final kv = lines[i].substring(2);
      final eq = kv.indexOf('=');
      if (eq > 0) meta[kv.substring(0, eq)] = kv.substring(eq + 1);
      i++;
    }
    if (i >= lines.length || lines[i] != header()) {
      throw const FormatException('Unexpected pose track column header');
    }
    i++;
    final rows = lines.sublist(i);
    final n = rows.length;
    const per = kNumLandmarks * kLandmarkStride;
    final ts = Int64List(n);
    final det = Uint8List(n);
    final luma = Float32List(n);
    final motion = Float32List(n);
    final lms = Float32List(n * per);
    double p(String s) => s.isEmpty ? double.nan : double.parse(s);
    for (var r = 0; r < n; r++) {
      final c = rows[r].split(',');
      if (c.length != 4 + per) {
        throw FormatException('Row ${r + 1} has ${c.length} columns');
      }
      ts[r] = int.parse(c[0]);
      det[r] = int.parse(c[1]);
      luma[r] = p(c[2]);
      motion[r] = p(c[3]);
      for (var j = 0; j < per; j++) {
        lms[r * per + j] = p(c[4 + j]);
      }
    }
    return PoseTrack(
      meta: PoseTrackMeta.fromMap(meta),
      timestampsMs: ts,
      detected: det,
      landmarks: lms,
      luma: luma,
      backgroundMotion: motion,
    );
  }
}
