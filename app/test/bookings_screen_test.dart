import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/screens/bookings_screen.dart';
import 'package:flutter/material.dart';
import 'package:ethio_booking/design_system/bota_icons.dart';
import 'package:flutter_test/flutter_test.dart';

/// It is Saturday 12 December 2026, 9:41, as in the prototype.
final DateTime _now = DateTime(2026, 12, 12, 9, 41);

String _iso(DateTime t) => t.toIso8601String();

CustomerBookingModel _b(
  String id,
  String status,
  DateTime at, {
  String name = 'Abebe Barbershop',
  String service = 'Haircut',
  Map<String, dynamic>? deposit,
  bool canReview = false,
}) => CustomerBookingModel.fromApi(<String, dynamic>{
  'id': id,
  'reference': 'BE-${id.toUpperCase()}',
  'status': status,
  'scheduledAt': _iso(at),
  'priceETB': 350,
  'canReview': canReview,
  'provider': <String, dynamic>{
    'id': 'p-$id',
    'name': name,
    'location': 'Bole',
  },
  'service': <String, dynamic>{
    'id': 's-$id',
    'name': service,
    'durationMinutes': 60,
  },
  'deposit': deposit,
});

Map<String, dynamic> _dep({
  bool paid = true,
  DateTime? payBy,
  required DateTime freeUntil,
  bool canMove = true,
  Map<String, dynamic>? refund,
  Map<String, dynamic>? noShow,
}) => <String, dynamic>{
  'amountETB': 100,
  'payAtBusinessETB': 250,
  'payBy': payBy == null ? null : _iso(payBy),
  'paid': paid,
  'freeCancelUntil': _iso(freeUntil),
  'canMove': canMove,
  'refund': refund,
  'noShow': noShow,
};

List<CustomerBookingModel> _sample() => <CustomerBookingModel>[
  _b(
    'held',
    'awaiting_payment',
    DateTime(2026, 12, 12, 16),
    name: 'Tsion Car Wash',
    service: 'Full wash',
    deposit: _dep(
      paid: false,
      payBy: _now.add(const Duration(minutes: 12, seconds: 40)),
      freeUntil: DateTime(2026, 12, 11, 16),
      canMove: false,
    ),
  ),
  _b(
    'next',
    'confirmed',
    DateTime(2026, 12, 13, 9),
    deposit: _dep(freeUntil: DateTime(2026, 12, 12, 21)),
  ),
  _b(
    'later',
    'confirmed',
    DateTime(2026, 12, 18, 15, 30),
    name: 'Hiwot Dental Clinic',
    service: 'Check-up',
  ),
  _b(
    'done',
    'completed',
    DateTime(2026, 11, 28, 14),
    name: 'Kidist Nail Studio',
    service: 'Gel nails',
    canReview: true,
  ),
  _b(
    'noshow',
    'completed',
    DateTime(2026, 12, 11, 16),
    name: 'Mekdes Tutoring',
    deposit: _dep(
      freeUntil: DateTime(2026, 12, 10, 16),
      noShow: <String, dynamic>{
        'disputeBy': _iso(DateTime(2026, 12, 12, 16)),
        'canDispute': true,
      },
    ),
  ),
  _b(
    'gone',
    'cancelled',
    DateTime(2026, 11, 6, 10),
    name: 'Bethel Eye Clinic',
    deposit: _dep(
      freeUntil: DateTime(2026, 11, 5, 10),
      refund: <String, dynamic>{'amountETB': 100, 'status': 'done'},
    ),
  ),
];

Future<void> _pump(
  WidgetTester tester,
  List<CustomerBookingModel> list, {
  VoidCallback? onFindPlace,
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: BookingsScreen(
        load: () async => list,
        clock: () => _now,
        onFindPlace: onFindPlace,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Upcoming: held on top, the next visit large, the rest later', (
    tester,
  ) async {
    await _pump(tester, _sample());

    expect(find.text('Finish paying to keep this time'), findsOneWidget);
    expect(find.text('12:40'), findsOneWidget);
    expect(find.text('Pay ETB 100'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Tomorrow, 9:00 AM'), findsOneWidget);
    expect(find.text('Bole · deposit paid ETB 100'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('in 6 days'), findsOneWidget);
    // Three upcoming: the count sits on the Upcoming pill.
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('Past: stars to rate, a no-show to dispute, a refund', (
    tester,
  ) async {
    await _pump(tester, _sample());
    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();

    expect(find.text('Rate your visit'), findsOneWidget);
    expect(find.bySemanticsLabel('4 stars'), findsOneWidget);
    expect(find.text('No-show'), findsOneWidget);
    expect(find.text('I was there'), findsOneWidget);
    expect(find.text('Cancelled · ETB 100 refunded'), findsOneWidget);
    expect(find.text('Finish paying to keep this time'), findsNothing);
  });

  testWidgets('a star in the list opens the review with that many', (
    tester,
  ) async {
    await _pump(tester, _sample());
    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('4 stars'));
    await tester.pumpAndSettle();

    expect(find.text('How was Kidist Nail Studio?'), findsOneWidget);
    expect(find.byIcon(BotaIcons.starFill), findsNWidgets(4));
  });

  testWidgets('empty: one line and Find a place', (tester) async {
    int found = 0;
    await _pump(
      tester,
      const <CustomerBookingModel>[],
      onFindPlace: () {
        found++;
      },
    );

    expect(find.text('No upcoming bookings'), findsOneWidget);
    await tester.tap(find.text('Find a place'));
    expect(found, 1);
  });

  testWidgets('the booking page shows the code, free cancelling and money', (
    tester,
  ) async {
    await _pump(tester, _sample());
    await tester.tap(find.text('Tomorrow, 9:00 AM'));
    await tester.pumpAndSettle();

    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('BE-NEXT'), findsOneWidget);
    expect(find.text('Show this at the business'), findsOneWidget);
    expect(find.textContaining('Free cancelling for'), findsOneWidget);
    expect(find.text('Deposit, paid with Chapa'), findsOneWidget);
    expect(find.text('You can move a paid booking once.'), findsOneWidget);

    // Cancel says what happens to the money before anything is sent.
    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(find.textContaining('comes back through Chapa'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this booking?'), findsNothing);
  });

  testWidgets('after free cancelling ends, Move explains why it is off', (
    tester,
  ) async {
    final List<CustomerBookingModel> list = <CustomerBookingModel>[
      _b(
        'late',
        'confirmed',
        DateTime(2026, 12, 12, 15),
        deposit: _dep(freeUntil: DateTime(2026, 12, 11, 15), canMove: false),
      ),
    ];
    await _pump(tester, list);
    await tester.tap(find.text('Today, 3:00 PM'));
    await tester.pumpAndSettle();

    expect(find.text('Free cancelling has ended. '), findsNothing);
    expect(find.textContaining('Free cancelling has ended.'), findsOneWidget);
    expect(
      find.text('Moving is possible until free cancelling ends.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('goes to Abebe Barbershop. You won'),
      findsOneWidget,
    );
  });
}
