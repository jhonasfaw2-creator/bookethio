import 'package:ethio_booking/widgets/chair_count_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<int>> _pump(WidgetTester tester, int start) async {
  final changes = <int>[];
  int value = start;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ChairCountField(
            value: value,
            onChanged: (v) {
              changes.add(v);
              setState(() => value = v);
            },
          ),
        ),
      ),
    ),
  );
  return changes;
}

void main() {
  testWidgets('shows the count and explains what it means', (tester) async {
    await _pump(tester, 2);
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('at the same time'), findsOneWidget);
  });

  testWidgets('plus and minus change it', (tester) async {
    final changes = await _pump(tester, 2);
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    await tester.tap(find.byTooltip('One fewer'));
    await tester.pump();
    expect(changes, [3, 2]);
  });

  testWidgets('never goes below 1', (tester) async {
    final changes = await _pump(tester, 1);
    await tester.tap(find.byTooltip('One fewer'));
    await tester.pump();
    expect(changes, isEmpty);
  });

  testWidgets('never goes above 50', (tester) async {
    final changes = await _pump(tester, 50);
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    expect(changes, isEmpty);
  });
}
