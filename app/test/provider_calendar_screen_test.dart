import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_calendar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _today = DateTime(2026, 12, 10);

ProviderAppointmentModel _appointment(String name, DateTime start) =>
    ProviderAppointmentModel.fromApi({
      'id': 'b-$name',
      'reference': 'BE-7KQ2MX',
      'customerName': name,
      'customerPhone': '+251911000010',
      'serviceName': 'Haircut',
      'start': start.toUtc().toIso8601String(),
      'durationMinutes': 30,
      'priceETB': 250,
      'status': 'CONFIRMED',
      'notes': null,
    });

List<ProviderDayScheduleModel> _days() => <ProviderDayScheduleModel>[
  ProviderDayScheduleModel(
    date: _today,
    appointments: [_appointment('Selam', _today.add(const Duration(hours: 9)))],
  ),
  ProviderDayScheduleModel(
    date: _today.add(const Duration(days: 1)),
    appointments: const [],
  ),
];

Future<void> _show(
  WidgetTester tester, {
  int selected = 0,
  ValueChanged<int>? onSelectDay,
  VoidCallback? onManageHours,
  ValueChanged<ProviderAppointmentModel>? onOpenAppointment,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ProviderCalendarScreen(
        days: _days(),
        selectedIndex: selected,
        onSelectDay: onSelectDay ?? (_) {},
        onOpenAppointment: onOpenAppointment ?? (_) {},
        onManageHours: onManageHours ?? () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("shows the selected day's real bookings, nothing invented", (
    tester,
  ) async {
    await _show(tester);
    expect(find.text('Selam'), findsOneWidget);
    expect(find.textContaining('Abebech'), findsNothing);
    expect(find.textContaining('Lunch'), findsNothing);
  });

  testWidgets('a day with no bookings says so', (tester) async {
    await _show(tester, selected: 1);
    expect(find.text('Selam'), findsNothing);
    expect(find.text('No bookings this day'), findsOneWidget);
  });

  testWidgets('tapping a day and a booking reports them', (tester) async {
    int? picked;
    ProviderAppointmentModel? opened;
    await _show(
      tester,
      onSelectDay: (i) => picked = i,
      onOpenAppointment: (a) => opened = a,
    );
    await tester.tap(find.text('11'));
    expect(picked, 1);
    await tester.tap(find.text('Selam'));
    expect(opened?.customerName, 'Selam');
  });

  testWidgets('Opening hours opens the real availability editor', (
    tester,
  ) async {
    var opened = false;
    await _show(tester, onManageHours: () => opened = true);
    await tester.tap(find.text('Opening hours'));
    expect(opened, isTrue);
  });
}
