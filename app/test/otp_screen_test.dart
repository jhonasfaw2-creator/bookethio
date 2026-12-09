import 'package:ethio_booking/screens/auth/otp_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(WidgetTester tester, {required bool mockDelivery}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: OtpScreen(phoneE164: '+251911223344', mockDelivery: mockDelivery),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a real SMS shows no test-mode hint and no made-up code', (
    tester,
  ) async {
    await _show(tester, mockDelivery: false);
    expect(find.textContaining('123456'), findsNothing);
    expect(find.textContaining('Test mode'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('test mode says no SMS was sent', (tester) async {
    await _show(tester, mockDelivery: true);
    expect(find.textContaining('Test mode'), findsOneWidget);
    expect(find.textContaining('123456'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
