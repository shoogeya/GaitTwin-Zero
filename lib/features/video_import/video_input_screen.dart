import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/session.dart';
import 'video_preview_screen.dart';

class VideoInputScreen extends StatefulWidget {
  const VideoInputScreen({super.key});
  @override
  State<VideoInputScreen> createState() => _VideoInputScreenState();
}

class _VideoInputScreenState extends State<VideoInputScreen> {
  bool _busy = false;

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      // Uses the system photo picker; no storage permission is requested.
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      context.push('/preview',
          extra: VideoDraft(path: file.path, source: VideoSource.import));
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not open video: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Add a walking video')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Choice(
              icon: Icons.videocam_outlined,
              title: 'Record with camera',
              body: 'Records with the rear camera, without audio.',
              onTap: _busy ? null : () => context.push('/record'),
            ),
            const SizedBox(height: 12),
            _Choice(
              icon: Icons.video_library_outlined,
              title: 'Import from this phone',
              body: 'Pick an existing video (MP4/MOV). The original is not modified.',
              onTap: _busy ? null : _import,
            ),
            const Spacer(),
            Text(
              'The video is copied into the app\'s private storage for analysis and is '
              'never uploaded.',
              style: t.bodySmall,
              textAlign: TextAlign.center,
            ),
          ]),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final VoidCallback? onTap;
  const _Choice({required this.icon, required this.title, required this.body, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.titleMedium),
                const SizedBox(height: 4),
                Text(body, style: t.bodyMedium),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}
