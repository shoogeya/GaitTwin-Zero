import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/pose_estimation/pose_check_screen.dart';
import '../features/pose_estimation/processing_screen.dart';
import '../features/recording/camera_record_screen.dart';
import '../features/recording/instructions_screen.dart';
import '../features/session_history/history_screen.dart';
import '../features/session_results/session_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/video_import/video_input_screen.dart';
import '../features/video_import/video_preview_screen.dart';

final appRouter = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
    GoRoute(path: '/instructions', builder: (_, _) => const InstructionsScreen()),
    GoRoute(path: '/input', builder: (_, _) => const VideoInputScreen()),
    GoRoute(path: '/record', builder: (_, _) => const CameraRecordScreen()),
    GoRoute(
      path: '/preview',
      builder: (_, state) => VideoPreviewScreen(draft: state.extra! as VideoDraft),
    ),
    GoRoute(path: '/history', builder: (_, _) => const HistoryScreen()),
    GoRoute(
      path: '/session/:id',
      builder: (_, state) => SessionScreen(sessionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/session/:id/pose',
      builder: (_, state) => PoseCheckScreen(sessionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/process/:id',
      builder: (_, state) => ProcessingScreen(sessionId: state.pathParameters['id']!),
    ),
    GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
  ],
);
