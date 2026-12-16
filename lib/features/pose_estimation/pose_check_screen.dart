import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/providers.dart';
import '../../core/models/pose_track.dart';
import '../../core/models/session.dart';
import '../../shared/widgets/common.dart';

/// Lets the user inspect the raw pose output: a skeleton overlay on the video
/// (when the video was kept) and lower-limb trajectories over time.
class PoseCheckScreen extends ConsumerWidget {
  final String sessionId;
  const PoseCheckScreen({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider(sessionId));
    final track = ref.watch(poseTrackProvider(sessionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Pose landmarks')),
      body: switch ((session, track)) {
        (AsyncData(value: final s?), AsyncData(value: final t?)) => _Body(s, t),
        (AsyncError(:final error), _) || (_, AsyncError(:final error)) =>
          Center(child: Text('Could not load pose data: $error')),
        (AsyncData(), AsyncData()) =>
          const Center(child: Text('No pose data stored for this session.')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends StatelessWidget {
  final Session s;
  final PoseTrack t;
  const _Body(this.s, this.t);

  @override
  Widget build(BuildContext context) {
    final video = s.recording.localVideoPath;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (video != null && File(video).existsSync())
        _Overlay(path: video, track: t)
      else
        const InfoCard(
          icon: Icons.videocam_off_outlined,
          title: 'Video not kept',
          body: 'The raw video was deleted after analysis, so the skeleton overlay '
              'is unavailable. Turn on "Keep raw videos" in settings to inspect overlays.',
        ),
      const SectionHeader('Ankle height in the image'),
      Text(
        'Normalised vertical image coordinate (0 = top, 1 = bottom) per analysed frame. '
        'Gaps are frames where no pose was detected. These are raw 2D model outputs, '
        'not gait measurements.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      SizedBox(height: 220, child: _TrajectoryChart(t)),
      const SectionHeader('Mean landmark visibility (detected frames)'),
      for (final lm in kLowerLimb) _VisRow(lm, _meanVisibility(t, lm)),
    ]);
  }

  static double? _meanVisibility(PoseTrack t, PoseLandmark lm) {
    var sum = 0.0;
    var n = 0;
    for (var i = 0; i < t.length; i++) {
      final v = t.sample(i, lm).visibility;
      if (!v.isNaN) {
        sum += v;
        n++;
      }
    }
    return n == 0 ? null : sum / n;
  }
}

class _VisRow extends StatelessWidget {
  final PoseLandmark lm;
  final double? v;
  const _VisRow(this.lm, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 140, child: Text(lm.key.replaceAll('_', ' '))),
          Expanded(child: LinearProgressIndicator(value: v ?? 0)),
          SizedBox(
              width: 48,
              child: Text(v == null ? '—' : v!.toStringAsFixed(2), textAlign: TextAlign.end)),
        ]),
      );
}

class _TrajectoryChart extends StatelessWidget {
  final PoseTrack t;
  const _TrajectoryChart(this.t);

  List<FlSpot> _series(PoseLandmark lm) => [
        for (var i = 0; i < t.length; i++)
          if (t.sample(i, lm).isMissing)
            FlSpot.nullSpot
          else
            FlSpot(t.timeSeconds(i), t.sample(i, lm).y),
      ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (t.detectedCount == 0) {
      return const Center(child: Text('No pose was detected in any frame.'));
    }
    LineChartBarData bar(PoseLandmark lm, Color c) => LineChartBarData(
        spots: _series(lm), color: c, barWidth: 2, dotData: const FlDotData(show: false));
    return Column(children: [
      Expanded(
        child: LineChart(LineChartData(
          minY: 0,
          maxY: 1,
          lineBarsData: [
            bar(PoseLandmark.leftAnkle, cs.primary),
            bar(PoseLandmark.rightAnkle, cs.tertiary),
          ],
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
                axisNameWidget: const Text('time (s)'),
                sideTitles: SideTitles(showTitles: true, reservedSize: 24)),
            leftTitles: AxisTitles(
                sideTitles: SideTitles(showTitles: true, reservedSize: 36, interval: 0.25)),
          ),
        )),
      ),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Legend(cs.primary, 'left ankle'),
        const SizedBox(width: 16),
        _Legend(cs.tertiary, 'right ankle'),
      ]),
    ]);
  }
}

class _Legend extends StatelessWidget {
  final Color c;
  final String label;
  const _Legend(this.c, this.label);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 3, color: c),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

class _Overlay extends StatefulWidget {
  final String path;
  final PoseTrack track;
  const _Overlay({required this.path, required this.track});
  @override
  State<_Overlay> createState() => _OverlayState();
}

class _OverlayState extends State<_Overlay> {
  late final VideoPlayerController _vc = VideoPlayerController.file(File(widget.path));

  @override
  void initState() {
    super.initState();
    _vc.addListener(() => setState(() {}));
    _vc.initialize().then((_) => setState(() {}));
  }

  @override
  void dispose() {
    _vc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _vc.value;
    if (!v.isInitialized) {
      return const AspectRatio(
          aspectRatio: 9 / 16, child: Center(child: CircularProgressIndicator()));
    }
    final frame = widget.track.frameAt(v.position.inMilliseconds);
    final detected = frame >= 0 && widget.track.detected[frame] == 1;
    return Column(children: [
      GestureDetector(
        onTap: () => v.isPlaying ? _vc.pause() : _vc.play(),
        child: AspectRatio(
          aspectRatio: v.aspectRatio,
          child: Stack(fit: StackFit.expand, children: [
            VideoPlayer(_vc),
            CustomPaint(painter: SkeletonPainter(widget.track, frame)),
          ]),
        ),
      ),
      VideoProgressIndicator(_vc, allowScrubbing: true),
      const SizedBox(height: 6),
      Text(
        frame < 0
            ? ''
            : 't = ${widget.track.timeSeconds(frame).toStringAsFixed(2)} s · frame ${frame + 1}/${widget.track.length} · '
                '${detected ? 'pose detected' : 'no pose detected'}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ]);
  }
}

/// Draws the pose for one frame. Landmarks with visibility < 0.5 are drawn
/// hollow so unreliable points are visibly different.
class SkeletonPainter extends CustomPainter {
  final PoseTrack track;
  final int frame;
  SkeletonPainter(this.track, this.frame);

  static const _left = Color(0xFF2E9BFF);
  static const _right = Color(0xFFFF8A2E);
  static const _centre = Color(0xFFFFFFFF);

  Color _colour(PoseLandmark lm) => lm.name.startsWith('left')
      ? _left
      : lm.name.startsWith('right')
          ? _right
          : _centre;

  @override
  void paint(Canvas canvas, Size size) {
    if (frame < 0 || track.detected[frame] != 1) return;
    Offset at(LandmarkSample s) => Offset(s.x * size.width, s.y * size.height);
    final line = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in kSkeleton) {
      final sa = track.sample(frame, a), sb = track.sample(frame, b);
      if (sa.isMissing || sb.isMissing) continue;
      line.color = (a.name.startsWith('left') && b.name.startsWith('left'))
          ? _left
          : (a.name.startsWith('right') && b.name.startsWith('right'))
              ? _right
              : _centre;
      canvas.drawLine(at(sa), at(sb), line);
    }
    for (final lm in PoseLandmark.values.skip(11)) {
      final s = track.sample(frame, lm);
      if (s.isMissing) continue;
      final reliable = !s.visibility.isNaN && s.visibility >= 0.5;
      canvas.drawCircle(
        at(s),
        5,
        Paint()
          ..color = _colour(lm)
          ..style = reliable ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(SkeletonPainter old) => old.frame != frame || old.track != track;
}
