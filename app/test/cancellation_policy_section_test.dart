import 'package:ethio_booking/widgets/cancellation_policy_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('always states the free-cancellation rule', (tester) async {
    await tester.pumpWidget(host(const CancellationPolicySection()));
    expect(find.text('Cancellation policy'), findsOneWidget);
    expect(find.text(freeCancellationRule), findsOneWidget);
    expect(find.text('From the business'), findsNothing);
  });

  testWidgets('adds the business\'s own words when it wrote some', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const CancellationPolicySection(
          businessPolicy: '  Please come 10 minutes early.  ',
        ),
      ),
    );
    expect(find.text('From the business'), findsOneWidget);
    expect(find.text('Please come 10 minutes early.'), findsOneWidget);
  });

  testWidgets('a blank policy counts as none', (tester) async {
    await tester.pumpWidget(
      host(const CancellationPolicySection(businessPolicy: '   ')),
    );
    expect(find.text('From the business'), findsNothing);
  });
}
