import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';

/// Bottom-sheet flows opened from the provider dashboard's quick actions.
///
/// These are UI-only for now: forms validate and then report a demo result via
/// a snackbar. Wiring to a repository replaces the final callback — the sheet
/// contracts stay the same.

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

/// "New Booking" sheet: pick one of the business's services and a time, and
/// report the intended walk-in. Returns the drafted appointment.
Future<ProviderAppointmentModel?> showNewBookingSheet(BuildContext context) {
  return showModalBottomSheet<ProviderAppointmentModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext context) => const _NewBookingSheet(),
  );
}

class _NewBookingSheet extends StatefulWidget {
  const _NewBookingSheet();

  @override
  State<_NewBookingSheet> createState() => _NewBookingSheetState();
}

class _NewBookingSheetState extends State<_NewBookingSheet> {
  late final List<ProviderServiceModel> _services = const <ProviderServiceModel>[];
  final TextEditingController _customer = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  int _serviceIndex = 0;
  TimeOfDay _time = const TimeOfDay(hour: 14, minute: 30);

  @override
  void dispose() {
    _customer.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  void _submit() {
    final String name = _customer.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Enter the customer name.')),
        );
      return;
    }
    if (_services.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No services yet. Add one first.')),
        );
      return;
    }
    if (_services.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No services yet. Add one first.')),
        );
      return;
    }
    final ProviderServiceModel service = _services[_serviceIndex];
    final DateTime now = DateTime.now();
    final ProviderAppointmentModel appointment = ProviderAppointmentModel(
      id: 'appt_walkin_${now.millisecondsSinceEpoch}',
      customerName: name,
      customerPhone: _phone.text.trim().isEmpty
          ? '+251 9•• ••• •••'
          : _phone.text.trim(),
      serviceName: service.name,
      start: DateTime(
        now.year,
        now.month,
        now.day,
        _time.hour,
        _time.minute,
      ),
      durationMinutes: service.durationMinutes,
      priceETB: service.priceETB,
      status: ProviderAppointmentStatus.confirmed,
      notes: 'Added by the business.',
    );
    Navigator.of(context).pop(appointment);
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('New booking', style: AppTypography.titleLarge),
              const SizedBox(height: 6),
              Text(
                'Add a walk-in or phone booking to today’s schedule.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              _FieldLabel('Customer name'),
              TextFormField(
                controller: _customer,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'Full name'),
              ),
              const SizedBox(height: 16),
              _FieldLabel('Phone (optional)'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: '+251 9•• ••• •••'),
              ),
              const SizedBox(height: 16),
              _FieldLabel('Service'),
              _ServiceDropdown(
                services: _services,
                value: _services.isEmpty ? null : _services[_serviceIndex],
                onChanged: (ProviderServiceModel service) => setState(
                  () => _serviceIndex = _services.indexOf(service),
                ),
              ),
              const SizedBox(height: 16),
              _FieldLabel('Time'),
              _PickerRow(
                icon: Icons.schedule_outlined,
                label: 'Today · ${_time.format(context)}',
                onTap: _pickTime,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  child: const Text('Add booking'),
                ),
              ),
            ],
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
          style: AppTypography.labelMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      );
}

class _ServiceDropdown extends StatelessWidget {
  const _ServiceDropdown({
    required this.services,
    required this.value,
    required this.onChanged,
  });

  final List<ProviderServiceModel> services;
  final ProviderServiceModel? value;
  final ValueChanged<ProviderServiceModel> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ProviderServiceModel>(
          value: value,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: AppColors.textSecondary,
          ),
          items: <DropdownMenuItem<ProviderServiceModel>>[
            for (final ProviderServiceModel service in services)
              DropdownMenuItem<ProviderServiceModel>(
                value: service,
                child: Text(
                  '${service.name} · ${service.formattedPrice}',
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium,
                ),
              ),
          ],
          onChanged: (ProviderServiceModel? selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: AppColors.textSecondary),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: AppTypography.bodyMedium)),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    builder: (BuildContext context) => _AppointmentDetailsSheet(
      appointment: appointment,
    ),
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
                  child: Text(
                    'Appointment',
                    style: AppTypography.titleLarge,
                  ),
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
      ProviderAppointmentStatus.cancelled => (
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
            SizedBox(
              width: 90,
              child: Text(label, style: AppTypography.bodySmall),
            ),
            Expanded(
              child: Text(value, style: AppTypography.bodyMedium),
            ),
          ],
        ),
      );
}