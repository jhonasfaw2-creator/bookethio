import 'package:ethio_booking/widgets/delete_account_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the dialog; [answer] holds what it closed with ('open' until then).
Future<List<Object?>> _open(
  WidgetTester tester, {
  bool ownsBusiness = false,
}) async {
  final answer = <Object?>['open'];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            answer[0] = await showDialog<bool>(
              context: context,
              builder: (_) => DeleteAccountDialog(ownsBusiness: ownsBusiness),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return answer;
}

void main() {
  testWidgets('Delete only works after typing DELETE', (tester) async {
    final answer = await _open(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(answer.single, 'open');

    await tester.enterText(find.byType(TextField), ' delete ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(answer.single, true);
  });

  testWidgets('Cancel keeps the account', (tester) async {
    final answer = await _open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer.single, isNot(true));
  });

  testWidgets('a customer is told about bookings, not a business', (
    tester,
  ) async {
    await _open(tester);
    expect(
      find.textContaining('upcoming bookings will be cancelled'),
      findsOneWidget,
    );
    expect(find.textContaining('Your business'), findsNothing);
  });

  testWidgets('a business owner is told the business goes too', (tester) async {
    await _open(tester, ownsBusiness: true);
    expect(
      find.textContaining('Your business will be removed'),
      findsOneWidget,
    );
  });
}
