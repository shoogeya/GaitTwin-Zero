import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/session.dart';

/// Local SQLite store for sessions. Each row holds a few indexed columns for
/// listing plus the full session JSON (including the private on-device video
/// path, which is stripped on export).
class SessionRepository {
  static const _table = 'sessions';
  static const _dbVersion = 1;

  final Database _db;
  SessionRepository._(this._db);

  /// Opens (or creates) the database at [path] using [factory]. Tests pass the
  /// FFI factory and an in-memory path.
  static Future<SessionRepository> open(
      {required DatabaseFactory factory, required String path}) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_table (
              session_id TEXT PRIMARY KEY,
              created_at TEXT NOT NULL,
              schema_version TEXT NOT NULL,
              processing_status TEXT NOT NULL,
              quality_status TEXT NOT NULL,
              video_duration_seconds REAL,
              cadence_steps_per_minute REAL,
              json TEXT NOT NULL
            )''');
          await db.execute(
              'CREATE INDEX idx_sessions_created ON $_table(created_at DESC)');
        },
      ),
    );
    return SessionRepository._(db);
  }

  Map<String, Object?> _row(Session s) => {
        'session_id': s.sessionId,
        'created_at': s.createdAt.toUtc().toIso8601String(),
        'schema_version': s.schemaVersion,
        'processing_status': s.processing.status.wire,
        'quality_status': s.quality.qualityStatus.wire,
        'video_duration_seconds': s.recording.videoDurationSeconds,
        'cadence_steps_per_minute': s.gaitMetrics.cadenceStepsPerMinute.value,
        'json': jsonEncode(s.toJson(includePrivate: true)),
      };

  Future<void> upsert(Session s) => _db.insert(_table, _row(s),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Session?> get(String id) async {
    final rows = await _db.query(_table,
        columns: ['json'], where: 'session_id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Session.fromJson(
        jsonDecode(rows.first['json'] as String) as Map<String, dynamic>);
  }

  /// All sessions, newest first. Rows that fail to parse are reported in
  /// [ListResult.corruptIds] instead of being silently dropped.
  Future<ListResult> list() async {
    final rows = await _db.query(_table,
        columns: ['session_id', 'json'], orderBy: 'created_at DESC');
    final sessions = <Session>[];
    final corrupt = <String>[];
    for (final r in rows) {
      try {
        sessions.add(Session.fromJson(
            jsonDecode(r['json'] as String) as Map<String, dynamic>));
      } on Object {
        corrupt.add(r['session_id'] as String);
      }
    }
    return ListResult(sessions, corrupt);
  }

  Future<int> delete(String id) =>
      _db.delete(_table, where: 'session_id = ?', whereArgs: [id]);

  Future<int> deleteAll() => _db.delete(_table);

  Future<void> close() => _db.close();
}

class ListResult {
  final List<Session> sessions;
  final List<String> corruptIds;
  const ListResult(this.sessions, this.corruptIds);
}
