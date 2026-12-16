import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/services/session_service.dart';
import 'core/services/settings_store.dart';
import 'core/storage/local_files.dart';
import 'core/storage/session_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // All data stays in app-private storage on this device.
  final support = await getApplicationSupportDirectory();
  final files = LocalFiles(Directory(p.join(support.path, 'gaittwin')));
  await files.ensure();
  final repo = await SessionRepository.open(
    factory: databaseFactory,
    path: p.join(await getDatabasesPath(), 'gaittwin.db'),
  );
  final settingsStore = SettingsStore(File(p.join(files.root.path, 'settings.json')));
  final settings = await settingsStore.load();
  final service = SessionService(
      repo: repo, files: files, tempDir: await getTemporaryDirectory());

  runApp(ProviderScope(
    overrides: [
      sessionServiceProvider.overrideWithValue(service),
      settingsStoreProvider.overrideWithValue(settingsStore),
      initialSettingsProvider.overrideWithValue(settings),
    ],
    child: const GaitTwinApp(),
  ));
}
