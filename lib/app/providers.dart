import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/app_settings.dart';
import '../core/services/pose_estimator.dart';
import '../core/services/session_service.dart';
import '../core/services/settings_store.dart';
import '../core/storage/session_repository.dart';
import '../features/pose_estimation/mediapipe_pose_estimator.dart';

/// Overridden in main() once local storage is open.
final sessionServiceProvider = Provider<SessionService>(
    (ref) => throw UnimplementedError('sessionServiceProvider not overridden'));

final settingsStoreProvider = Provider<SettingsStore>(
    (ref) => throw UnimplementedError('settingsStoreProvider not overridden'));

final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());

final sessionsProvider = FutureProvider<ListResult>(
    (ref) => ref.watch(sessionServiceProvider).repo.list());

final sessionProvider = FutureProvider.family((ref, String id) =>
    ref.watch(sessionServiceProvider).repo.get(id));

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  Future<void> setRetainVideo(bool v) async {
    state = state.copyWith(retainVideo: v);
    await ref.read(settingsStoreProvider).save(state);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final poseEstimatorProvider = Provider<PoseEstimator>((ref) => MediaPipePoseEstimator());

final poseTrackProvider = FutureProvider.family((ref, String id) =>
    ref.watch(sessionServiceProvider).loadTrack(id));
