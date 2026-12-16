import 'dart:convert';
import 'dart:io';

import '../models/app_settings.dart';

class SettingsStore {
  final File file;
  const SettingsStore(this.file);

  Future<AppSettings> load() async {
    try {
      if (!await file.exists()) return const AppSettings();
      return AppSettings.fromJson(
          jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } on FormatException {
      // A corrupt settings file falls back to the privacy-preserving defaults.
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings s) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(s.toJson()));
  }
}
