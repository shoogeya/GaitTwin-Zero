import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/models/session.dart';
import '../../shared/widgets/format.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionsProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Previous sessions')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not read local sessions: $e')),
        data: (res) {
          if (res.sessions.isEmpty && res.corruptIds.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text('No sessions yet. Recorded or imported walks will appear here.',
                    style: t.bodyLarge, textAlign: TextAlign.center),
              ),
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (res.corruptIds.isNotEmpty)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                      '${res.corruptIds.length} stored session(s) could not be read and are hidden.'),
                ),
              ),
            for (final s in res.sessions) ...[
              _SessionTile(s),
              const SizedBox(height: 8),
            ],
          ]);
        },
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final Session s;
  const _SessionTile(this.s);

  @override
  Widget build(BuildContext context) {
    final cadence = s.gaitMetrics.cadenceStepsPerMinute.value;
    final analysed = s.processing.status == ProcessingStatus.completed;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Icon(s.recording.source == VideoSource.camera
            ? Icons.videocam_outlined
            : Icons.video_library_outlined),
        title: Text(formatDate(s.createdAt)),
        subtitle: Text([
          formatSeconds(s.recording.videoDurationSeconds),
          if (analysed) qualityLabel(s.quality.qualityStatus) else processingLabel(s.processing.status),
          if (cadence != null) '${cadence.toStringAsFixed(0)} steps/min',
        ].join(' · ')),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push('/session/${s.sessionId}'),
      ),
    );
  }
}
