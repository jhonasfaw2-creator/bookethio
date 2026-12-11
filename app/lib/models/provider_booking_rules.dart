import 'provider_models.dart';

/// The provider's booking tabs. Every status belongs to exactly one.
enum ProviderBookingGroup {
  /// Waiting for the provider to say yes or no.
  requests('Requests'),

  /// On the books: confirmed or being served right now.
  upcoming('Upcoming'),

  /// Over: served, or the customer never came.
  done('Done'),

  /// Called off: cancelled, declined, or the request expired.
  cancelled('Cancelled');

  const ProviderBookingGroup(this.label);
  final String label;
}

extension ProviderBookingGroupOf on ProviderAppointmentStatus {
  ProviderBookingGroup get group => switch (this) {
    ProviderAppointmentStatus.pending => ProviderBookingGroup.requests,
    ProviderAppointmentStatus.confirmed ||
    ProviderAppointmentStatus.inProgress => ProviderBookingGroup.upcoming,
    ProviderAppointmentStatus.completed ||
    ProviderAppointmentStatus.noShow => ProviderBookingGroup.done,
    ProviderAppointmentStatus.cancelled ||
    ProviderAppointmentStatus.declined ||
    ProviderAppointmentStatus.expired => ProviderBookingGroup.cancelled,
  };
}

/// What a provider can do to a booking. Each one sends one status to the
/// server, which has the final say (backend `provider-booking.service.ts`).
enum ProviderAction {
  accept('Accept', ProviderAppointmentStatus.confirmed),
  decline('Decline', ProviderAppointmentStatus.declined),
  start('Start', ProviderAppointmentStatus.inProgress),
  complete('Completed', ProviderAppointmentStatus.completed),
  noShow('No-show', ProviderAppointmentStatus.noShow),
  cancel('Cancel', ProviderAppointmentStatus.cancelled);

  const ProviderAction(this.label, this.target);
  final String label;
  final ProviderAppointmentStatus target;

  /// Actions that end a booking against the customer's wishes; the card asks
  /// before sending them.
  bool get needsConfirmation =>
      this == ProviderAction.decline ||
      this == ProviderAction.cancel ||
      this == ProviderAction.noShow;
}

extension ProviderAppointmentActions on ProviderAppointmentModel {
  /// The actions the server accepts at [now], in display order (the main
  /// action last). Mirrors the backend's transition table:
  /// - PENDING → CONFIRMED / DECLINED at any time
  /// - CONFIRMED → CANCELLED before the start
  /// - CONFIRMED → IN_PROGRESS from 15 minutes before the start
  /// - CONFIRMED / IN_PROGRESS → COMPLETED after the start
  /// - CONFIRMED → NO_SHOW from 15 minutes after the start (a late customer
  ///   gets a grace period; BOTA decision 24)
  List<ProviderAction> actionsAt(DateTime now) {
    final bool started = !now.isBefore(start);
    final bool startable = !now.isBefore(
      start.subtract(const Duration(minutes: 15)),
    );
    final bool missed = !now.isBefore(start.add(const Duration(minutes: 15)));
    return switch (status) {
      ProviderAppointmentStatus.pending => const [
        ProviderAction.decline,
        ProviderAction.accept,
      ],
      ProviderAppointmentStatus.confirmed => [
        if (!started) ProviderAction.cancel,
        if (missed) ProviderAction.noShow,
        if (startable) ProviderAction.start,
        if (started) ProviderAction.complete,
      ],
      ProviderAppointmentStatus.inProgress => [
        if (started) ProviderAction.complete,
      ],
      _ => const [],
    };
  }
}

const List<String> _weekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];
const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Today", "Tomorrow", "Yesterday", or "Mon, Dec 14".
String dayLabel(DateTime date, DateTime now) {
  // UTC calendar dates, so a daylight-saving day never counts as 23 hours.
  final int days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ =>
      '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} ${date.day}',
  };
}
