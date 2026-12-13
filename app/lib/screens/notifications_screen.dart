import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../models/notification_model.dart';
import '../services/api_client.dart';
import '../services/notification_api.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/settings_parts.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await NotificationApi.instance.listMine();
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _markAllRead() async {
    try {
      await NotificationApi.instance.markAllRead();
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _open(AppNotification notification) async {
    if (notification.isRead) return;
    try {
      await NotificationApi.instance.markRead(notification.id);
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((item) => !item.isRead).length;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(
                children: [
                  const SizedBox(height: 140),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 40),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : _items.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 120),
                  SectionEmptyWidget(
                    icon: Icons.notifications_none,
                    title: 'No notifications yet',
                    message: 'Booking updates and reminders will appear here.',
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = _items[index];
                  return Material(
                    color: item.isRead
                        ? AppColors.surface
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _open(item),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(_iconFor(item.type), color: AppColors.primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: AppTypography.titleSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.body,
                                    style: AppTypography.bodyMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _formatDate(item.createdAt),
                                    style: AppTypography.bodySmall.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!item.isRead)
                              const Padding(
                                padding: EdgeInsets.only(top: 5, left: 8),
                                child: CircleAvatar(
                                  radius: 4,
                                  backgroundColor: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
    'BOOKING_REQUESTED' => Icons.event_available_outlined,
    'BOOKING_CONFIRMED' => Icons.check_circle_outline,
    'BOOKING_DECLINED' ||
    'BOOKING_CANCELLED' ||
    'BOOKING_EXPIRED' => Icons.event_busy_outlined,
    'BOOKING_REMINDER' => Icons.alarm_outlined,
    'BOOKING_RESCHEDULED' => Icons.update_outlined,
    'PAYMENT_REFUNDED' => Icons.account_balance_wallet_outlined,
    'BOOKING_NO_SHOW' => Icons.event_busy_outlined,
    'NO_SHOW_DISPUTED' || 'DISPUTE_DECIDED' => Icons.gavel_outlined,
    'PAYOUT_SENT' => Icons.payments_outlined,
    _ => Icons.notifications_none_outlined,
  };

  String _formatDate(DateTime date) =>
      '${date.day}/${date.month}/${date.year} · '
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';
}

/// Notification settings, in the You tab's settings language. One switch is
/// real on the server: booking updates in BOTA, which are also what the
/// phone alerts are sent from. SMS reminders are said plainly as always on,
/// because the server sends them for every booking.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool? _enabled;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final enabled = await NotificationApi.instance.getInAppEnabled();
      if (mounted) setState(() => _enabled = enabled);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    HapticFeedback.selectionClick();
    final bool? before = _enabled;
    // Move the switch at once; put it back if the server says no.
    setState(() {
      _enabled = enabled;
      _saving = true;
    });
    try {
      final saved = await NotificationApi.instance.setInAppEnabled(enabled);
      if (mounted) setState(() => _enabled = saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _enabled = before);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool? on = _enabled;
    return SettingsPage(
      title: 'Notifications',
      subtitle: 'Choose what BOTA tells you about your bookings.',
      children: <Widget>[
        if (_error != null)
          SettingsRow(
            icon: BotaIcons.warningCircle,
            title: "Couldn't load your settings",
            value: _error,
            onTap: _load,
            trailing: Text(
              'Try again',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          )
        else
          SettingsRow(
            icon: BotaIcons.bellFill,
            title: 'Booking updates',
            value:
                'Confirmations, changes, cancellations and reminders, '
                'in BOTA and as phone alerts.',
            onTap: on == null || _saving ? null : () => _setEnabled(!on),
            trailing: on == null
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Switch(value: on, onChanged: _saving ? null : _setEnabled),
          ),
        const SettingsRow(
          icon: BotaIcons.phoneFill,
          title: 'Text reminders',
          value:
              'A text 24 hours and 2 hours before each booking. These '
              'always come, so a booking is never missed.',
          trailing: _AlwaysOn(),
          divider: false,
        ),
      ],
    );
  }
}

class _AlwaysOn extends StatelessWidget {
  const _AlwaysOn();

  @override
  Widget build(BuildContext context) => Text(
    'Always on',
    style: AppTypography.labelMedium.copyWith(color: AppColors.textSecondary),
  );
}
