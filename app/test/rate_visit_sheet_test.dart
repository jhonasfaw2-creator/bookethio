import 'package:ethio_booking/widgets/rate_visit_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<Object?>> _open(WidgetTester tester) async {
  final answer = <Object?>['open'];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer[0] = await showRateVisitSheet(
                context,
                businessName: 'Abebe Barber',
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return answer;
}

void main() {
  testWidgets('Send needs stars first', (tester) async {
    final answer = await _open(tester);
    expect(find.text('How was Abebe Barber?'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(answer.single, 'open');
  });

  testWidgets('sends the stars and a trimmed comment', (tester) async {
    final answer = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('star-4')));
    await tester.enterText(find.byType(TextField), '  Great fade  ');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final rating = answer.single! as VisitRating;
    expect(rating.stars, 4);
    expect(rating.comment, 'Great fade');
  });

  testWidgets('a comment is optional', (tester) async {
    final answer = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('star-5')));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final rating = answer.single! as VisitRating;
    expect(rating.stars, 5);
    expect(rating.comment, isNull);
  });
}
