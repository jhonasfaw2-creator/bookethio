import 'package:ethio_booking/models/provider_booking_rules.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderAppointmentModel _appt(
  ProviderAppointmentStatus status,
  DateTime start,
) => ProviderAppointmentModel(
  id: 'a',
  customerName: 'Abebe',
  customerPhone: '+251911223344',
  serviceName: 'Haircut',
  start: start,
  durationMinutes: 30,
  priceETB: 300,
  status: status,
);

void main() {
  group('every status lands in exactly one tab', () {
    test('requests are only pending ones', () {
      expect(
        ProviderAppointmentStatus.pending.group,
        ProviderBookingGroup.requests,
      );
    });

    test('in progress is still upcoming, not a request', () {
      expect(
        ProviderAppointmentStatus.confirmed.group,
        ProviderBookingGroup.upcoming,
      );
      expect(
        ProviderAppointmentStatus.inProgress.group,
        ProviderBookingGroup.upcoming,
      );
    });

    test('a no-show is done, not a request', () {
      expect(
        ProviderAppointmentStatus.completed.group,
        ProviderBookingGroup.done,
      );
      expect(ProviderAppointmentStatus.noShow.group, ProviderBookingGroup.done);
    });

    test('cancelled, declined and expired are cancelled', () {
      for (final s in [
        ProviderAppointmentStatus.cancelled,
        ProviderAppointmentStatus.declined,
        ProviderAppointmentStatus.expired,
      ]) {
        expect(s.group, ProviderBookingGroup.cancelled, reason: s.name);
      }
    });
  });

  group('actions follow the server rules', () {
    final start = DateTime(2026, 12, 14, 10);

    test('a request can be accepted or declined at any time', () {
      for (final now in [
        start.subtract(const Duration(days: 2)),
        start.add(const Duration(hours: 1)),
      ]) {
        expect(_appt(ProviderAppointmentStatus.pending, start).actionsAt(now), [
          ProviderAction.decline,
          ProviderAction.accept,
        ]);
      }
    });

    test('confirmed, long before the start: only cancel', () {
      expect(
        _appt(
          ProviderAppointmentStatus.confirmed,
          start,
        ).actionsAt(start.subtract(const Duration(hours: 1))),
        [ProviderAction.cancel],
      );
    });

    test('confirmed, within 15 minutes of the start: cancel or start', () {
      expect(
        _appt(
          ProviderAppointmentStatus.confirmed,
          start,
        ).actionsAt(start.subtract(const Duration(minutes: 15))),
        [ProviderAction.cancel, ProviderAction.start],
      );
    });

    test('confirmed, at the start: start or complete; no-show not yet', () {
      expect(
        _appt(ProviderAppointmentStatus.confirmed, start).actionsAt(start),
        [ProviderAction.start, ProviderAction.complete],
      );
    });

    test('confirmed, 15 minutes after the start: no-show too', () {
      expect(
        _appt(
          ProviderAppointmentStatus.confirmed,
          start,
        ).actionsAt(start.add(const Duration(minutes: 15))),
        [ProviderAction.noShow, ProviderAction.start, ProviderAction.complete],
      );
    });

    test('in progress: complete, once the start time has come', () {
      final a = _appt(ProviderAppointmentStatus.inProgress, start);
      expect(a.actionsAt(start.subtract(const Duration(minutes: 5))), isEmpty);
      expect(a.actionsAt(start), [ProviderAction.complete]);
    });

    test('finished bookings have no actions', () {
      for (final s in [
        ProviderAppointmentStatus.completed,
        ProviderAppointmentStatus.noShow,
        ProviderAppointmentStatus.cancelled,
        ProviderAppointmentStatus.declined,
        ProviderAppointmentStatus.expired,
      ]) {
        expect(_appt(s, start).actionsAt(start), isEmpty, reason: s.name);
      }
    });

    test('each action sends the status the server expects', () {
      expect(ProviderAction.accept.target, ProviderAppointmentStatus.confirmed);
      expect(ProviderAction.decline.target, ProviderAppointmentStatus.declined);
      expect(ProviderAction.start.target, ProviderAppointmentStatus.inProgress);
      expect(
        ProviderAction.complete.target,
        ProviderAppointmentStatus.completed,
      );
      expect(ProviderAction.noShow.target, ProviderAppointmentStatus.noShow);
      expect(ProviderAction.cancel.target, ProviderAppointmentStatus.cancelled);
    });
  });

  group('day label', () {
    final now = DateTime(2026, 12, 10, 15);

    test('today and tomorrow by name', () {
      expect(dayLabel(DateTime(2026, 12, 10, 17, 30), now), 'Today');
      expect(dayLabel(DateTime(2026, 12, 11, 9), now), 'Tomorrow');
      expect(dayLabel(DateTime(2026, 12, 9, 9), now), 'Yesterday');
    });

    test('other days as weekday, month and day', () {
      expect(dayLabel(DateTime(2026, 12, 14, 9), now), 'Mon, Dec 14');
    });
  });

  test('an empty name still gives an initial', () {
    final a = _appt(
      ProviderAppointmentStatus.pending,
      DateTime(2026),
    ).copyWith(customerName: '');
    expect(a.customerInitial, '?');
  });
}
