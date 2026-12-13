import 'package:ethio_booking/screens/help_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget screen) =>
      tester.pumpWidget(MaterialApp(home: screen));

  testWidgets(
    'customers get booking answers and an honest note while support email is pending',
    (tester) async {
      await show(tester, const HelpScreen(supportEmail: null));
      expect(find.text('How do I cancel or move a booking?'), findsOneWidget);
      expect(find.textContaining('being set up'), findsOneWidget);
      expect(find.text('Email support'), findsNothing);
    },
  );

  testWidgets('businesses get business answers', (tester) async {
    await show(tester, const HelpScreen(forBusiness: true, supportEmail: null));
    expect(
      find.text('Why does my business say Waiting for review?'),
      findsOneWidget,
    );
  });

  testWidgets('once the support email exists, people can write to it', (
    tester,
  ) async {
    await show(tester, const HelpScreen(supportEmail: 'help@example.com'));
    expect(find.text('Email support'), findsOneWidget);
    expect(find.text('help@example.com'), findsOneWidget);
  });
}
