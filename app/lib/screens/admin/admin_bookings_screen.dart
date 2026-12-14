import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_models.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

class AdminBookingsScreen extends StatefulWidget {
  const AdminBookingsScreen({super.key});
  @override
  State<AdminBookingsScreen> createState() => _AdminBookingsScreenState();
}

class _AdminBookingsScreenState extends State<AdminBookingsScreen> {
  final _searchCtrl = TextEditingController();
  AdminBookingStatus? _statusFilter;
  late Future<List<AdminBooking>> _bookings;

  @override
  void initState() {
    super.initState();
    _bookings = _load();
  }

  Future<List<AdminBooking>> _load() => AdminApi.instance.bookings(
    query: _searchCtrl.text,
    status: _statusFilter,
  );
  void _reload() => setState(() {
    _bookings = _load();
  });

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _details(AdminBooking booking) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(booking.serviceName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (booking.reference != null)
              Text('Reference: ${booking.reference}'),
            Text('Customer: ${booking.customerName}'),
            if (booking.customerPhone != null)
              Text('Customer phone: ${booking.customerPhone}'),
            Text('Business: ${booking.businessName}'),
            if (booking.providerPhone != null)
              Text('Provider phone: ${booking.providerPhone}'),
            Text('Appointment: ${booking.scheduledAt}'),
            Text('Duration: ${booking.durationMinutes} minutes'),
            Text('Amount: ${booking.amountETB.toStringAsFixed(2)} ETB'),
            Text('Status: ${booking.status.label}'),
            if (booking.notes?.isNotEmpty == true)
              Text('Notes: ${booking.notes}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: const BotaAppBar(title: 'Bookings'),
    body: Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: [
              AdminSearchBar(
                controller: _searchCtrl,
                hint: 'Search by customer, business, or service',
                onChanged: (_) => _reload(),
              ),
              const SizedBox(height: 10),
              AdminFilterChips<AdminBookingStatus?>(
                options: const [
                  null,
                  AdminBookingStatus.pending,
                  AdminBookingStatus.confirmed,
                  AdminBookingStatus.completed,
                  AdminBookingStatus.cancelled,
                ],
                selected: _statusFilter,
                labelBuilder: (status) => status?.label ?? 'All',
                onSelected: (status) {
                  _statusFilter = status;
                  _reload();
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: FutureBuilder<List<AdminBooking>>(
            future: _bookings,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return AdminLoadError(
                  message: snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load bookings.',
                  onRetry: _reload,
                );
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const AdminEmptyState(
                  message: 'No bookings match your filters.',
                  icon: BotaIcons.calendarXFill,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _BookingRow(
                  booking: rows[index],
                  onTap: () => _details(rows[index]),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _BookingRow extends StatelessWidget {
  const _BookingRow({required this.booking, required this.onTap});
  final AdminBooking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dt = booking.scheduledAt;
    final date =
        '${dt.day}/${dt.month}/${dt.year}  ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return AdminCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  booking.serviceName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              AdminStatusBadge.booking(booking.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${booking.customerName} · ${booking.businessName}',
            style: const TextStyle(color: AppColors.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                BotaIcons.clock,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                date,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const Spacer(),
              Text(
                '${booking.amountETB.toStringAsFixed(0)} ETB',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              'View details',
              style: TextStyle(color: AppColors.primary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
