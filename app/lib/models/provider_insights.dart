import 'provider_models.dart';

/// Simple numbers from a provider's own appointments, for the Insights sheet.
/// "This month" is the calendar month of [now], by appointment time.
class ProviderInsights {
  const ProviderInsights({
    required this.bookingsThisMonth,
    required this.completedThisMonth,
    required this.earnedThisMonthETB,
    required this.cancelledOrNoShowThisMonth,
    required this.upcoming,
  });

  final int bookingsThisMonth;
  final int completedThisMonth;

  /// Earned from completed appointments only.
  final double earnedThisMonthETB;
  final int cancelledOrNoShowThisMonth;

  /// Pending or confirmed appointments still to come.
  final int upcoming;

  factory ProviderInsights.from(
    List<ProviderAppointmentModel> appointments, {
    DateTime? now,
  }) {
    final DateTime at = now ?? DateTime.now();
    bool thisMonth(ProviderAppointmentModel a) =>
        a.start.year == at.year && a.start.month == at.month;
    final month = appointments.where(thisMonth).toList();
    final completed = month
        .where((a) => a.status == ProviderAppointmentStatus.completed)
        .toList();
    return ProviderInsights(
      bookingsThisMonth: month.length,
      completedThisMonth: completed.length,
      earnedThisMonthETB: completed.fold(0, (sum, a) => sum + a.priceETB),
      cancelledOrNoShowThisMonth: month
          .where(
            (a) =>
                a.status == ProviderAppointmentStatus.cancelled ||
                a.status == ProviderAppointmentStatus.noShow,
          )
          .length,
      upcoming: appointments
          .where(
            (a) =>
                a.start.isAfter(at) &&
                (a.status == ProviderAppointmentStatus.pending ||
                    a.status == ProviderAppointmentStatus.confirmed),
          )
          .length,
    );
  }
}
