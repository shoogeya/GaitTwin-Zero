import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/app/providers.dart';
import 'package:gaittwin_zero/core/storage/session_repository.dart';
import 'package:gaittwin_zero/features/session_results/session_screen.dart';
import 'package:gaittwin_zero/features/session_results/step_chart.dart';
import 'package:gaittwin_zero/shared/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'support/analysed_sessions.dart';
import 'support/synthetic_gait.dart';

void main() {
  final a = analysedSession('a', SyntheticGait(), at: DateTime.utc(2026, 12, 1));
  final b = analysedSession('b', SyntheticGait(strideSeconds: 1.0, seed: 3),
      at: DateTime.utc(2026, 12, 2));

  Future<void> pump(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider('a').overrideWith((ref) async => a),
        sessionsProvider.overrideWith((ref) async => ListResult([b, a], const [])),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: child),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('session report shows stored metrics and the step chart', (t) async {
    await pump(t, const SessionScreen(sessionId: 'a'));
    final cadence = a.gaitMetrics.cadenceStepsPerMinute.value!;
    expect(find.text(cadence.toStringAsFixed(0)), findsOneWidget); // summary card
    expect(find.text('Good data quality'), findsWidgets);
    await t.scrollUntilVisible(find.byType(StepIntervalChart), 400);
    expect(find.byType(StepIntervalChart), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
