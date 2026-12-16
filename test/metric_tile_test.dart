import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/models/metric_value.dart';
import 'package:gaittwin_zero/shared/widgets/metric_tile.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pump(WidgetTester t, MetricValue m) => t.pumpWidget(MaterialApp(
    home: Scaffold(body: MetricTile(label: 'Cadence', metric: m, digits: 1))));

void main() {
  testWidgets('available metric shows value, class, spread and n', (t) async {
    await pump(
        t,
        const MetricValue(
            value: 104.24, unit: 'steps/min', metricClass: MetricClass.estimated, n: 13, sd: 4.1));
    expect(find.text('104.2 steps/min'), findsOneWidget);
    expect(find.text('Estimated'), findsOneWidget);
    expect(find.textContaining('n = 13'), findsOneWidget);
  });

  testWidgets('unavailable metric shows a dash and the reason, never zero', (t) async {
    await pump(t, const MetricValue.unavailable('steps/min', 'only 2 valid step interval(s)'));
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.textContaining('only 2 valid'), findsOneWidget);
    expect(find.textContaining('0.0'), findsNothing);
  });
}
