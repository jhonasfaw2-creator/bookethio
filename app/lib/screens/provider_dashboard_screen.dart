import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../models/provider_booking_rules.dart';
import '../models/provider_models.dart';
import '../widgets/provider_appointment_card.dart';
import 'provider_bookings_screen.dart';

/// The provider's first screen: today's numbers, the requests waiting for an
/// answer, and today's schedule, each with the buttons the server allows.
class ProviderDashboardScreen extends StatelessWidget {
  const ProviderDashboardScreen({
    super.key,
    required this.business,
    required this.appointments,
    this.onRefresh,
    this.onAdvanceStatus,
    this.onOpenAppointment,
    this.onAddService,
    this.onOpenCalendar,
    this.onSeeAllAppointments,
    this.onToggleAccepting,
    this.onNotifications,
    this.notificationCount = 0,
    this.now,
  });

  final ProviderBusinessModel business;
  final List<ProviderAppointmentModel> appointments;
  final Future<void> Function()? onRefresh;
  final AdvanceStatus? onAdvanceStatus;
  final void Function(ProviderAppointmentModel appointment)? onOpenAppointment;
  final VoidCallback? onAddService;
  final VoidCallback? onOpenCalendar;
  final VoidCallback? onSeeAllAppointments;
  final VoidCallback? onToggleAccepting;
  final VoidCallback? onNotifications;
  final int notificationCount;

  /// The clock, for tests. Defaults to [DateTime.now].
  final DateTime? now;

  /// Requests shown here before "See all".
  static const int maxRequests = 3;

  @override
  Widget build(BuildContext context) {
    final DateTime clock = now ?? DateTime.now();
    bool isToday(DateTime d) =>
        d.year == clock.year && d.month == clock.month && d.day == clock.day;

    final requests = appointments.where((a) => a.status.needsAction).toList()
      ..sort((x, y) => x.start.compareTo(y.start));
    final today =
        appointments
            .where(
              (a) =>
                  isToday(a.start) &&
                  (a.status.group == ProviderBookingGroup.upcoming ||
                      a.status.group == ProviderBookingGroup.done),
            )
            .toList()
          ..sort((x, y) => x.start.compareTo(y.start));
    // Money from bookings on today's schedule: accepted requests only, so an
    // unanswered request doesn't count as money yet.
    final double expected = today
        .where((a) => a.status.countsTowardRevenue)
        .fold(0, (sum, a) => sum + a.priceETB);

    Widget card(ProviderAppointmentModel a) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ProviderAppointmentCard(
        key: ValueKey(a.id),
        appointment: a,
        now: clock,
        onTap: onOpenAppointment == null ? null : () => onOpenAppointment!(a),
        onAction: (action) =>
            runProviderAction(context, onAdvanceStatus, a, action),
      ),
    );

    final Widget body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (!business.isAcceptingBookings) ...[
          _PausedBanner(onResume: onToggleAccepting),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            Expanded(
              child: _StatTile(label: 'Today', value: '${today.length}'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                label: 'Requests',
                value: '${requests.length}',
                highlight: requests.isNotEmpty,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                label: 'Expected today',
                value: 'ETB ${expected.round()}',
              ),
            ),
          ],
        ),
        if (requests.isNotEmpty) ...[
          _SectionTitle(
            'Needs your answer',
            trailing: requests.length > maxRequests
                ? 'See all ${requests.length}'
                : null,
            onTrailing: onSeeAllAppointments,
          ),
          for (final a in requests.take(maxRequests)) card(a),
        ],
        const _SectionTitle('Today'),
        if (today.isEmpty)
          const _EmptyToday()
        else
          for (final a in today) card(a),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onAddService != null)
              OutlinedButton.icon(
                onPressed: onAddService,
                icon: const Icon(Icons.add),
                label: const Text('Add service'),
              ),
            if (onOpenCalendar != null)
              OutlinedButton.icon(
                onPressed: onOpenCalendar,
                icon: const Icon(Icons.calendar_month),
                label: const Text('Calendar'),
              ),
            if (onSeeAllAppointments != null)
              TextButton(
                onPressed: onSeeAllAppointments,
                child: const Text('All bookings'),
              ),
          ],
        ),
      ],
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        scrolledUnderElevation: 0,
        title: Text(
          business.name,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (onNotifications != null)
            IconButton(
              tooltip: 'Notifications',
              icon: Badge(
                isLabelVisible: notificationCount > 0,
                label: Text(
                  notificationCount > 99 ? '99+' : '$notificationCount',
                ),
                child: const Icon(Icons.notifications_outlined),
              ),
              onPressed: onNotifications,
            ),
        ],
      ),
      body: onRefresh == null
          ? body
          : RefreshIndicator(onRefresh: onRefresh!, child: body),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: highlight ? AppColors.warningSoft : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? AppColors.warning : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing, this.onTrailing});

  final String title;
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ),
          if (trailing != null)
            TextButton(onPressed: onTrailing, child: Text(trailing!)),
        ],
      ),
    );
  }
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: const Text(
        'Nothing booked today yet. New bookings show up here.',
        style: TextStyle(color: AppColors.textSecondary),
      ),
    );
  }
}

class _PausedBanner extends StatelessWidget {
  const _PausedBanner({this.onResume});

  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.pause_circle_outline,
            color: AppColors.onWarningSoft,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Bookings are paused. Customers can\'t book you right now.',
              style: TextStyle(color: AppColors.onWarningSoft),
            ),
          ),
          if (onResume != null)
            TextButton(onPressed: onResume, child: const Text('Resume')),
        ],
      ),
    );
  }
}
