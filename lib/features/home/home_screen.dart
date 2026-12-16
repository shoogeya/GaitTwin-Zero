import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/common.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(
          tooltip: 'Settings & privacy',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push('/settings'),
        ),
      ]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text('GaitTwin-Zero', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Align(alignment: Alignment.centerLeft, child: OfflineBadge()),
          const SizedBox(height: 16),
          Text(
            'Explores whether basic walking-timing indicators — step events, step '
            'intervals and cadence — can be extracted from an ordinary smartphone '
            'video, together with an honest report of how reliable each measurement is.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            icon: const Icon(Icons.directions_walk_rounded),
            label: const Text('Start a new gait session'),
            onPressed: () => context.push('/instructions'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            icon: const Icon(Icons.history_rounded),
            label: const Text('Previous sessions'),
            onPressed: () => context.push('/history'),
          ),
          const SizedBox(height: 24),
          const InfoCard(
            icon: Icons.lock_outline_rounded,
            title: 'Private by design',
            body: 'Videos are decoded and analysed on this phone. Nothing is uploaded; '
                'the app has no internet permission. Exports happen only when you choose to share.',
          ),
          const SizedBox(height: 24),
          const DisclaimerText(),
        ]),
      ),
    );
  }
}
