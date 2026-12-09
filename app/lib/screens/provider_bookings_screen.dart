import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../models/provider_models.dart';
import '../services/api_client.dart';

// -----------------------------------------------------------------------------
// BOOKING MODEL
// -----------------------------------------------------------------------------
enum BookingStatus { pending, confirmed, completed, cancelled }

class BookingItem {
  final String id;
  final String customerName;
  final String customerPhone;
  final String serviceName;
  final double priceETB;
  final DateTime appointmentTime;
  final int durationMins;
  BookingStatus status;
  ProviderAppointmentModel? appointment;

  BookingItem({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.serviceName,
    required this.priceETB,
    required this.appointmentTime,
    required this.durationMins,
    required this.status,
    this.appointment,
  });
}

// -----------------------------------------------------------------------------
// PROVIDER BOOKINGS SCREEN
// -----------------------------------------------------------------------------
class ProviderBookingsScreen extends StatefulWidget {
  final List<dynamic>? appointments;
  final Function? onOpenAppointment;
  final Future<ProviderAppointmentModel> Function(
    ProviderAppointmentModel appointment,
    ProviderAppointmentStatus status,
  )?
  onAdvanceStatus;
  final VoidCallback? onNewBooking;

  const ProviderBookingsScreen({
    super.key,
    this.appointments,
    this.onOpenAppointment,
    this.onAdvanceStatus,
    this.onNewBooking,
  });

  @override
  State<ProviderBookingsScreen> createState() => _ProviderBookingsScreenState();
}

class _ProviderBookingsScreenState extends State<ProviderBookingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<BookingItem> _bookings;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadApiData();
  }

  void _loadApiData() {
    _bookings = (widget.appointments ?? const <dynamic>[])
        .whereType<ProviderAppointmentModel>()
        .map(
          (appointment) => BookingItem(
            id: appointment.id,
            customerName: appointment.customerName,
            customerPhone: appointment.customerPhone,
            serviceName: appointment.serviceName,
            priceETB: appointment.priceETB,
            appointmentTime: appointment.start,
            durationMins: appointment.durationMinutes,
            status: switch (appointment.status) {
              ProviderAppointmentStatus.confirmed => BookingStatus.confirmed,
              ProviderAppointmentStatus.completed => BookingStatus.completed,
              ProviderAppointmentStatus.cancelled ||
              ProviderAppointmentStatus.declined ||
              ProviderAppointmentStatus.expired => BookingStatus.cancelled,
              _ => BookingStatus.pending,
            },
            appointment: appointment,
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ProviderBookingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.appointments, widget.appointments)) {
      _loadApiData();
    }
  }

  List<BookingItem> _getFilteredBookings(BookingStatus status) {
    return _bookings.where((b) => b.status == status).toList();
  }

  Future<void> _updateStatus(
    BookingItem booking,
    BookingStatus newStatus,
  ) async {
    final appointment = booking.appointment;
    if (appointment != null && widget.onAdvanceStatus != null) {
      final status = switch (newStatus) {
        BookingStatus.pending => ProviderAppointmentStatus.pending,
        BookingStatus.confirmed => ProviderAppointmentStatus.confirmed,
        BookingStatus.completed => ProviderAppointmentStatus.completed,
        // Saying no to a request is a decline, not a cancellation.
        BookingStatus.cancelled =>
          appointment.status == ProviderAppointmentStatus.pending
              ? ProviderAppointmentStatus.declined
              : ProviderAppointmentStatus.cancelled,
      };
      try {
        booking.appointment = await widget.onAdvanceStatus!(
          appointment,
          status,
        );
        if (!mounted) return;
      } on ApiException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.message)));
        }
        return;
      }
    }
    setState(() {
      booking.status = newStatus;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Booking updated to ${newStatus.name.toUpperCase()}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Booking Management',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (widget.onNewBooking != null)
            IconButton(
              tooltip: 'New booking',
              icon: const Icon(
                Icons.add_circle_outline,
                color: AppColors.primary,
              ),
              onPressed: widget.onNewBooking,
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          tabs: [
            Tab(
              text:
                  'Pending (${_getFilteredBookings(BookingStatus.pending).length})',
            ),
            Tab(
              text:
                  'Confirmed (${_getFilteredBookings(BookingStatus.confirmed).length})',
            ),
            Tab(
              text:
                  'Done (${_getFilteredBookings(BookingStatus.completed).length})',
            ),
            Tab(
              text:
                  'Cancelled (${_getFilteredBookings(BookingStatus.cancelled).length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildBookingList(BookingStatus.pending),
          _buildBookingList(BookingStatus.confirmed),
          _buildBookingList(BookingStatus.completed),
          _buildBookingList(BookingStatus.cancelled),
        ],
      ),
    );
  }

  Widget _buildBookingList(BookingStatus status) {
    final list = _getFilteredBookings(status);

    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              'No ${status.name} bookings',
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

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final booking = list[index];
        return _buildBookingCard(booking);
      },
    );
  }

  Widget _buildBookingCard(BookingItem booking) {
    final timeFormatted =
        '${booking.appointmentTime.hour.toString().padLeft(2, '0')}:${booking.appointmentTime.minute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      booking.customerName[0],
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking.customerName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        booking.customerPhone,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              _buildBadge(booking.status),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    booking.serviceName,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$timeFormatted (${booking.durationMins} mins)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                '${booking.priceETB.toStringAsFixed(0)} ETB',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (booking.status == BookingStatus.pending ||
              booking.status == BookingStatus.confirmed) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (booking.status == BookingStatus.pending) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.error),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () =>
                          _updateStatus(booking, BookingStatus.cancelled),
                      child: const Text(
                        'Decline',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () =>
                          _updateStatus(booking, BookingStatus.confirmed),
                      child: const Text(
                        'Accept',
                        style: TextStyle(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
                if (booking.status == BookingStatus.confirmed) ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: AppColors.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () =>
                          _updateStatus(booking, BookingStatus.completed),
                      icon: const Icon(
                        Icons.check,
                        color: AppColors.onPrimary,
                        size: 18,
                      ),
                      label: const Text(
                        'Mark Completed',
                        style: TextStyle(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBadge(BookingStatus status) {
    late final Color bg;
    late final Color fg;
    final String label = status.name.toUpperCase();

    switch (status) {
      case BookingStatus.pending:
        bg = AppColors.warningSoft;
        fg = AppColors.onWarningSoft;
        break;
      case BookingStatus.confirmed:
        bg = AppColors.primarySoft;
        fg = AppColors.primary;
        break;
      case BookingStatus.completed:
        bg = AppColors.successSoft;
        fg = AppColors.onSuccessSoft;
        break;
      case BookingStatus.cancelled:
        bg = AppColors.errorSoft;
        fg = AppColors.onErrorSoft;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
