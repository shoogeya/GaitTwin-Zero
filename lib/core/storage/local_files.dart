import 'dart:io';

import 'package:path/path.dart' as p;

/// App-private file locations. Everything lives under the app's own support
/// directory, which other apps cannot read and which is removed on uninstall.
class LocalFiles {
  final Directory root;
  const LocalFiles(this.root);

  Directory get videos => Directory(p.join(root.path, 'videos'));
  Directory get exports => Directory(p.join(root.path, 'exports'));

  /// Per-session pose landmark tracks (CSV). Deleted with the session.
  Directory get tracks => Directory(p.join(root.path, 'tracks'));

  File trackFile(String sessionId) => File(p.join(tracks.path, '$sessionId.csv'));

  Future<void> ensure() async {
    await videos.create(recursive: true);
    await exports.create(recursive: true);
    await tracks.create(recursive: true);
  }

  /// Copies a picked or recorded video into app-private storage so that it can
  /// be processed and later deleted without touching the user's gallery.
  Future<File> importVideo(String sourcePath, String sessionId) async {
    await videos.create(recursive: true);
    final ext = p.extension(sourcePath).isEmpty ? '.mp4' : p.extension(sourcePath);
    final dest = File(p.join(videos.path, '$sessionId$ext'));
    return File(sourcePath).copy(dest.path);
  }

  /// Deletes a file only if it is inside this app's root directory.
  Future<bool> deleteOwnedFile(String? path) async {
    if (path == null) return false;
    if (!p.isWithin(root.path, path)) return false;
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
      return true;
    }
    return false;
  }

  /// Removes all stored videos, pose tracks and export files.
  Future<void> wipe() async {
    for (final d in [videos, exports, tracks]) {
      if (await d.exists()) await d.delete(recursive: true);
    }
    await ensure();
  }
}
