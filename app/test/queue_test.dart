import 'package:ethio_booking/models/service_model.dart';
import 'package:ethio_booking/widgets/business_line_panel.dart';
import 'package:ethio_booking/widgets/queue_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ServiceModel _cut = ServiceModel(
  id: 's1',
  name: 'Haircut',
  durationMinutes: 30,
  description: null,
  priceETB: 200,
);

class _Line implements LineApi {
  bool open = true;
  LinePlace? mine;
  @override
  Future<LineView> view(String businessId) async =>
      LineView(open: open, waiting: 2, waitMinutes: 60);
  @override
  Future<List<LinePlace>> myPlaces() async =>
      mine == null ? const <LinePlace>[] : <LinePlace>[mine!];
  @override
  Future<LinePlace> join(String businessId, String serviceId) async =>
      mine = LinePlace(
        entryId: 'e1',
        businessId: businessId,
        businessName: 'Abebe',
        serviceName: 'Haircut',
        called: false,
        position: 3,
        waitMinutes: 60,
      );
  @override
  Future<void> leave(String entryId) async => mine = null;
}

class _Panel implements BusinessLineApi {
  final List<String> done = <String>[];
  List<LinePerson> people = <LinePerson>[
    LinePerson(
      id: 'e1',
      name: 'Abel',
      serviceName: 'Haircut',
      minutes: 30,
      called: false,
      joinedAt: DateTime(2026, 12, 14, 9),
    ),
  ];
  @override
  Future<(bool, List<LinePerson>)> load() async => (true, people);
  @override
  Future<(bool, List<LinePerson>)> setOpen(bool open) async => (open, people);
  @override
  Future<(bool, List<LinePerson>)> act(String id, String action) async {
    done.add(action);
    if (action != 'call') people = <LinePerson>[];
    return (true, people);
  }
}

void main() {
  test('waits and places read naturally', () {
    expect(waitLabel(0), 'next');
    expect(waitLabel(40), 'about 40 min');
    expect(waitLabel(70), 'about 1 h 10');
    expect(ordinal(1), '1st');
    expect(ordinal(12), '12th');
    expect(ordinal(23), '23rd');
  });

  testWidgets('join the line, see your place, leave it', (tester) async {
    final _Line api = _Line();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QueueCard(
            businessId: 'b1',
            services: const <ServiceModel>[_cut],
            api: api,
            signedIn: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 waiting · about 1 h'), findsOneWidget);
    await tester.tap(find.text('Join the line'));
    await tester.pumpAndSettle();
    expect(find.text("You're 3rd in line"), findsOneWidget);
    await tester.tap(find.text('Leave the line'));
    await tester.pumpAndSettle();
    expect(find.text('Join the line'), findsOneWidget);
  });

  testWidgets('a closed line shows nothing', (tester) async {
    final _Line api = _Line()..open = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QueueCard(
            businessId: 'b1',
            services: const <ServiceModel>[_cut],
            api: api,
            signedIn: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Join the line'), findsNothing);
  });

  testWidgets('the business calls and seats the next person', (tester) async {
    final _Panel api = _Panel();
    int seated = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BusinessLinePanel(api: api, onSeated: () => seated++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1. Abel'), findsOneWidget);
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seat'));
    await tester.pumpAndSettle();
    expect(api.done, <String>['call', 'seat']);
    expect(seated, 1);
    expect(find.text('On. Nobody waiting yet.'), findsOneWidget);
  });
}
