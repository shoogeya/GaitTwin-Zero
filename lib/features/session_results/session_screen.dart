import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/models/session.dart';
import '../../core/services/export_service.dart';
import '../pose_estimation/processing_screen.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/format.dart';
import '../../shared/widgets/metric_tile.dart';
import 'step_chart.dart';

class SessionScreen extends ConsumerWidget {
  final String sessionId;
  const SessionScreen({super.key, required this.sessionId});

  Future<void> _delete(BuildContext context, WidgetRef ref, Session s) async {
    final ok = await confirmDialog(context,
        title: 'Delete this session?',
        body: 'The summary and any stored video for this session will be removed '
            'from this phone. This cannot be undone.',
        confirm: 'Delete');
    if (!ok) return;
    await ref.read(sessionServiceProvider).deleteSession(s);
    ref.invalidate(sessionsProvider);
    ref.invalidate(sessionProvider(sessionId));
    if (context.mounted) context.pop();
  }

  /// Creates the JSON file and opens the system share menu. The file leaves
  /// the phone only if the user picks a destination there.
  Future<void> _export(BuildContext context, WidgetRef ref, Session s) async {
    final ok = await confirmDialog(context,
        title: 'Export session as JSON?',
        body: 'A JSON file with the measurements and quality report is created, '
            'then the share menu opens. It leaves this phone only if you choose '
            'an app there. The video is never exported.',
        confirm: 'Export');
    if (!ok) return;
    try {
      final f = await SessionExport.writeJson(ref.read(sessionServiceProvider).files, s);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  Future<void> _deleteVideo(BuildContext context, WidgetRef ref, Session s) async {
    final ok = await confirmDialog(context,
        title: 'Delete the video?',
        body: 'The raw video will be removed from this phone. '
            'Without it, this session cannot be analysed again.',
        confirm: 'Delete video');
    if (!ok) return;
    await ref.read(sessionServiceProvider).deleteVideo(s);
    ref.invalidate(sessionsProvider);
    ref.invalidate(sessionProvider(sessionId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionProvider(sessionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Session'), actions: [
        if (async.value != null)
          IconButton(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => _export(context, ref, async.value!),
          ),
      ]),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not read this session: $e')),
        data: (s) {
          if (s == null) return const Center(child: Text('Session not found.'));
          final t = Theme.of(context).textTheme;
          final r = s.recording;
          return ListView(padding: const EdgeInsets.all(20), children: [
            Text(formatDate(s.createdAt), style: t.headlineSmall),
            const SizedBox(height: 4),
            Text(processingLabel(s.processing.status), style: t.bodyMedium),
            if (s.processing.status == ProcessingStatus.completed) ...[
              const SizedBox(height: 16),
              _SummaryCard(s),
            ],
            const SectionHeader('Recording'),
            _kv(context, 'Source', r.source == VideoSource.camera ? 'Camera' : 'Imported'),
            _kv(context, 'Duration', formatSeconds(r.videoDurationSeconds)),
            _kv(context, 'Resolution',
                r.width != null ? '${r.width}×${r.height}' : 'unknown'),
            _kv(context, 'Video on this phone', r.localVideoPath != null ? 'Stored' : 'Deleted'),
            ..._processingSection(context, s),
            if (canAnalyse(s)) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(s.processing.status == ProcessingStatus.notProcessed
                    ? 'Analyse on this phone'
                    : 'Analyse again'),
                onPressed: () => context.push('/process/${s.sessionId}'),
              ),
            ],
            const SizedBox(height: 24),
            if (r.localVideoPath != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.videocam_off_outlined),
                label: const Text('Delete video only'),
                onPressed: () => _deleteVideo(context, ref, s),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete session'),
              onPressed: () => _delete(context, ref, s),
            ),
          ]);
        },
      ),
    );
  }

  List<Widget> _processingSection(BuildContext context, Session s) {
    final p = s.processing;
    switch (p.status) {
      case ProcessingStatus.notProcessed:
        return const [
          SizedBox(height: 16),
          InfoCard(
            icon: Icons.hourglass_empty_rounded,
            title: 'Not analysed yet',
            body: 'No pose landmarks or gait measurements exist for this session.',
          ),
        ];
      case ProcessingStatus.cancelled:
        return const [
          SizedBox(height: 16),
          InfoCard(
            icon: Icons.cancel_outlined,
            title: 'Analysis cancelled',
            body: 'No results were stored. The video is kept so you can try again.',
          ),
        ];
      case ProcessingStatus.failed:
        return [
          const SizedBox(height: 16),
          InfoCard(
            icon: Icons.error_outline_rounded,
            tint: Theme.of(context).colorScheme.error,
            title: 'Analysis failed',
            body: p.error ?? 'Unknown error.',
          ),
        ];
      case ProcessingStatus.completed:
        final processed = p.processedFrames ?? 0;
        final ok = p.successfulFrames ?? 0;
        final pct = processed == 0 ? null : 100.0 * ok / processed;
        final fromContainer = p.parameters['timestamps_from_container'] == 1;
        return [
          const SectionHeader('Pose estimation (on this phone)'),
          _kv(context, 'Model', modelLabel(p.modelName)),
          _kv(context, 'Analysed frames', '$processed'),
          _kv(context, 'Pose detected in',
              pct == null ? '—' : '$ok frames (${pct.toStringAsFixed(0)}%)'),
          _kv(context, 'Analysis rate',
              s.recording.analysedFps == null ? '—' : '${s.recording.analysedFps!.toStringAsFixed(1)} fps'),
          _kv(context, 'Frame timing', fromContainer ? 'Video timestamps' : 'Nominal frame rate'),
          _kv(context, 'Processing time', formatSeconds(p.processingSeconds)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.accessibility_new_rounded),
            label: const Text('Inspect pose landmarks'),
            onPressed: () => context.push('/session/${s.sessionId}/pose'),
          ),
          const SectionHeader('Gait timing'),
          Text(
            'Camera view: ${switch (s.recording.detectedView) {
              DetectedView.sagittal => 'side-on',
              DetectedView.frontal => 'towards/away from camera',
              DetectedView.unknown => 'not determined',
            }}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          MetricTile(label: 'Detected heel strikes', metric: s.gaitMetrics.detectedSteps, digits: 0),
          MetricTile(label: 'Cadence', metric: s.gaitMetrics.cadenceStepsPerMinute, digits: 1),
          MetricTile(label: 'Mean step interval', metric: s.gaitMetrics.meanStepIntervalSeconds, digits: 3),
          MetricTile(label: 'Mean stride interval', metric: s.gaitMetrics.meanStrideIntervalSeconds, digits: 3),
          if (s.events.where((e) => e.stepIntervalSeconds != null).length >= 2) ...[
            const SizedBox(height: 16),
            StepIntervalChart(session: s),
          ],
          const SectionHeader('Data quality'),
          ..._qualityDetails(context, s),
          Text(qualityLabel(s.quality.qualityStatus),
              style: Theme.of(context).textTheme.titleMedium),
          for (final r in s.quality.qualityReasons)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text('•  $r', style: Theme.of(context).textTheme.bodyMedium),
            ),
          if (s.notes.isNotEmpty) ...[
            const SectionHeader('Method notes'),
            for (final n in s.notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4),
                child: Text(n, style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ];
    }
  }

  List<Widget> _qualityDetails(BuildContext context, Session s) {
    final q = s.quality;
    String pct(double? v) => v == null ? '—' : '${(100 * v).toStringAsFixed(0)}%';
    String flag(bool? w) => w == null ? 'not assessed' : (w ? 'warning' : 'no issue found');
    final vis = q.meanLandmarkVisibility;
    return [
      _kv(context, 'Frames with a detected pose', pct(q.successfulFrameRatio)),
      _kv(context, 'Missing lower-limb landmarks', pct(q.missingLandmarkRatio)),
      _kv(context, 'Left/right label swaps', q.leftRightSwapCount?.toString() ?? '—'),
      _kv(context, 'Self-occlusion', flag(q.occlusionWarning)),
      _kv(context, 'Camera movement (heuristic)', flag(q.cameraStabilityWarning)),
      _kv(context, 'Lighting (brightness only)', flag(q.lightingWarning)),
      _kv(context, 'Person small in frame', flag(q.subjectTooSmallWarning)),
      _kv(context, 'Recording too short', flag(q.durationWarning)),
      _kv(context, 'Too few steps', flag(q.insufficientStepsWarning)),
      if (vis.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Mean landmark visibility', style: Theme.of(context).textTheme.titleSmall),
        for (final e in vis.entries)
          _kv(context, e.key.replaceAll('_', ' '), e.value.toStringAsFixed(2)),
      ],
      const SizedBox(height: 8),
    ];
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: Text(k, style: Theme.of(context).textTheme.bodyMedium)),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(v, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ]),
      );
}

/// At-a-glance result. Shows only stored values; unavailable ones show "—".
class _SummaryCard extends StatelessWidget {
  final Session s;
  const _SummaryCard(this.s);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final m = s.gaitMetrics;
    final (qbg, qfg) = switch (s.quality.qualityStatus) {
      QualityStatus.good => (cs.primaryContainer, cs.onPrimaryContainer),
      QualityStatus.fair => (cs.secondaryContainer, cs.onSecondaryContainer),
      QualityStatus.poor || QualityStatus.insufficientData => (cs.errorContainer, cs.onErrorContainer),
    };
    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: t.headlineSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            Text(label, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        );
    String v(double? x, int d) => x == null ? '—' : x.toStringAsFixed(d);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: qbg, borderRadius: BorderRadius.circular(99)),
            child: Text(qualityLabel(s.quality.qualityStatus), style: t.labelMedium?.copyWith(color: qfg)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            stat('steps / min', v(m.cadenceStepsPerMinute.value, 0)),
            stat('s per step', v(m.meanStepIntervalSeconds.value, 2)),
            stat('heel strikes', v(m.detectedSteps.value, 0)),
          ]),
          const SizedBox(height: 10),
          Text('Estimated from 2D video. Experimental, not a clinical measurement.',
              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
