import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/common.dart';

class InstructionsScreen extends StatelessWidget {
  const InstructionsScreen({super.key});

  static const _steps = [
    (Icons.accessibility_new_rounded, 'Whole body in view',
        'Keep the entire body, especially both legs and feet, visible for the whole walk.'),
    (Icons.camera_alt_outlined, 'Side-on, stable camera',
        'Place the phone on a tripod or steady surface at about hip height, perpendicular '
            'to the walking path, 3–4 m away. Do not follow the person with the phone.'),
    (Icons.light_mode_outlined, 'Good, even lighting',
        'Avoid strong backlight (e.g. a bright window behind the person) and dark rooms.'),
    (Icons.do_not_step_rounded, 'Clear walkway',
        'Remove obstacles and make sure nobody walks through the recording area.'),
    (Icons.straighten_rounded, 'Same set-up every time',
        'Use the same camera position, distance and walkway for repeated recordings.'),
    (Icons.timer_outlined, 'Short, natural walk',
        'Record 8–20 seconds of comfortable walking across the frame, including several steps.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Before you record')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
          for (final (icon, title, body) in _steps) ...[
            InfoCard(icon: icon, title: title, body: body),
            const SizedBox(height: 10),
          ],
          const SectionHeader('Why this matters'),
          Text(
            'The app sees a flat 2D image. Camera position, perspective, lighting and '
            'one leg hiding the other (self-occlusion) all change what it can measure. '
            'Step timing in this version is designed for a side-on view; when the person '
            'walks towards or away from the camera, left/right step events cannot be '
            'separated reliably and will be reported as unavailable rather than guessed.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => context.push('/input'),
            child: const Text('Continue'),
          ),
        ]),
      ),
    );
  }
}
