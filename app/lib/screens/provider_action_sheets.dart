import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';
import '../services/links.dart';
import '../design_system/bota_icons.dart';

/// Bottom-sheet flows opened from the provider dashboard's quick actions.
///
/// Each sheet only collects and validates input; the shell sends it to the
/// server and shows the result.

/// Detail sheet for a single appointment, opened by tapping a tile.
///
/// Read-only for now; the Accept / Decline / Start / Complete actions live on
/// the Bookings tab where the business triages its day.
Future<void> showAppointmentDetailsSheet(
  BuildContext context,
  ProviderAppointmentModel appointment,
) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext context) =>
        _AppointmentDetailsSheet(appointment: appointment),
  );
}

class _AppointmentDetailsSheet extends StatelessWidget {
  const _AppointmentDetailsSheet({required this.appointment});

  final ProviderAppointmentModel appointment;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('Appointment', style: AppTypography.titleLarge),
                ),
                _StatusChip(status: appointment.status),
              ],
            ),
            const SizedBox(height: 16),
            if (appointment.reference != null)
              _DetailRow(label: 'Reference', value: appointment.reference!),
            _DetailRow(label: 'Customer', value: appointment.customerName),
            _DetailRow(label: 'Phone', value: appointment.customerPhone),
            _DetailRow(label: 'Service', value: appointment.serviceName),
            _DetailRow(label: 'Time', value: appointment.formattedTimeRange),
            _DetailRow(label: 'Duration', value: appointment.formattedDuration),
            _DetailRow(label: 'Price', value: appointment.formattedPrice),
            if (appointment.notes != null)
              _DetailRow(label: 'Notes', value: appointment.notes!),
            if (appointment.partySize > 1)
              _DetailRow(label: 'People', value: '${appointment.partySize}'),
            if (appointment.homeAddress != null) ...<Widget>[
              _DetailRow(label: 'Home visit', value: appointment.homeAddress!),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => openLink(
                    context,
                    directionsTo(
                      name: appointment.customerName,
                      address: appointment.homeAddress!,
                      lat: appointment.homeLat,
                      lng: appointment.homeLng,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                  ),
                  icon: const Icon(BotaIcons.navigationArrowFill, size: 16),
                  label: const Text('Directions'),
                ),
              ),
            ],
            if (appointment.cancelledByCustomer != null)
              _DetailRow(
                label: appointment.cancelledByCustomer!
                    ? 'Cancelled by'
                    : 'Ended by',
                value: appointment.cancelledByCustomer!
                    ? 'The customer'
                    : 'You',
              ),
            if ((appointment.cancelReason ?? '').isNotEmpty)
              _DetailRow(label: 'Reason', value: appointment.cancelReason!),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(BotaIcons.x, size: 18),
                label: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ProviderAppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = switch (status) {
      ProviderAppointmentStatus.pending => (
        AppColors.onWarningSoft,
        AppColors.warningSoft,
      ),
      ProviderAppointmentStatus.confirmed => (
        AppColors.onInfoSoft,
        AppColors.infoSoft,
      ),
      ProviderAppointmentStatus.inProgress => (
        AppColors.onPrimary,
        AppColors.primary,
      ),
      ProviderAppointmentStatus.completed => (
        AppColors.onSuccessSoft,
        AppColors.successSoft,
      ),
      ProviderAppointmentStatus.cancelled ||
      ProviderAppointmentStatus.declined ||
      ProviderAppointmentStatus.expired => (
        AppColors.textSecondary,
        AppColors.surfaceAlt,
      ),
      ProviderAppointmentStatus.noShow => (
        AppColors.onErrorSoft,
        AppColors.errorSoft,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: AppTypography.labelSmall.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(width: 90, child: Text(label, style: AppTypography.bodySmall)),
        Expanded(child: Text(value, style: AppTypography.bodyMedium)),
      ],
    ),
  );
}
