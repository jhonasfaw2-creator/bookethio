import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';

/// Bottom-sheet flows opened from the provider dashboard's quick actions.
///
/// Each sheet only collects and validates input; the shell sends it to the
/// server and shows the result.

/// "Add Service" sheet: name, duration, price. Returns the drafted service.
Future<ProviderServiceModel?> showAddServiceSheet(BuildContext context) {
  return showModalBottomSheet<ProviderServiceModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext context) => const _AddServiceSheet(),
  );
}

class _AddServiceSheet extends StatefulWidget {
  const _AddServiceSheet();

  @override
  State<_AddServiceSheet> createState() => _AddServiceSheetState();
}

class _AddServiceSheetState extends State<_AddServiceSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _duration = TextEditingController(text: '30');
  final TextEditingController _price = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _duration.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ProviderServiceModel service = ProviderServiceModel(
      id: 'svc_new_${DateTime.now().millisecondsSinceEpoch}',
      name: _name.text.trim(),
      durationMinutes: int.parse(_duration.text.trim()),
      priceETB: double.parse(_price.text.trim()),
      isActive: true,
    );
    Navigator.of(context).pop(service);
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Add a service', style: AppTypography.titleLarge),
                const SizedBox(height: 6),
                Text(
                  'Customers will be able to book this service right away.',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                _FieldLabel('Service name'),
                TextFormField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Wash & Blow Dry',
                  ),
                  validator: (String? value) =>
                      (value == null || value.trim().isEmpty)
                      ? 'Enter a service name'
                      : null,
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _FieldLabel('Duration (min)'),
                          TextFormField(
                            controller: _duration,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(hintText: '30'),
                            validator: (String? value) {
                              final int? minutes = int.tryParse(value ?? '');
                              if (minutes == null) return 'Enter minutes';
                              if (minutes < 5 || minutes > 480) {
                                return '5–480 min';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _FieldLabel('Price (ETB)'),
                          TextFormField(
                            controller: _price,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(hintText: '500'),
                            validator: (String? value) {
                              final double? price = double.tryParse(
                                (value ?? '').trim(),
                              );
                              if (price == null) return 'Enter a price';
                              if (price <= 0) return 'Must be > 0';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Text('Add service'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: AppTypography.labelMedium.copyWith(color: AppColors.textSecondary),
    ),
  );
}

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
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 18),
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
