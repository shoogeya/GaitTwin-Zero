import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/providers.dart';
import '../../core/models/session.dart';

/// A video that has been recorded or picked but not yet saved as a session.
class VideoDraft {
  final String path;
  final VideoSource source;
  const VideoDraft({required this.path, required this.source});
}

class VideoPreviewScreen extends ConsumerStatefulWidget {
  final VideoDraft draft;
  const VideoPreviewScreen({super.key, required this.draft});
  @override
  ConsumerState<VideoPreviewScreen> createState() => _VideoPreviewScreenState();
}

class _VideoPreviewScreenState extends ConsumerState<VideoPreviewScreen> {
  late final VideoPlayerController _vc;
  late final _service = ref.read(sessionServiceProvider);
  String? _error;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _service; // resolve while ref is valid; dispose() uses it
    _vc = VideoPlayerController.file(File(widget.draft.path));
    _vc.initialize().then((_) {
      if (!mounted) return;
      final v = _vc.value;
      setState(() {
        // A container without a readable duration or frame size cannot be
        // timed reliably, so it is rejected instead of stored with zeros.
        if (v.duration <= Duration.zero || v.size.isEmpty) {
          _error = 'This video has no readable duration or frame size, so it '
              'cannot be analysed. Try a standard MP4/MOV recording.';
        }
      });
      _vc.setLooping(true);
    }).catchError((Object e) {
      if (mounted) {
        setState(() => _error =
            'This video could not be decoded on this phone. Try a standard MP4/MOV recording.');
      }
    });
  }

  @override
  void dispose() {
    _vc.dispose();
    if (!_saved) {
      // Discard the temporary copy the camera/picker created.
      _service.discardTemporary(widget.draft.path);
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final v = _vc.value;
      final secs = v.duration.inMilliseconds / 1000.0;
      final s = await _service.createFromVideo(
            videoPath: widget.draft.path,
            source: widget.draft.source,
            durationSeconds: secs,
            width: v.size.width.round(),
            height: v.size.height.round(),
          );
      _saved = true;
      ref.invalidate(sessionsProvider);
      if (mounted) context.pushReplacement('/process/${s.sessionId}');
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save the video: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _vc.value;
    final t = Theme.of(context).textTheme;
    final dur = v.isInitialized ? v.duration.inMilliseconds / 1000.0 : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Preview')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Container(
              color: Colors.black,
              alignment: Alignment.center,
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center))
                  : !v.isInitialized
                      ? const CircularProgressIndicator()
                      : GestureDetector(
                          onTap: () => setState(() => v.isPlaying ? _vc.pause() : _vc.play()),
                          child: Stack(alignment: Alignment.center, children: [
                            AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_vc)),
                            if (!v.isPlaying)
                              const Icon(Icons.play_circle_fill_rounded,
                                  size: 72, color: Colors.white70),
                          ]),
                        ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (dur != null && _error == null)
                Text(
                  'Duration ${dur.toStringAsFixed(1)} s · ${v.size.width.round()}×${v.size.height.round()}',
                  style: t.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              if (dur != null && _error == null && dur < 5)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'This clip is shorter than 5 s, which is usually too short for step timing.',
                    style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: (_error != null || _saving || !v.isInitialized) ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Analyse this video'),
              ),
              TextButton(onPressed: () => context.pop(), child: const Text('Discard')),
            ]),
          ),
        ]),
      ),
    );
  }
}
