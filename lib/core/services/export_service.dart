import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/session.dart';
import '../storage/local_files.dart';

/// Writes a session's JSON record into app-private storage, ready for the
/// system share sheet. Nothing is sent anywhere: the file leaves the phone
/// only if the user picks a destination in the share sheet.
class SessionExport {
  /// Full session record (schema in README). The on-device video path is
  /// never included.
  static String json(Session s) => const JsonEncoder.withIndent('  ').convert(s.toJson());

  /// Replaces any earlier export with this session's JSON file.
  static Future<File> writeJson(LocalFiles files, Session s) async {
    if (await files.exports.exists()) await files.exports.delete(recursive: true);
    await files.exports.create(recursive: true);
    final f = File(p.join(files.exports.path, 'gaittwin_${s.sessionId.substring(0, 8)}.json'));
    await f.writeAsString(json(s));
    return f;
  }
}
