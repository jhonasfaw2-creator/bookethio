import 'package:ethio_booking/widgets/load_then_show.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Retry after a failed load asks again and shows the result', (
    tester,
  ) async {
    var calls = 0;
    Future<String> load() async {
      calls++;
      if (calls == 1) throw Exception('offline');
      return 'Selam Salon';
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LoadThenShow<String>(
          load: load,
          failure: 'Could not load this business.',
          builder: (_, name) => Text(name),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load this business.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Selam Salon'), findsOneWidget);
  });

  testWidgets('a rebuild does not load again', (tester) async {
    var calls = 0;
    final key = GlobalKey<State>();
    Widget app() => MaterialApp(
      home: LoadThenShow<int>(
        key: key,
        load: () async => ++calls,
        failure: 'x',
        builder: (_, n) => Text('$n'),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(calls, 1);
  });
}
