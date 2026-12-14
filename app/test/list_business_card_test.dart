import 'package:ethio_booking/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the Home card opens the business sign-up or closes', (
    tester,
  ) async {
    int opened = 0;
    int closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListBusinessCard(
            onTap: () => opened++,
            onClose: () => closed++,
          ),
        ),
      ),
    );
    expect(find.text('Have a business?'), findsOneWidget);
    await tester.tap(find.text('List your business'));
    expect(opened, 1);
    await tester.tap(find.byTooltip('Close'));
    expect(closed, 1);
    expect(opened, 1);
  });
}
