import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/models/session.dart';
import '../../shared/widgets/common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _wipe(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(context,
        title: 'Delete all data?',
        body: 'Every session, stored video and export file kept by GaitTwin-Zero on '
            'this phone will be permanently removed. This cannot be undone.',
        confirm: 'Delete everything');
    if (!ok) return;
    await ref.read(sessionServiceProvider).deleteAllData();
    ref.invalidate(sessionsProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('All local data deleted.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings & privacy')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: SwitchListTile(
            title: const Text('Keep raw videos after analysis'),
            subtitle: const Text(
                'Off by default: after analysis only the compact summary is kept.'),
            value: settings.retainVideo,
            onChanged: (v) => ref.read(settingsProvider.notifier).setRetainVideo(v),
          ),
        ),
        const SectionHeader('Privacy'),
        const InfoCard(
          icon: Icons.phonelink_lock_rounded,
          title: 'Everything stays on this phone',
          body: 'Video decoding, pose estimation and gait calculations run locally. '
              'The Android release build declares no internet permission, so the system '
              'blocks all network access, including the usage statistics the bundled '
              'MediaPipe library would otherwise try to send. Exports are created only '
              'when you choose to share them.',
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(Icons.delete_forever_outlined,
                color: Theme.of(context).colorScheme.error),
            title: const Text('Delete all data'),
            subtitle: const Text('Sessions, stored videos and export files'),
            onTap: () => _wipe(context, ref),
          ),
        ),
        const SectionHeader('Limitations'),
        for (final l in kStandardLimitations)
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 4),
            child: Text('•  $l', style: t.bodyMedium),
          ),
        const SizedBox(height: 16),
        const DisclaimerText(),
      ]),
    );
  }
}
