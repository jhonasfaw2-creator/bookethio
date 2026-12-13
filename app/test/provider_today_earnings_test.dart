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
    onAdvance: (a, s) async => a,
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
    final list = [
      // Monday of this week, kept: 90% of 100.
      appt(
        'a',
        'A',
        DateTime(2026, 12, 7, 10),
        ProviderAppointmentStatus.completed,
        deposit: 100,
      ),
      // Today, no-show: the business keeps its share.
      appt(
        'b',
        'B',
        DateTime(2026, 12, 10, 11),
        ProviderAppointmentStatus.noShow,
        deposit: 50,
      ),
      // Cancelled: left out.
      appt(
        'c',
        'C',
        DateTime(2026, 12, 9, 11),
        ProviderAppointmentStatus.cancelled,
        deposit: 40,
      ),
      // Last week: outside the week, inside the month.
      appt(
        'd',
        'D',
        DateTime(2026, 12, 2, 11),
        ProviderAppointmentStatus.completed,
        deposit: 200,
      ),
      // Last month: left out of both.
      appt(
        'e',
        'E',
        DateTime(2026, 11, 28, 11),
        ProviderAppointmentStatus.completed,
        deposit: 500,
      ),
    ];

    test('week sums the share after the 10% fee, by day', () {
      final s = EarningsSummary.week(list, now);
      expect(s.bars, hasLength(7));
      expect(s.bars[0].amountETB, closeTo(90, 0.001));
      expect(s.bars[3].amountETB, closeTo(45, 0.001));
      expect(s.bars[2].amountETB, 0);
      expect(s.total, closeTo(135, 0.001));
    });

    test('month uses four spans and skips other months', () {
      final s = EarningsSummary.month(list, now);
      expect(s.bars.map((b) => b.label), ['1–7', '8–14', '15–21', '22–31']);
      expect(s.bars[0].amountETB, closeTo(180 + 90, 0.001));
      expect(s.bars[1].amountETB, closeTo(45, 0.001));
      expect(s.total, closeTo(315, 0.001));
      expect(s.recent.first.id, 'b');
    });

    testWidgets('shows the total and asks for a payout account', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderEarningsScreen(
            appointments: list,
            loadPayout: () async =>
                const PayoutInfo(available: true, ready: false),
            onOpenPayout: () {},
            clock: () => now,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Earnings'), findsOneWidget);
      expect(find.textContaining('waiting for you'), findsOneWidget);
    });
  });
}
