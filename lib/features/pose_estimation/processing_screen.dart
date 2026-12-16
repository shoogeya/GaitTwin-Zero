import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/models/session.dart';
import '../../core/services/pose_estimator.dart';
import '../../shared/widgets/common.dart';

/// Runs on-device pose estimation for one session and shows progress.
class ProcessingScreen extends ConsumerStatefulWidget {
  final String sessionId;
  const ProcessingScreen({super.key, required this.sessionId});
  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen> {
  PoseProgress? _progress;
  String? _error;
  bool _running = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final service = ref.read(sessionServiceProvider);
    final estimator = ref.read(poseEstimatorProvider);
    final settings = ref.read(settingsProvider);
    final session = await service.repo.get(widget.sessionId);
    if (session == null) {
      setState(() => _error = 'Session not found.');
      return;
    }
    final path = session.recording.localVideoPath;
    if (path == null) {
      setState(() => _error =
          'The video for this session has been deleted, so it cannot be analysed.');
      return;
    }
    const options = PoseOptions();
    setState(() {
      _running = true;
      _error = null;
      _progress = null;
    });
    try {
      final track = await estimator.processVideo(path, options,
          onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      await service.recordPoseResult(session, track, options,
          retainVideo: settings.retainVideo);
      ref.invalidate(sessionsProvider);
      ref.invalidate(sessionProvider(widget.sessionId));
      ref.invalidate(poseTrackProvider(widget.sessionId));
      if (mounted) context.pushReplacement('/session/${widget.sessionId}');
    } on PoseEstimationException catch (e) {
      await service.recordPoseFailure(session, options,
          cancelled: e.kind == PoseErrorKind.cancelled, message: e.message);
      ref.invalidate(sessionsProvider);
      ref.invalidate(sessionProvider(widget.sessionId));
      if (!mounted) return;
      if (e.kind == PoseErrorKind.cancelled) {
        context.pop();
      } else {
        setState(() {
          _running = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _cancel() async {
    setState(() => _cancelling = true);
    await ref.read(poseEstimatorProvider).cancel();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _progress;
    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_cancelling) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Analysing on this phone')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _error != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    InfoCard(
                      icon: Icons.error_outline_rounded,
                      tint: Theme.of(context).colorScheme.error,
                      title: 'Analysis failed',
                      body: _error!,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _run, child: const Text('Try again')),
                    TextButton(onPressed: () => context.pop(), child: const Text('Back')),
                  ])
                : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    LinearProgressIndicator(value: p?.fraction),
                    const SizedBox(height: 16),
                    Text(
                      p == null
                          ? 'Loading pose model…'
                          : 'Frame ${p.done} of ${p.total}',
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Video frames are decoded and analysed locally. Nothing is uploaded.',
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    OutlinedButton(
                      onPressed: _cancelling ? null : _cancel,
                      child: Text(_cancelling ? 'Cancelling…' : 'Cancel'),
                    ),
                  ]),
          ),
        ),
      ),
    );
  }
}

/// Whether a session can be (re-)analysed from the session screen.
bool canAnalyse(Session s) =>
    s.recording.localVideoPath != null &&
    s.processing.status != ProcessingStatus.completed;
