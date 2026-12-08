import 'package:flutter/material.dart';

class ProviderDashboardScreen extends StatefulWidget {
  final dynamic business;
  final dynamic stats;
  final dynamic today;
  final List<dynamic>? appointments;
  final VoidCallback? onAddService;
  final VoidCallback? onOpenCalendar;
  final Function? onToggleAccepting;
  final Function? onOpenAppointment;
  final Function? onAdvanceStatus;
  final VoidCallback? onSeeAllAppointments;
  final VoidCallback? onNotifications;
  final int notificationCount;
  final VoidCallback? onNewBooking;
  final Function? onOpenBooking;

  const ProviderDashboardScreen({
    super.key,
    this.business,
    this.stats,
    this.today,
    this.appointments,
    this.onAddService,
    this.onOpenCalendar,
    this.onToggleAccepting,
    this.onOpenAppointment,
    this.onAdvanceStatus,
    this.onSeeAllAppointments,
    this.onNotifications,
    this.notificationCount = 0,
    this.onNewBooking,
    this.onOpenBooking,
  });

  @override
  State<ProviderDashboardScreen> createState() =>
      _ProviderDashboardScreenState();
}

class _ProviderDashboardScreenState extends State<ProviderDashboardScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Provider Dashboard'),
        actions: [
          if (widget.onNotifications != null)
            IconButton(
              tooltip: 'Notifications',
              icon: Badge(
                isLabelVisible: widget.notificationCount > 0,
                label: Text(
                  widget.notificationCount > 99
                      ? '99+'
                      : widget.notificationCount.toString(),
                ),
                child: const Icon(Icons.notifications_outlined),
              ),
              onPressed: widget.onNotifications,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active Appointments: ${widget.appointments?.length ?? 0}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.onAddService != null)
                  ElevatedButton.icon(
                    onPressed: widget.onAddService,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Service'),
                  ),
                if (widget.onOpenCalendar != null)
                  OutlinedButton.icon(
                    onPressed: widget.onOpenCalendar,
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('Calendar'),
                  ),
                if (widget.onSeeAllAppointments != null)
                  TextButton(
                    onPressed: widget.onSeeAllAppointments,
                    child: const Text('See All Appointments'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
