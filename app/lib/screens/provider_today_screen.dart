import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../models/provider_booking_rules.dart';
import '../models/provider_models.dart';
import '../models/service_model.dart' show formatEtb;
import '../services/api_client.dart';
import '../services/links.dart';
import '../widgets/business_line_panel.dart';
import '../widgets/reason_chips.dart';
import '../widgets/bota_tab_bar.dart';

/// Sends one status for a booking; the server has the final say.
typedef AdvanceBooking =
    Future<ProviderAppointmentModel> Function(
      ProviderAppointmentModel booking,
      ProviderAppointmentStatus next, {
      String? reason,
    });

/// BOTA's share of each deposit (server `PLATFORM_FEE_PERCENT`, default 10).
const double kBotaFeeShare = 0.10;

/// Today on the business side, from the approved provider home prototype
/// (docs/design/prototypes/provider-home.html): the day's bookings and
/// deposits, a late customer with "Did they come?", the next person with
/// Check in and Mark done, who is with you now, the rest of the day on a
/// timeline with a now line, and what happened earlier.
class ProviderTodayScreen extends StatelessWidget {
  const ProviderTodayScreen({
    super.key,
    required this.business,
    required this.appointments,
    required this.onAdvance,
    required this.onSetAccepting,
    required this.onRefresh,
    required this.onOpenAppointment,
    this.onOpenWeek,
    this.onOpenAllBookings,
    this.onWalkIn,
    this.onNotifications,
    this.notificationCount = 0,
    this.clock,
  });

  final ProviderBusinessModel business;
  final List<ProviderAppointmentModel> appointments;
  final AdvanceBooking onAdvance;

  /// Turns new bookings on or off.
  final Future<void> Function(bool accepting) onSetAccepting;
  final Future<void> Function() onRefresh;
  final ValueChanged<ProviderAppointmentModel> onOpenAppointment;
  final VoidCallback? onOpenWeek;
  final VoidCallback? onOpenAllBookings;

  /// Adds someone who walked in.
  final VoidCallback? onWalkIn;
  final VoidCallback? onNotifications;
  final int notificationCount;

  /// The time now; tests fix it.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final DateTime now = clock?.call() ?? DateTime.now();
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    final _Day day = _Day.of(appointments, now);

    final List<Widget> children = <Widget>[
      _Header(
        now: now,
        accepting: business.isAcceptingBookings,
        onPause: () => _confirmPause(context),
        onResume: () => _resume(context),
        notificationCount: notificationCount,
        onNotifications: onNotifications,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text.rich(
          TextSpan(
            style: _muted(15),
            children: <InlineSpan>[
              TextSpan(
                text: day.count == 1 ? '1 booking' : '${day.count} bookings',
                style: _muted(15).copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: ' · ${formatEtb(day.deposits)} in deposits'),
            ],
          ),
        ),
      ),
      if (onWalkIn != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: BotaButton(
            label: 'Walk-in',
            icon: BotaIcons.plus,
            style: BotaButtonStyle.ghost,
            onPressed: onWalkIn,
          ),
        ),
      if (onWalkIn != null) BusinessLinePanel(onSeated: () => onRefresh()),
      if (!business.isAcceptingBookings)
        _PausedBox(onResume: () => _resume(context)),
      if (day.requests.isNotEmpty) ...<Widget>[
        const _Label('Requests'),
        for (final ProviderAppointmentModel a in day.requests)
          _RequestCard(
            booking: a,
            now: now,
            onAccept: () =>
                _send(context, a, ProviderAppointmentStatus.confirmed),
            onDecline: () => _confirmDecline(context, a),
          ),
      ],
      for (final ProviderAppointmentModel a in day.late)
        _LateCard(
          booking: a,
          now: now,
          onCame: () => _send(context, a, ProviderAppointmentStatus.inProgress),
          onNoShow: () => _confirmNoShow(context, a),
        ),
      if (day.next != null) ...<Widget>[
        const _Label('Next up'),
        _NextCard(
          booking: day.next!,
          now: now,
          onCheckIn: () => _checkIn(context, day.next!),
        ),
      ],
      if (day.withYou.isNotEmpty) ...<Widget>[
        const _Label('With you now'),
        for (final ProviderAppointmentModel a in day.withYou)
          _NowRow(
            booking: a,
            now: now,
            onDone: () =>
                _send(context, a, ProviderAppointmentStatus.completed),
          ),
      ],
      const _Label('Rest of today'),
      _Timeline(
        now: now,
        rows: day.rest,
        onOpen: onOpenAppointment,
        empty: day.next == null && day.withYou.isEmpty && day.late.isEmpty
            ? 'Nothing else booked today.'
            : 'Nothing after this today.',
      ),
      if (day.earlier.isNotEmpty) ...<Widget>[
        const _Label('Earlier'),
        _Timeline(now: null, rows: day.earlier, onOpen: onOpenAppointment),
      ],
      const SizedBox(height: 18),
      Row(
        children: <Widget>[
          if (onOpenWeek != null)
            Expanded(
              child: _LinkTile(
                icon: BotaIcons.calendarBlank,
                label: 'This week',
                onTap: onOpenWeek!,
              ),
            ),
          if (onOpenWeek != null && onOpenAllBookings != null)
            const SizedBox(width: 10),
          if (onOpenAllBookings != null)
            Expanded(
              child: _LinkTile(
                icon: BotaIcons.calendarCheck,
                label: 'All bookings',
                onTap: onOpenAllBookings!,
              ),
            ),
        ],
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        edgeOffset: pad.top,
        onRefresh: onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            20,
            pad.top + 16,
            20,
            pad.bottom + kBotaTabBarClearance + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────

  Future<bool> _send(
    BuildContext context,
    ProviderAppointmentModel a,
    ProviderAppointmentStatus next, {
    String? reason,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await onAdvance(a, next, reason: reason);
      HapticFeedback.mediumImpact();
      return true;
    } on ApiException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      return false;
    }
  }

  Future<void> _confirmPause(BuildContext context) async {
    final bool? yes = await _sheet(
      context,
      title: 'Pause new bookings?',
      body:
          "Customers can't book new times until you turn it back on. "
          "Today's bookings stay.",
      note:
          "Use it when you're full, sick or closed for a day. Your page still "
          'shows, with "Not taking bookings right now".',
      keep: 'Keep taking',
      act: 'Pause',
    );
    if (yes == true) await onSetAccepting(false);
  }

  Future<void> _resume(BuildContext context) => onSetAccepting(true);

  Future<void> _confirmNoShow(
    BuildContext context,
    ProviderAppointmentModel a,
  ) async {
    final String first = a.customerName.split(' ').first;
    final double share = a.depositPaidETB * (1 - kBotaFeeShare);
    final bool? yes = await _sheet(
      context,
      title: 'Mark $first as a no-show?',
      body:
          "${a.serviceName} at ${a.formattedStart}. It's past the 15 minutes "
          'we give late customers.',
      money: a.depositPaidETB > 0
          ? 'The ${formatEtb(share)} you got from the deposit stays yours.'
          : null,
      note:
          '$first gets a message and has 24 hours to say they were there. '
          'If they do, we check with you first.',
      keep: 'Not yet',
      act: 'Mark no-show',
    );
    if (yes == true && context.mounted) {
      await _send(context, a, ProviderAppointmentStatus.noShow);
    }
  }

  Future<void> _confirmDecline(
    BuildContext context,
    ProviderAppointmentModel a,
  ) async {
    final String? reason = await showBusinessCancelSheet(
      context,
      title: 'Decline this request?',
      body:
          '${a.customerName} asked for ${a.serviceName} on '
          '${_dayName(a.start)} at ${a.formattedStart}. They get a message '
          'and can book another time.',
      act: 'Decline',
    );
    if (reason != null && context.mounted) {
      await _send(
        context,
        a,
        ProviderAppointmentStatus.declined,
        reason: reason.isEmpty ? null : reason,
      );
    }
  }

  Future<void> _checkIn(
    BuildContext context,
    ProviderAppointmentModel a,
  ) async {
    final bool? go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      barrierColor: AppColors.backdrop,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => CheckInSheet(booking: a),
    );
    if (go == true && context.mounted) {
      await _send(context, a, ProviderAppointmentStatus.inProgress);
    }
  }
}

// ── Sorting the day ──────────────────────────────────────────────────────

class _Day {
  _Day({
    required this.count,
    required this.deposits,
    required this.requests,
    required this.late,
    required this.next,
    required this.withYou,
    required this.rest,
    required this.earlier,
  });

  final int count;
  final double deposits;
  final List<ProviderAppointmentModel> requests;
  final List<ProviderAppointmentModel> late;
  final ProviderAppointmentModel? next;
  final List<ProviderAppointmentModel> withYou;
  final List<ProviderAppointmentModel> rest;
  final List<ProviderAppointmentModel> earlier;

  static _Day of(List<ProviderAppointmentModel> all, DateTime now) {
    bool today(DateTime d) =>
        d.year == now.year && d.month == now.month && d.day == now.day;
    final List<ProviderAppointmentModel> todays =
        all.where((a) => today(a.start)).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final List<ProviderAppointmentModel> live = todays
        .where(
          (a) =>
              a.status != ProviderAppointmentStatus.cancelled &&
              a.status != ProviderAppointmentStatus.declined &&
              a.status != ProviderAppointmentStatus.expired,
        )
        .toList();
    final List<ProviderAppointmentModel> confirmed = live
        .where((a) => a.status == ProviderAppointmentStatus.confirmed)
        .toList();
    final List<ProviderAppointmentModel> upcoming = confirmed
        .where((a) => a.start.isAfter(now))
        .toList();
    final List<ProviderAppointmentModel> requests =
        all
            .where(
              (a) =>
                  a.status == ProviderAppointmentStatus.pending &&
                  a.end.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    return _Day(
      count: live
          .where((a) => a.status != ProviderAppointmentStatus.pending)
          .length,
      deposits: live.fold<double>(0, (s, a) => s + a.depositPaidETB),
      requests: requests,
      late: confirmed.where((a) => !a.start.isAfter(now)).toList(),
      next: upcoming.isEmpty ? null : upcoming.first,
      withYou: live
          .where((a) => a.status == ProviderAppointmentStatus.inProgress)
          .toList(),
      rest: upcoming.skip(1).toList(),
      earlier: live
          .where(
            (a) =>
                a.status == ProviderAppointmentStatus.completed ||
                a.status == ProviderAppointmentStatus.noShow,
          )
          .toList(),
    );
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _dayName(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day}';

TextStyle _muted(double size) => AppTypography.bodyMedium.copyWith(
  fontSize: size,
  height: 1.4,
  color: AppColors.textSecondary,
);

TextStyle _strong(double size) => AppTypography.titleSmall.copyWith(
  fontSize: size,
  fontWeight: FontWeight.w600,
  color: AppColors.textPrimary,
);

/// "in 25 min", "in 1 h 10 min" or "now".
String _inTime(DateTime start, DateTime now) {
  final int mins = start.difference(now).inMinutes;
  if (mins <= 0) return 'now';
  if (mins < 60) return 'in $mins min';
  return 'in ${mins ~/ 60} h${mins % 60 == 0 ? '' : ' ${mins % 60} min'}';
}

String _initials(String name) {
  final List<String> parts = name
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
      .toUpperCase();
}

/// A two-choice sheet that says what happens before anything is sent.
Future<bool?> _sheet(
  BuildContext context, {
  required String title,
  required String body,
  required String keep,
  required String act,
  String? money,
  String? note,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (BuildContext context) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: AppTypography.titleLarge.copyWith(
                fontSize: 22,
                height: 28 / 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(body, style: _muted(15)),
            if (money != null) ...<Widget>[
              const SizedBox(height: 16),
              _InfoBox(
                icon: BotaIcons.checkCircleFill,
                text: money,
                violet: true,
              ),
            ],
            if (note != null) ...<Widget>[
              const SizedBox(height: 10),
              _InfoBox(icon: BotaIcons.warningCircle, text: note),
            ],
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: BotaButton(
                    label: keep,
                    style: BotaButtonStyle.ghost,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BotaButton(
                    label: act,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

// ── Pieces ───────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.now,
    required this.accepting,
    required this.onPause,
    required this.onResume,
    this.onNotifications,
    this.notificationCount = 0,
  });

  final DateTime now;
  final bool accepting;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback? onNotifications;
  final int notificationCount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'Today',
                style: AppTypography.display.copyWith(
                  fontSize: 34,
                  height: 40 / 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.9,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          if (onNotifications != null)
            IconButton(
              tooltip: notificationCount > 0
                  ? '$notificationCount new notifications'
                  : 'Notifications',
              onPressed: onNotifications,
              icon: Badge(
                isLabelVisible: notificationCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$notificationCount'),
                child: const Icon(BotaIcons.bell, size: 24),
              ),
            ),
          const SizedBox(width: 4),
          _AcceptingPill(
            accepting: accepting,
            onTap: accepting ? onPause : onResume,
          ),
        ],
      ),
      Text(
        '${_weekdays[now.weekday - 1]} ${now.day} ${_months[now.month - 1]}',
        style: _muted(15),
      ),
    ],
  );
}

/// "Taking bookings" with a violet dot, or "Paused" in grey.
class _AcceptingPill extends StatelessWidget {
  const _AcceptingPill({required this.accepting, required this.onTap});

  final bool accepting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Semantics(
      button: true,
      label: accepting
          ? 'Taking bookings. Tap to pause.'
          : 'Bookings paused. Tap to resume.',
      excludeSemantics: true,
      child: Material(
        color: accepting ? AppColors.primarySoft : AppColors.surfaceAlt,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AnimatedContainer(
                  duration: reduce ? Duration.zero : AppMotion.base,
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accepting
                        ? AppColors.primary
                        : AppColors.textPlaceholder,
                  ),
                ),
                const SizedBox(width: 7),
                AnimatedSwitcher(
                  duration: reduce ? AppMotion.reducedFade : AppMotion.base,
                  child: Text(
                    accepting ? 'Taking bookings' : 'Paused',
                    key: ValueKey<bool>(accepting),
                    style: AppTypography.labelLarge.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: accepting
                          ? AppColors.primaryHover
                          : AppColors.textSecondary,
                    ),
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

class _PausedBox extends StatelessWidget {
  const _PausedBox({required this.onResume});

  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('New bookings are paused', style: _strong(15)),
              Text("Today's bookings stay as they are.", style: _muted(13)),
            ],
          ),
        ),
        TextButton(
          onPressed: onResume,
          style: TextButton.styleFrom(foregroundColor: AppColors.primaryHover),
          child: const Text('Resume'),
        ),
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTypography.labelLarge.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    ),
  );
}

/// Two initials in a violet-soft circle; shared with Earnings.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(
    this.name, {
    super.key,
    this.size = 40,
    this.background = AppColors.primarySoft,
  });

  final String name;
  final double size;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: background),
    child: Text(
      _initials(name),
      style: AppTypography.labelLarge.copyWith(
        fontSize: size * 0.34,
        fontWeight: FontWeight.w700,
        color: AppColors.primaryHover,
      ),
    ),
  );
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.icon, required this.text, this.violet = false});

  final IconData icon;
  final String text;
  final bool violet;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: violet ? AppColors.primarySoft : AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          icon,
          size: 18,
          color: violet ? AppColors.primary : AppColors.textPrimary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AppTypography.bodyMedium.copyWith(
              fontSize: 14,
              height: 21 / 14,
              color: violet ? const Color(0xFF4A1D80) : AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

BoxDecoration _card({Color? color, Color? border}) => BoxDecoration(
  color: color ?? AppColors.surface,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: border ?? AppColors.border),
  boxShadow: const <BoxShadow>[
    BoxShadow(color: Color(0x0A1E0A3C), blurRadius: 14, offset: Offset(0, 3)),
  ],
);

/// A booking waiting for a yes or no (businesses without instant booking).
class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.booking,
    required this.now,
    required this.onAccept,
    required this.onDecline,
  });

  final ProviderAppointmentModel booking;
  final DateTime now;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = booking;
    final bool isToday =
        a.start.year == now.year &&
        a.start.month == now.month &&
        a.start.day == now.day;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              InitialsAvatar(a.customerName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(a.customerName, style: _strong(15)),
                    Text(
                      '${a.serviceLine} · '
                      '${isToday ? 'today' : _dayName(a.start)}, '
                      '${a.formattedStart}',
                      style: _muted(13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: BotaButton(
                  label: 'Decline',
                  style: BotaButtonStyle.ghost,
                  onPressed: onDecline,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BotaButton(label: 'Accept', onPressed: onAccept),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A confirmed customer past their start time: "Did they come?".
class _LateCard extends StatelessWidget {
  const _LateCard({
    required this.booking,
    required this.now,
    required this.onCame,
    required this.onNoShow,
  });

  final ProviderAppointmentModel booking;
  final DateTime now;
  final VoidCallback onCame;
  final VoidCallback onNoShow;

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = booking;
    final bool canNoShow = a.actionsAt(now).contains(ProviderAction.noShow);
    final DateTime noShowFrom = a.start.add(const Duration(minutes: 15));
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: _card(
        color: AppColors.primarySoft,
        border: AppColors.primaryMuted,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              InitialsAvatar(a.customerName, background: AppColors.surface),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${a.customerName} was due at ${a.formattedStart}',
                      style: _strong(15),
                    ),
                    Text(
                      a.depositPaidETB > 0
                          ? '${a.serviceLine} · deposit '
                                '${formatEtb(a.depositPaidETB)} paid'
                          : a.serviceLine,
                      style: _muted(13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Did they come?', style: _strong(15)),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: BotaButton(
                  label: 'No-show',
                  style: BotaButtonStyle.ghost,
                  onPressed: canNoShow ? onNoShow : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BotaButton(label: 'They came', onPressed: onCame),
              ),
            ],
          ),
          if (!canNoShow)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'No-show is possible from ${_clock(noShowFrom)}, '
                '15 minutes after the start.',
                style: _muted(13),
              ),
            ),
        ],
      ),
    );
  }
}

/// The next person through the door: time, how soon, the money, Call and
/// Check in (open from 15 minutes before).
class _NextCard extends StatelessWidget {
  const _NextCard({
    required this.booking,
    required this.now,
    required this.onCheckIn,
  });

  final ProviderAppointmentModel booking;
  final DateTime now;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = booking;
    final bool open = a.actionsAt(now).contains(ProviderAction.start);
    final DateTime opensAt = a.start.subtract(const Duration(minutes: 15));
    final String opensText = _clock(opensAt);
    final double atPlace = (a.priceETB - a.depositPaidETB).clamp(0, a.priceETB);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                a.formattedStart,
                style: AppTypography.display.copyWith(
                  fontSize: 28,
                  height: 34 / 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  _inTime(a.start, now),
                  style: AppTypography.labelSmall.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryHover,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              InitialsAvatar(a.customerName, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(a.customerName, style: _strong(16)),
                    Text(
                      '${a.serviceLine} · ${a.formattedDuration}',
                      style: _muted(14),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _Money('Deposit paid', formatEtb(a.depositPaidETB)),
              ),
              const SizedBox(width: 10),
              Expanded(child: _Money('At your place', formatEtb(atPlace))),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              if (a.customerPhone.trim().isNotEmpty) ...<Widget>[
                Material(
                  color: const Color(0xFFF7F7F8),
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Call ${a.customerName}',
                    onPressed: () =>
                        openLink(context, phoneUri(a.customerPhone)),
                    icon: const Icon(
                      BotaIcons.phoneFill,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    iconSize: 20,
                    padding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: BotaButton(
                  label: 'Check in',
                  onPressed: open ? onCheckIn : null,
                ),
              ),
            ],
          ),
          if (!open)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Check in opens at $opensText, 15 minutes before.',
                textAlign: TextAlign.center,
                style: _muted(13),
              ),
            ),
        ],
      ),
    );
  }
}

String _clock(DateTime t) {
  final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

class _Money extends StatelessWidget {
  const _Money(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F7F8),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: _muted(12)),
        Text(value, style: _strong(16)),
      ],
    ),
  );
}

/// Someone being served now, with Done once the start has passed.
class _NowRow extends StatelessWidget {
  const _NowRow({
    required this.booking,
    required this.now,
    required this.onDone,
  });

  final ProviderAppointmentModel booking;
  final DateTime now;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = booking;
    final bool canFinish = a.actionsAt(now).contains(ProviderAction.complete);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: _card(),
      child: Row(
        children: <Widget>[
          InitialsAvatar(a.customerName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(a.customerName, style: _strong(15)),
                Text(
                  '${a.serviceLine} · until ${a.formattedEnd}',
                  style: _muted(13),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: OutlinedButton(
              onPressed: canFinish ? onDone : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                side: const BorderSide(color: AppColors.textPrimary),
                shape: const StadiumBorder(),
              ),
              child: const Text('Mark done'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Times down the left, a dot on a line, and the booking. [now] adds the
/// violet now line at the top.
class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.now,
    required this.rows,
    required this.onOpen,
    this.empty,
  });

  final DateTime? now;
  final List<ProviderAppointmentModel> rows;
  final ValueChanged<ProviderAppointmentModel> onOpen;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (now != null)
          Row(
            children: <Widget>[
              Text(
                'Now ${_clock(now!)}',
                style: AppTypography.labelSmall.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: reduce ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: AppMotion.emDec,
                  builder: (_, double v, _) => Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v,
                      child: Container(height: 2, color: AppColors.primary),
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (rows.isEmpty && empty != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(empty!, style: _muted(14)),
          ),
        for (final ProviderAppointmentModel a in rows)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onOpen(a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 74,
                    child: Text(
                      a.formattedStart,
                      style: AppTypography.labelLarge.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: a.status == ProviderAppointmentStatus.confirmed
                          ? AppColors.primary
                          : AppColors.borderStrong,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          a.customerName,
                          style: _strong(15).copyWith(
                            color:
                                a.status == ProviderAppointmentStatus.confirmed
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${a.serviceLine} · ${a.formattedDuration}'
                          '${a.status == ProviderAppointmentStatus.noShow && a.depositPaidETB > 0 ? ' · deposit kept' : ''}',
                          style: _muted(13),
                        ),
                      ],
                    ),
                  ),
                  if (a.status == ProviderAppointmentStatus.completed)
                    const _Tag('Done'),
                  if (a.status == ProviderAppointmentStatus.noShow)
                    const _Tag('No-show'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF1F1F4),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Text(
      text,
      style: AppTypography.labelSmall.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF5E5E66),
      ),
    ),
  );
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFF7F7F8),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(label, style: _strong(14)),
          ],
        ),
      ),
    ),
  );
}

/// "Check in Hana": the last 4 characters of their booking code, or
/// check in without it. The code is compared on the phone; the server
/// does not ask for it.
class CheckInSheet extends StatefulWidget {
  const CheckInSheet({super.key, required this.booking});

  final ProviderAppointmentModel booking;

  @override
  State<CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<CheckInSheet> {
  final TextEditingController _code = TextEditingController();
  String? _error;

  String get _expected {
    final String ref = (widget.booking.reference ?? '').replaceAll(
      RegExp(r'[^A-Za-z0-9]'),
      '',
    );
    return ref.length < 4 ? '' : ref.substring(ref.length - 4).toUpperCase();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _check(String value) {
    if (value.length < 4) {
      if (_error != null) setState(() => _error = null);
      return;
    }
    if (value.toUpperCase() == _expected) {
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _error = "That doesn't match their booking code.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final String first = widget.booking.customerName.split(' ').first;
    final bool hasCode = _expected.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Check in $first',
            style: AppTypography.titleLarge.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasCode
                ? 'Ask for the last 4 characters of their booking code.'
                : 'This booking has no code.',
            style: _muted(15),
          ),
          if (hasCode) ...<Widget>[
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              autofocus: true,
              maxLength: 4,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              onChanged: _check,
              style: AppTypography.titleLarge.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: 10,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '····',
                errorText: _error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.textPrimary,
              textStyle: AppTypography.labelLarge.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
            child: const Text('Check in without the code'),
          ),
        ],
      ),
    );
  }
}
