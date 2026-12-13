import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/pen_loader.dart';
import '../models/notification_model.dart';
import '../services/api_client.dart';
import '../services/notification_api.dart';
import '../widgets/settings_parts.dart';

/// The bell's list, in the settings language: notices grouped by Today,
/// Yesterday and Earlier, one row each with a soft violet icon tile, the
/// title in bold while unread, two lines of the message and a short time.
/// Opening one marks it read at once (the server is told in the
/// background), and the header has "Mark all read" and the settings gear.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.api, this.now});

  /// For tests; the real API otherwise.
  final NotificationApi? api;
  final DateTime Function()? now;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final NotificationApi _api = widget.api ?? NotificationApi.instance;
  List<AppNotification>? _items;
  String? _error;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final NotificationList result = await _api.listMine();
      if (mounted) setState(() => _items = result.items);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  void _markLocally(bool Function(AppNotification) which) {
    final DateTime at = _now;
    setState(() {
      _items = <AppNotification>[
        for (final AppNotification n in _items ?? const <AppNotification>[])
          which(n) && !n.isRead ? n.readNow(at) : n,
      ];
    });
  }

  Future<void> _markAllRead() async {
    HapticFeedback.selectionClick();
    _markLocally((_) => true);
    try {
      await _api.markAllRead();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      await _load();
    }
  }

  Future<void> _open(AppNotification n) async {
    if (n.isRead) return;
    _markLocally((AppNotification x) => x.id == n.id);
    try {
      await _api.markRead(n.id);
    } on ApiException {
      // Shown as read here; the next load corrects it if the server missed it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AppNotification>? items = _items;
    final int unread = items?.where((n) => !n.isRead).length ?? 0;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BotaAppBar(
        title: 'Notifications',
        actions: <Widget>[
          if (unread > 0)
            TextButton(
              onPressed: _markAllRead,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
              ),
              child: const Text('Mark all read'),
            ),
          IconButton(
            tooltip: 'Notification settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NotificationSettingsScreen(),
              ),
            ),
            icon: const Icon(
              BotaIcons.gearSixFill,
              size: 22,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _error != null && items == null
            ? _Note(
                icon: BotaIcons.warningCircle,
                title: "Couldn't load your notifications",
                body: _error!,
                action: 'Try again',
                onAction: _load,
              )
            : items == null
            ? const Center(child: PenLoader(size: 56))
            : items.isEmpty
            ? const _Note(
                icon: BotaIcons.bellFill,
                title: 'Nothing yet',
                body:
                    'Confirmations, changes and reminders for your bookings '
                    'show up here.',
              )
            : _List(items: items, now: _now, onOpen: _open),
      ),
    );
  }
}

/// The day a notice belongs to, for the group headings.
String noticeGroup(DateTime at, DateTime now) {
  final DateTime day = DateTime(at.year, at.month, at.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int ago = today.difference(day).inDays;
  if (ago <= 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  return 'Earlier';
}

/// "Now", "12 min", "3 h" today; "14:30" yesterday; "12 Dec" before.
String noticeTime(DateTime at, DateTime now) {
  final Duration d = now.difference(at);
  final String group = noticeGroup(at, now);
  if (group == 'Today') {
    if (d.inMinutes < 1) return 'Now';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    return '${d.inHours} h';
  }
  final String hm =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  if (group == 'Yesterday') return hm;
  const List<String> months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${at.day} ${months[at.month - 1]}';
}

IconData noticeIcon(String type) => switch (type) {
  'BOOKING_REQUESTED' => BotaIcons.calendarPlusFill,
  'BOOKING_CONFIRMED' => BotaIcons.checkCircleFill,
  'BOOKING_DECLINED' ||
  'BOOKING_CANCELLED' ||
  'BOOKING_EXPIRED' ||
  'BOOKING_NO_SHOW' => BotaIcons.calendarXFill,
  'BOOKING_REMINDER' => BotaIcons.alarmFill,
  'BOOKING_RESCHEDULED' => BotaIcons.arrowsClockwiseFill,
  'PAYMENT_REFUNDED' || 'PAYOUT_SENT' => BotaIcons.coinsFill,
  'NO_SHOW_DISPUTED' || 'DISPUTE_DECIDED' => BotaIcons.gavelFill,
  _ => BotaIcons.bellFill,
};

class _List extends StatelessWidget {
  const _List({required this.items, required this.now, required this.onOpen});

  final List<AppNotification> items;
  final DateTime now;
  final ValueChanged<AppNotification> onOpen;

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows = <Widget>[];
    String? group;
    for (final AppNotification n in items) {
      final DateTime at = n.createdAt.toLocal();
      final String g = noticeGroup(at, now);
      if (g != group) {
        group = g;
        rows.add(SettingsLabel(g));
      }
      rows.add(
        _Row(notice: n, time: noticeTime(at, now), onTap: () => onOpen(n)),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: <Widget>[
        for (int i = 0; i < rows.length; i++)
          i < 12 ? RiseIn(index: i, child: rows[i]) : rows[i],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.notice, required this.time, required this.onTap});

  final AppNotification notice;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool unread = !notice.isRead;
    return Semantics(
      button: true,
      label:
          '${unread ? 'Unread. ' : ''}${notice.title}. ${notice.body}. $time',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: unread ? AppColors.primarySoft : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  noticeIcon(notice.type),
                  size: 20,
                  color: unread ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            notice.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyLarge.copyWith(
                              fontWeight: unread
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: AppTypography.labelMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      notice.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                        height: 20 / 14,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 18,
                child: unread
                    ? const Padding(
                        padding: EdgeInsets.only(top: 6, left: 8),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox(width: 8, height: 8),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(32, 96, 32, 32),
    children: <Widget>[
      Center(
        child: Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 28, color: AppColors.primary),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        title,
        textAlign: TextAlign.center,
        style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Text(
        body,
        textAlign: TextAlign.center,
        style: AppTypography.bodyMedium.copyWith(
          color: AppColors.textSecondary,
          height: 21 / 14,
        ),
      ),
      if (action != null) ...<Widget>[
        const SizedBox(height: 14),
        Center(
          child: TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary),
            child: Text(action!),
          ),
        ),
      ],
    ],
  );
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
