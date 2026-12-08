import 'package:flutter/material.dart';

/// One bookable time slot within a day's availability (§19.3.3).
///
/// Slots arrive as wall-clock times; `isAvailable` marks whether the slot
/// can still be booked (vs. taken or blocked). The UI renders unavailable
/// slots as disabled chips so customers see a full, honest day.
@immutable
final class TimeSlotModel {
  const TimeSlotModel({
    required this.id,
    required this.hour,
    required this.minute,
    this.isAvailable = true,
  }) : assert(hour >= 0 && hour <= 23, 'hour uses the 24h clock'),
       assert(minute >= 0 && minute <= 59);

  /// Stable identifier for analytics and booking-payload wiring.
  final String id;

  /// Hour on the 24h clock (0–23).
  final int hour;

  /// Minute within the hour (0–59).
  final int minute;

  /// Whether the slot can still be booked.
  final bool isAvailable;

  /// "2:30 PM" chip copy in 12-hour form (§10.2).
  String get formattedTime {
    final int display = hour % 12 == 0 ? 12 : hour % 12;
    final String minutes = minute.toString().padLeft(2, '0');
    return '$display:$minutes ${hour < 12 ? 'AM' : 'PM'}';
  }

  TimeSlotModel copyWith({
    String? id,
    int? hour,
    int? minute,
    bool? isAvailable,
  }) {
    return TimeSlotModel(
      id: id ?? this.id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isAvailable: isAvailable ?? this.isAvailable,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeSlotModel &&
          other.id == id &&
          other.hour == hour &&
          other.minute == minute &&
          other.isAvailable == isAvailable;

  @override
  int get hashCode => Object.hash(id, hour, minute, isAvailable);

  @override
  String toString() => 'TimeSlotModel($id, $formattedTime)';
}

/// A single day's availability — the date plus its bookable slots.
///
/// An empty [slots] list means the business is closed that day. A non-empty
/// list with zero available slots means open but fully booked; both render
/// as unavailable days, with distinct copy (§18) so the difference is clear.
@immutable
final class DayAvailabilityModel {
  const DayAvailabilityModel({
    required this.date,
    required this.slots,
    this.openForBusiness,
  });

  /// Calendar day. Date-only semantics — callers should ignore the time
  /// component; keep it at local midnight when constructing fixtures.
  final DateTime date;

  /// The day's slots, chronological or not — [sortedSlots] guarantees order.
  final List<TimeSlotModel> slots;
  final bool? openForBusiness;

  /// The day has any slots at all (i.e. the business opens this day).
  bool get isOpen => openForBusiness ?? slots.isNotEmpty;

  /// The business does not open this day (no slots defined).
  bool get isClosed => !isOpen;

  /// Open but every slot is taken — distinct from [isClosed].
  bool get isFullyBooked => isOpen && availableCount == 0;

  /// Bookable slots remaining this day.
  int get availableCount =>
      slots.where((TimeSlotModel s) => s.isAvailable).length;

  /// Slots sorted chronologically for chip rendering.
  List<TimeSlotModel> get sortedSlots => List<TimeSlotModel>.of(slots)
    ..sort(
      (TimeSlotModel a, TimeSlotModel b) =>
          (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
    );

  /// True when [date] is the local calendar day.
  bool get isToday {
    final DateTime now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  DayAvailabilityModel copyWith({DateTime? date, List<TimeSlotModel>? slots}) {
    return DayAvailabilityModel(
      date: date ?? this.date,
      slots: slots ?? this.slots,
      openForBusiness: openForBusiness,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DayAvailabilityModel &&
          other.date == date &&
          other.openForBusiness == openForBusiness &&
          _listEquals(other.slots, slots);

  @override
  int get hashCode => Object.hash(date, openForBusiness, Object.hashAll(slots));

  @override
  String toString() =>
      'DayAvailabilityModel(${date.toIso8601String()}, '
      '${slots.length} slots)';
}

/// Cross-day availability for a provider — the data contract behind the
/// profile screen's Availability section.
@immutable
final class ProviderAvailabilityModel {
  const ProviderAvailabilityModel({required this.days});

  /// Days shown on the horizontal strip, in display order. Fixtures anchor
  /// the first entry to local "today" so demos stay truthful.
  final List<DayAvailabilityModel> days;

  factory ProviderAvailabilityModel.fromApi(Map<String, dynamic> json) {
    final days = (json['days'] as List).cast<Map<String, dynamic>>();
    return ProviderAvailabilityModel(
      days: days.map((day) {
        final date = DateTime.parse(day['date'] as String);
        final slots = (day['slots'] as List).cast<Map<String, dynamic>>();
        return DayAvailabilityModel(
          date: DateTime(date.year, date.month, date.day),
          openForBusiness: day['isOpen'] as bool? ?? false,
          slots: slots.map((slot) {
            final start = DateTime.parse(slot['start'] as String).toLocal();
            return TimeSlotModel(
              id: slot['id'] as String,
              hour: start.hour,
              minute: start.minute,
              isAvailable: slot['available'] as bool? ?? true,
            );
          }).toList(),
        );
      }).toList(),
    );
  }

  /// The local "today" entry, when present.
  DayAvailabilityModel? get today {
    for (final DayAvailabilityModel day in days) {
      if (day.isToday) return day;
    }
    return null;
  }

  /// Whether the business has bookable slots remaining today — drives the
  /// "Available today" pill (§19.3.3).
  bool get hasSlotsToday {
    final DayAvailabilityModel? day = today;
    return day != null && day.availableCount > 0;
  }

  /// Whether any day has bookable slots — false drives the screen's
  /// fully-booked empty state.
  bool get hasAnyAvailability =>
      days.any((DayAvailabilityModel day) => day.availableCount > 0);

  ProviderAvailabilityModel copyWith({List<DayAvailabilityModel>? days}) {
    return ProviderAvailabilityModel(days: days ?? this.days);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderAvailabilityModel && _listEquals(other.days, days);

  @override
  int get hashCode => Object.hashAll(days);

  @override
  String toString() => 'ProviderAvailabilityModel(${days.length} days)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
