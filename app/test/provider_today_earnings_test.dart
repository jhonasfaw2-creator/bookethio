import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_earnings_screen.dart';
import 'package:ethio_booking/screens/provider_today_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Thursday 10 December 2026, 3 pm.
final DateTime now = DateTime(2026, 12, 10, 15);

const business = ProviderBusinessModel(
  id: 'b',
  name: 'Test Barber',
  category: CategoryModel(
    id: 'barber',
    titleEn: 'Barber',
    titleAm: 'ፀጉር',
    icon: Icons.content_cut,
  ),
  area: 'Bole',
  isVerified: false,
  rating: 0,
  reviewCount: 0,
  openTime: 9,
  closeTime: 18,
);

ProviderAppointmentModel appt(
  String id,
  String name,
  DateTime start,
  ProviderAppointmentStatus status, {
  double deposit = 0,
}) => ProviderAppointmentModel(
  id: id,
  reference: 'BE-AB$id',
  customerName: name,
  customerPhone: '+251900000000',
  serviceName: 'Haircut',
  start: start,
  durationMinutes: 30,
  priceETB: 300,
  status: status,
  depositPaidETB: deposit,
);

Widget today(List<ProviderAppointmentModel> list) => MaterialApp(
  home: ProviderTodayScreen(
    business: business,
    appointments: list,
    onAdvance: (a, s, {String? reason}) async => a,
    onSetAccepting: (_) async {},
    onRefresh: () async {},
    onOpenAppointment: (_) {},
    clock: () => now,
  ),
);

void main() {
  group('Today', () {
    testWidgets('sorts the day into requests, next up and earlier', (
      tester,
    ) async {
      await tester.pumpWidget(
        today([
          appt(
            '1',
            'Hana',
            DateTime(2026, 12, 10, 17),
            ProviderAppointmentStatus.pending,
          ),
          appt(
            '2',
            'Abel',
            DateTime(2026, 12, 10, 16),
            ProviderAppointmentStatus.confirmed,
            deposit: 30,
          ),
          appt(
            '3',
            'Sara',
            DateTime(2026, 12, 10, 10),
            ProviderAppointmentStatus.completed,
          ),
        ]),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Requests'), findsOneWidget);
      expect(find.text('Next up'), findsOneWidget);
      expect(find.text('Earlier'), findsOneWidget);
      expect(find.textContaining('Hana'), findsWidgets);
      expect(find.textContaining('Abel'), findsWidgets);
    });

    testWidgets('a booking past its start asks whether they came', (
      tester,
    ) async {
      await tester.pumpWidget(
        today([
          appt(
            '4',
            'Liya',
            DateTime(2026, 12, 10, 14, 50),
            ProviderAppointmentStatus.confirmed,
            deposit: 30,
          ),
        ]),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Did they come?'), findsOneWidget);
      // 10 minutes after the start: no-show opens at 15.
      expect(find.textContaining('No-show is possible from'), findsOneWidget);
    });

    testWidgets('check in waits until 15 minutes before the start', (
      tester,
    ) async {
      await tester.pumpWidget(
        today([
          appt(
            '5',
            'Meron',
            DateTime(2026, 12, 10, 16),
            ProviderAppointmentStatus.confirmed,
          ),
        ]),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('Check in opens at'), findsOneWidget);
    });
  });

  group('Earnings', () {
    final Map<String, dynamic> week = <String, dynamic>{
      'range': 'week',
      'totalETB': 135,
      'bars': <Map<String, dynamic>>[
        <String, dynamic>{
          'label': 'Mon',
          'from': '2026-12-07',
          'amountETB': 90,
        },
        <String, dynamic>{
          'label': 'Tue',
          'from': '2026-12-08',
          'amountETB': 45,
        },
        for (final String d in <String>['Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
          <String, dynamic>{'label': d, 'from': '2026-12-09', 'amountETB': 0},
      ],
      'recent': <Map<String, dynamic>>[
        <String, dynamic>{
          'bookingId': 'b1',
          'reference': 'BE-1',
          'customerName': 'Dawit Bekele',
          'serviceName': 'Beard trim',
          'status': 'NO_SHOW',
          'startsAt': '2026-12-08T08:00:00.000Z',
          'paidAt': '2026-12-08T06:00:00.000Z',
          'shareETB': 45,
        },
      ],
    };

    test('reads the server summary', () {
      final s = EarningsSummary.fromApi(week);
      expect(s.total, 135);
      expect(s.bars, hasLength(7));
      expect(s.bars.first.amountETB, 90);
      expect(s.recent.single.customerName, 'Dawit Bekele');
      expect(s.recent.single.shareETB, 45);
    });

    testWidgets('shows the total, the payout ask and kept no-shows', (
      tester,
    ) async {
      final List<bool> asked = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderEarningsScreen(
            load: ({required bool month}) async {
              asked.add(month);
              return EarningsSummary.fromApi(week);
            },
            loadPayout: () async =>
                const PayoutInfo(available: true, ready: false),
            onOpenPayout: () {},
            clock: () => now,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(asked, <bool>[false]);
      expect(find.text('ETB 135'), findsOneWidget);
      expect(find.textContaining('waiting for you'), findsOneWidget);
      expect(find.text('No-show, deposit kept'), findsOneWidget);

      await tester.tap(find.text('This month'));
      await tester.pump(const Duration(seconds: 1));
      expect(asked, <bool>[false, true]);
    });
  });
}
