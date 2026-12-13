import 'package:ethio_booking/widgets/edit_name_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String?> _open(WidgetTester tester, String typed) async {
  String? result = 'not closed';
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showEditNameSheet(context, initialName: 'Selam');
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.enterText(find.byType(TextField), typed);
  await tester.tap(find.text('Save'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return result;
}

void main() {
  testWidgets('saves a trimmed name', (tester) async {
    expect(await _open(tester, '  Selam Tesfaye '), 'Selam Tesfaye');
  });

  testWidgets('refuses a name shorter than 2 characters, as the server does', (
    tester,
  ) async {
    expect(await _open(tester, 'S'), 'not closed');
    expect(find.text('Use 2 to 60 characters.'), findsOneWidget);
  });
}
