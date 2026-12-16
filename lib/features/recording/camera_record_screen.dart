import 'dart:async';

import 'package:camera/camera.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/session.dart';
import '../video_import/video_preview_screen.dart';

const Duration kMaxRecording = Duration(seconds: 60);

class CameraRecordScreen extends StatefulWidget {
  const CameraRecordScreen({super.key});
  @override
  State<CameraRecordScreen> createState() => _CameraRecordScreenState();
}

class _CameraRecordScreenState extends State<CameraRecordScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  String? _error;
  bool _recording = false;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _error = 'No camera found on this device.');
        return;
      }
      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first);
      final c = CameraController(cam, ResolutionPreset.high,
          enableAudio: false, fps: 30);
      await c.initialize();
      await c.prepareForVideoRecording();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _controller = c);
    } on CameraException catch (e) {
      setState(() => _error = switch (e.code) {
            'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' ||
            'CameraAccessRestricted' =>
              'Camera permission was denied. You can allow it in system settings, '
                  'or import an existing video instead.',
            _ => 'Camera error: ${e.description ?? e.code}',
          });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _stop(discard: true);
      c.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      _init();
    }
  }

  Future<void> _start() async {
    final c = _controller;
    if (c == null || _recording) return;
    await c.startVideoRecording();
    setState(() {
      _recording = true;
      _elapsed = Duration.zero;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      setState(() => _elapsed += const Duration(milliseconds: 250));
      if (_elapsed >= kMaxRecording) _stop();
    });
  }

  Future<void> _stop({bool discard = false}) async {
    final c = _controller;
    _timer?.cancel();
    if (c == null || !_recording) return;
    _recording = false;
    final file = await c.stopVideoRecording();
    if (!mounted || discard) return;
    setState(() {});
    context.pushReplacement('/preview',
        extra: VideoDraft(path: file.path, source: VideoSource.camera));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Record walk'),
      ),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                ),
              )
            : c == null
                ? const Center(child: CircularProgressIndicator())
                : Stack(children: [
                    Center(child: CameraPreview(c)),
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _recording ? Colors.red : Colors.black54,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            _recording
                                ? '● ${_fmt(_elapsed)} / ${_fmt(kMaxRecording)}'
                                : 'Keep the whole body in frame · phone steady',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 24,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: GestureDetector(
                          onTap: _recording ? _stop : _start,
                          child: Semantics(
                            button: true,
                            label: _recording ? 'Stop recording' : 'Start recording',
                            child: Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 4),
                              ),
                              padding: const EdgeInsets.all(6),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                decoration: BoxDecoration(
                                  color: Colors.red,
                                  borderRadius: BorderRadius.circular(_recording ? 8 : 40),
                                ),
                                margin: EdgeInsets.all(_recording ? 14 : 0),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
      ),
    );
  }
}
