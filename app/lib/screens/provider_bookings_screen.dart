import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_booking_rules.dart';
import '../models/provider_models.dart';
import '../services/api_client.dart';
import '../widgets/provider_appointment_card.dart';
import '../widgets/settings_parts.dart';
import '../design_system/bota_icons.dart';

/// Signature of the shell's status change: sends it and returns the
/// server's version of the booking.
typedef AdvanceStatus =
    Future<ProviderAppointmentModel> Function(
      ProviderAppointmentModel appointment,
      ProviderAppointmentStatus status, {
      String? reason,
    });

/// Sends [action] through [advance] and shows the server's refusal, if any.
Future<void> runProviderAction(
  BuildContext context,
  AdvanceStatus? advance,
  ProviderAppointmentModel appointment,
  ProviderAction action, {
  String? reason,
}) async {
  if (advance == null) return;
  try {
    await advance(appointment, action.target, reason: reason);
  } on ApiException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
  }
}

/// The provider's bookings in four tabs: requests, upcoming, done and
/// cancelled. Upcoming bookings read soonest first, the rest newest first.
class ProviderBookingsScreen extends StatefulWidget {
  const ProviderBookingsScreen({
    super.key,
    this.appointments = const [],
    this.onOpenAppointment,
    this.onAdvanceStatus,
  });

  final List<ProviderAppointmentModel> appointments;
  final void Function(ProviderAppointmentModel appointment)? onOpenAppointment;
  final AdvanceStatus? onAdvanceStatus;

  @override
  State<ProviderBookingsScreen> createState() => _ProviderBookingsScreenState();
}

class _ProviderBookingsScreenState extends State<ProviderBookingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: ProviderBookingGroup.values.length,
    vsync: this,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  List<ProviderAppointmentModel> _in(ProviderBookingGroup group) {
    final list = widget.appointments
        .where((a) => a.status.group == group)
        .toList();
    final bool soonestFirst =
        group == ProviderBookingGroup.requests ||
        group == ProviderBookingGroup.upcoming;
    list.sort(
      (x, y) => soonestFirst
          ? x.start.compareTo(y.start)
          : y.start.compareTo(x.start),
    );
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final groups = {for (final g in ProviderBookingGroup.values) g: _in(g)};
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BotaAppBar(
        title: 'Bookings',
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: AppColors.textPrimary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.textPrimary,
          indicatorWeight: 2,
          dividerColor: AppColors.border,
          labelStyle: AppTypography.labelLarge.copyWith(
            fontWeight: FontWeight.w600,
          ),
          tabs: [
            for (final g in ProviderBookingGroup.values)
              Tab(text: '${g.label} (${groups[g]!.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          for (final g in ProviderBookingGroup.values)
            _BookingList(
              group: g,
              appointments: groups[g]!,
              onOpen: widget.onOpenAppointment,
              onAction: (a, action, {String? reason}) => runProviderAction(
                context,
                widget.onAdvanceStatus,
                a,
                action,
                reason: reason,
              ),
            ),
        ],
      ),
    );
  }
}

class _BookingList extends StatelessWidget {
  const _BookingList({
    required this.group,
    required this.appointments,
    required this.onOpen,
    required this.onAction,
  });

  final ProviderBookingGroup group;
  final List<ProviderAppointmentModel> appointments;
  final void Function(ProviderAppointmentModel)? onOpen;
  final Future<void> Function(
    ProviderAppointmentModel,
    ProviderAction, {
    String? reason,
  })
  onAction;

  @override
  Widget build(BuildContext context) {
    if (appointments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              BotaIcons.calendarBlank,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              switch (group) {
                ProviderBookingGroup.requests => 'No requests waiting',
                ProviderBookingGroup.upcoming => 'Nothing booked yet',
                ProviderBookingGroup.done => 'No finished bookings yet',
                ProviderBookingGroup.cancelled => 'Nothing cancelled',
              },
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: appointments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int i) {
        final a = appointments[i];
        return ProviderAppointmentCard(
          key: ValueKey(a.id),
          appointment: a,
          onTap: onOpen == null ? null : () => onOpen!(a),
          onAction: (action, {String? reason}) =>
              onAction(a, action, reason: reason),
        );
      },
    );
  }
}
