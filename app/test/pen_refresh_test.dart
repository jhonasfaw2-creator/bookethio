import 'package:ethio_booking/design_system/widgets/pen_loader.dart';
import 'package:ethio_booking/widgets/pen_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<int> pull(WidgetTester tester, double by) async {
    int refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PenRefresh(
            onRefresh: () async {
              refreshes++;
              await Future<void>.delayed(const Duration(milliseconds: 300));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: <Widget>[
                for (int i = 0; i < 30; i++) ListTile(title: Text('Row $i')),
              ],
            ),
          ),
        ),
      ),
    );
    final TestGesture g = await tester.startGesture(
      tester.getCenter(find.text('Row 1')),
    );
    for (int i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, by / 10));
      await tester.pump();
    }
    if (by > 100) expect(find.byType(PenMark), findsOneWidget);
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    return refreshes;
  }

  testWidgets('a long pull writes the B and refreshes', (tester) async {
    expect(await pull(tester, 400), 1);
    expect(find.byType(PenMark), findsNothing);
  });

  testWidgets('a short pull does not refresh', (tester) async {
    expect(await pull(tester, 60), 0);
  });
}
