import 'package:ethio_booking/models/provider_insights.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderAppointmentModel _appt(
  DateTime start,
  ProviderAppointmentStatus status,
  double price,
) => ProviderAppointmentModel(
  id: '${start.toIso8601String()}-$status',
  customerName: 'Selam',
  customerPhone: '+251911000010',
  serviceName: 'Haircut',
  start: start,
  durationMinutes: 30,
  priceETB: price,
  status: status,
);

void main() {
  final now = DateTime(2026, 12, 9, 12);

  test(
    'this month: bookings, earnings from completed visits, and what was lost',
    () {
      final insights = ProviderInsights.from([
        _appt(
          DateTime(2026, 12, 2, 10),
          ProviderAppointmentStatus.completed,
          250,
        ),
        _appt(
          DateTime(2026, 12, 3, 10),
          ProviderAppointmentStatus.completed,
          300,
        ),
        _appt(
          DateTime(2026, 12, 4, 10),
          ProviderAppointmentStatus.cancelled,
          500,
        ),
        _appt(DateTime(2026, 12, 5, 10), ProviderAppointmentStatus.noShow, 200),
        _appt(
          DateTime(2026, 12, 20, 10),
          ProviderAppointmentStatus.confirmed,
          400,
        ),
        _appt(
          DateTime(2026, 11, 28, 10),
          ProviderAppointmentStatus.completed,
          999,
        ),
      ], now: now);

      expect(insights.bookingsThisMonth, 5);
      expect(insights.completedThisMonth, 2);
      expect(insights.earnedThisMonthETB, 550);
      expect(insights.cancelledOrNoShowThisMonth, 2);
      expect(insights.upcoming, 1);
    },
  );

  test('no bookings yet', () {
    final insights = ProviderInsights.from(const [], now: now);
    expect(insights.bookingsThisMonth, 0);
    expect(insights.earnedThisMonthETB, 0);
  });
}
