import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';

import '../models/booking_models.dart';

/// What goes into the phone's calendar for a booking. Kept apart from the
/// plugin so it can be checked in tests.
@immutable
class CalendarEntry {
  const CalendarEntry({
    required this.title,
    required this.start,
    required this.end,
    required this.location,
    required this.notes,
  });

  final String title;
  final DateTime start;
  final DateTime end;
  final String location;
  final String notes;

  factory CalendarEntry.of(CustomerBookingModel b) {
    final DateTime start = DateTime(
      b.date.year,
      b.date.month,
      b.date.day,
      b.slot.hour,
      b.slot.minute,
    );
    final int minutes = b.service.durationMinutes > 0
        ? b.service.durationMinutes
        : 30;
    final String place = <String>[
      b.provider.name,
      if ((b.provider.fullAddress ?? '').isNotEmpty)
        b.provider.fullAddress!
      else if (b.provider.location.isNotEmpty)
        b.provider.location,
    ].join(', ');
    final List<String> notes = <String>[
      if (b.reference != null) 'Booking code ${b.reference}',
      if ((b.provider.phone ?? '').isNotEmpty) 'Phone ${b.provider.phone}',
      'Booked with BOTA',
    ];
    return CalendarEntry(
      title: '${b.service.name} at ${b.provider.name}',
      start: start,
      end: start.add(Duration(minutes: minutes)),
      location: place,
      notes: notes.join('\n'),
    );
  }
}

/// Opens the phone's own calendar with the booking filled in, so the person
/// confirms it there (no calendar permission needed on Android: it uses the
/// system "insert event" screen). An alarm an hour before on iOS.
Future<bool> addBookingToCalendar(CustomerBookingModel booking) {
  final CalendarEntry e = CalendarEntry.of(booking);
  return Add2Calendar.addEvent2Cal(
    Event(
      title: e.title,
      description: e.notes,
      location: e.location,
      startDate: e.start,
      endDate: e.end,
      iosParams: const IOSParams(reminder: Duration(hours: 1)),
    ),
  );
}
