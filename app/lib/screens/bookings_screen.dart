import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/glass_surface.dart';
import '../design_system/widgets/pen_loader.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart' show ServiceModel, formatEtb;
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/calendar_service.dart';
import '../services/links.dart';
import '../widgets/app_page_route.dart';
import '../widgets/booking_flow_parts.dart';
import '../widgets/rate_visit_sheet.dart';
import '../widgets/reason_chips.dart';
import 'pay_deposit_screen.dart' show PayDepositScreen, formatDayTime;
import 'tab_screens.dart' show DisputeDialog, cancelConsequence, depositSummary;
import 'time_sheet.dart';

/// Loads the customer's bookings. Tests replace it.
typedef BookingsLoader = Future<List<CustomerBookingModel>> Function();

/// How long the server holds an unpaid time (`PAYMENT_HOLD_MINUTES`).
const Duration _hold = Duration(minutes: 15);

/// Bookings tab, built from the approved prototype
/// (docs/design/prototypes/bookings.html): Upcoming and Past, a held booking
/// on top with a ring that empties, the next visit as a large card, and a
/// booking page where moving and cancelling say what happens to the money
/// before anything is confirmed.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, this.onFindPlace, this.load, this.clock});

  /// "Find a place" on the empty state.
  final VoidCallback? onFindPlace;
  final BookingsLoader? load;

  /// The time now; tests fix it.
  final DateTime Function()? clock;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  final ScrollController _scroll = ScrollController();
  List<CustomerBookingModel> _bookings = const [];
  bool _loading = true;
  String? _error;
  int _tab = 0;
  int _lastTab = 0;
  double _offset = 0;
  Timer? _tick;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final double o = _scroll.offset.clamp(0, 120);
      if ((o - _offset).abs() > 0.5) setState(() => _offset = o);
    });
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<CustomerBookingModel> list =
          await (widget.load ?? CustomerApi.instance.listMyBookings)();
      if (!mounted) return;
      setState(() {
        _bookings = list;
        _loading = false;
      });
      _syncTicker();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// The hold ring counts down each second, only while something is held.
  void _syncTicker() {
    final bool held = _bookings.any((b) => b.needsPayment);
    if (held && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!held) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _replace(CustomerBookingModel updated) {
    setState(() {
      _bookings = <CustomerBookingModel>[
        for (final b in _bookings) b.id == updated.id ? updated : b,
      ];
    });
    _syncTicker();
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ── Actions ─────────────────────────────────────────────────────────────

  Future<CustomerBookingModel?> _pay(CustomerBookingModel booking) async {
    final CustomerBookingModel? paid = await Navigator.of(context)
        .push<CustomerBookingModel>(
          AppPageRoute<CustomerBookingModel>(
            builder: (_) => PayDepositScreen(booking: booking),
          ),
        );
    if (!mounted) return null;
    if (paid == null) {
      await _load();
      return null;
    }
    HapticFeedback.mediumImpact();
    _replace(paid);
    _say('Paid. ${booking.provider.name}, ${_when(paid, _now)} is booked.');
    return paid;
  }

  Future<CustomerBookingModel?> _move(CustomerBookingModel booking) async {
    final BookingDraftModel? draft = await showTimeSheet(
      context,
      provider: booking.provider,
      services: <ServiceModel>[booking.service],
      service: booking.service,
    );
    if (draft == null || !mounted) return null;
    try {
      final CustomerBookingModel updated = await CustomerApi.instance
          .rescheduleBooking(booking.id, DateTime.parse(draft.slot.id));
      if (!mounted) return null;
      HapticFeedback.mediumImpact();
      _replace(updated);
      return updated;
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
      return null;
    }
  }

  Future<CustomerBookingModel?> _cancel(CustomerBookingModel booking) async {
    // Null keeps the booking; otherwise the reason picked ('' for none).
    final String? reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      barrierColor: AppColors.backdrop,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => CancelSheet(booking: booking, now: _now),
    );
    if (reason == null || !mounted) return null;
    try {
      final CustomerBookingModel updated = await CustomerApi.instance
          .cancelBooking(booking.id, reason: reason.isEmpty ? null : reason);
      if (!mounted) return null;
      HapticFeedback.heavyImpact();
      _replace(updated);
      _say('Booking cancelled.');
      return updated;
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
      return null;
    }
  }

  Future<CustomerBookingModel?> _dispute(CustomerBookingModel booking) async {
    final String? reason = await showDialog<String>(
      context: context,
      builder: (_) => DisputeDialog(booking: booking),
    );
    if (reason == null || !mounted) return null;
    try {
      final CustomerBookingModel updated = await CustomerApi.instance
          .disputeNoShow(booking.id, reason);
      if (!mounted) return null;
      _replace(updated);
      _say("Sent. We'll message you when it's decided.");
      return updated;
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
      return null;
    }
  }

  Future<void> _rate(CustomerBookingModel booking, [int stars = 0]) async {
    final VisitRating? rating = await showRateVisitSheet(
      context,
      businessName: booking.provider.name,
      initialStars: stars,
    );
    if (rating == null || !mounted) return;
    try {
      await CustomerApi.instance.reviewBooking(
        booking.id,
        rating: rating.stars,
        comment: rating.comment,
      );
      if (!mounted) return;
      _say('Thanks! Your review is posted.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _open(CustomerBookingModel booking) async {
    await Navigator.of(context).push<void>(
      AppPageRoute<void>(
        builder: (_) => BookingPage(
          booking: booking,
          now: _now,
          onPay: _pay,
          onMove: _move,
          onCancel: _cancel,
          onDispute: _dispute,
          onRate: (b) => _rate(b),
        ),
      ),
    );
  }

  // ── Layout ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    final DateTime now = _now;
    final List<CustomerBookingModel> upcoming =
        _bookings.where((b) => upcomingStatuses.contains(b.status)).toList()
          ..sort((a, b) => _start(a).compareTo(_start(b)));
    final List<CustomerBookingModel> past =
        _bookings.where((b) => !upcomingStatuses.contains(b.status)).toList()
          ..sort((a, b) => _start(b).compareTo(_start(a)));

    final bool reduce = AppMotion.reduceMotionOf(context);
    final double barShown = ((_offset - 30) / 20).clamp(0.0, 1.0);
    final double titleScale = math.max(0.6, 1 - _offset / 220);
    final double titleFade = 1 - ((_offset - 10) / 40).clamp(0.0, 1.0);

    Widget body;
    if (_loading) {
      body = const Padding(
        key: ValueKey<String>('loading'),
        padding: EdgeInsets.only(top: 80),
        child: Center(
          child: PenLoader(size: 56, semanticsLabel: 'Loading your bookings'),
        ),
      );
    } else if (_error != null) {
      body = Padding(
        key: const ValueKey<String>('error'),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: FlowNotice(
          _error!,
          error: true,
          action: TextButton(onPressed: _load, child: const Text('Try again')),
        ),
      );
    } else if (_tab == 0) {
      body = _UpcomingList(
        key: const ValueKey<String>('upcoming'),
        bookings: upcoming,
        now: now,
        onOpen: _open,
        onPay: _pay,
        onFindPlace: widget.onFindPlace,
      );
    } else {
      body = _PastList(
        key: const ValueKey<String>('past'),
        bookings: past,
        now: now,
        onOpen: _open,
        onRate: _rate,
        onDispute: _dispute,
      );
    }

    // Lists slide the way the pill moves; Reduce motion keeps a fade.
    final double dir = _tab >= _lastTab ? 1 : -1;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: RefreshIndicator(
              color: AppColors.primary,
              edgeOffset: pad.top,
              onRefresh: _load,
              child: SingleChildScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom + 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: Opacity(
                        opacity: titleFade,
                        child: Transform.scale(
                          scale: titleScale,
                          alignment: Alignment.centerLeft,
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Bookings',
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
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                      child: _Segment(
                        index: _tab,
                        upcomingCount: _loading ? null : upcoming.length,
                        onChanged: (int i) {
                          if (i == _tab) return;
                          HapticFeedback.selectionClick();
                          setState(() {
                            _lastTab = _tab;
                            _tab = i;
                          });
                        },
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: reduce ? AppMotion.reducedFade : AppMotion.slow,
                      switchInCurve: AppMotion.emDec,
                      switchOutCurve: AppMotion.emAcc,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: <Widget>[...previous, ?current],
                      ),
                      transitionBuilder: (child, animation) {
                        final Widget faded = FadeTransition(
                          opacity: animation,
                          child: child,
                        );
                        if (reduce) return faded;
                        final bool incoming =
                            child.key == body.key; // the new list
                        return SlideTransition(
                          position: Tween<Offset>(
                            begin: Offset((incoming ? 0.08 : -0.08) * dir, 0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: faded,
                        );
                      },
                      child: body,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The large title hands over to a glass bar as the list scrolls.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: pad.top + 52,
            child: IgnorePointer(
              ignoring: barShown == 0,
              child: Opacity(
                opacity: barShown,
                child: GlassSurface(
                  borderRadius: BorderRadius.zero,
                  shadow: false,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(top: pad.top),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Text(
                            'Bookings',
                            style: AppTypography.titleSmall.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────

const List<String> _days = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];
const List<String> _months = <String>[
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

DateTime _start(CustomerBookingModel b) =>
    DateTime(b.date.year, b.date.month, b.date.day, b.slot.hour, b.slot.minute);

int _dayDiff(DateTime d, DateTime now) => DateTime(
  d.year,
  d.month,
  d.day,
).difference(DateTime(now.year, now.month, now.day)).inDays;

/// "Sat 12 Dec".
String _day(DateTime d) =>
    '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

/// "Today, 4:00 PM", "Tomorrow, 9:00 AM" or "Fri 18 Dec, 3:30 PM".
String _when(CustomerBookingModel b, DateTime now) {
  final int n = _dayDiff(b.date, now);
  final String time = b.slot.formattedTime;
  if (n == 0) return 'Today, $time';
  if (n == 1) return 'Tomorrow, $time';
  return '${_day(b.date)}, $time';
}

/// "Today", "Tomorrow" or "in 6 days".
String _relative(CustomerBookingModel b, DateTime now) {
  final int n = _dayDiff(b.date, now);
  if (n <= 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  return 'in $n days';
}

/// The glass icon for a booking. Booking records carry no category, so the
/// business and service names choose it ("Abebe Barber", "Haircut").
GlassKind _kindOf(CustomerBookingModel b) {
  final GlassKind byName = glassKindFor(b.provider.name);
  return byName == GlassKind.all ? glassKindFor(b.service.name) : byName;
}

/// "1 day 4 h" or "6 h" or "25 min".
String _span(Duration d) {
  final int h = d.inHours;
  if (h >= 48) return '${h ~/ 24} days ${h % 24} h';
  if (h >= 24) return '1 day ${h % 24} h';
  if (h >= 1) return '$h h';
  return '${math.max(1, d.inMinutes)} min';
}

// ── Pieces ───────────────────────────────────────────────────────────────

/// The Upcoming / Past switch: a white pill springs across a grey track.
class _Segment extends StatelessWidget {
  const _Segment({
    required this.index,
    required this.onChanged,
    this.upcomingCount,
  });

  final int index;
  final int? upcomingCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    Widget label(int i, String text, int? count) => Expanded(
      child: Semantics(
        button: true,
        selected: index == i,
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => onChanged(i),
          child: SizedBox(
            height: 34,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  text,
                  style: AppTypography.labelLarge.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (count != null && count > 0) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE4E4E8),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$count',
                      style: AppTypography.labelSmall.copyWith(
                        fontSize: 12,
                        color: const Color(0xFF444444),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        children: <Widget>[
          AnimatedAlign(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 500),
            curve: reduce ? Curves.linear : Curves.easeOutBack,
            alignment: index == 0
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: <Widget>[
              label(0, 'Upcoming', upcomingCount),
              label(1, 'Past', null),
            ],
          ),
        ],
      ),
    );
  }
}

/// The business's tint with its glass icon: the picture on every row.
class _Thumb extends StatelessWidget {
  const _Thumb(this.kind, {this.size = 52});

  final GlassKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.27),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          kind.light.withValues(alpha: 0.18),
          kind.light.withValues(alpha: 0.45),
        ],
      ),
    ),
    alignment: Alignment.center,
    child: BotaGlassIcon(kind, size: size * 0.74),
  );
}

/// A small rounded label: violet for good news, grey for ended, red for a
/// no-show.
class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.tone = _Tone.violet, this.dot = false});

  final String text;
  final _Tone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (tone) {
      _Tone.violet => (AppColors.primarySoft, AppColors.primaryHover),
      _Tone.grey => (const Color(0xFFF1F1F4), const Color(0xFF5E5E66)),
      _Tone.red => (AppColors.errorSoft, AppColors.onErrorSoft),
    };
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dot) ...<Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: AppTypography.labelSmall.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

enum _Tone { violet, grey, red }

/// The status as a chip, or null for a plain completed visit.
_Chip? _statusChip(CustomerBookingModel b) {
  if (b.deposit?.noShow != null) {
    return const _Chip('No-show', tone: _Tone.red);
  }
  return switch (b.status) {
    BookingStatus.awaitingPayment => const _Chip('Waiting for payment'),
    BookingStatus.pending => const _Chip('Waiting for the business'),
    BookingStatus.upcoming ||
    BookingStatus.confirmed => const _Chip('Confirmed', dot: true),
    BookingStatus.completed => null,
    BookingStatus.cancelled => const _Chip('Cancelled', tone: _Tone.grey),
    BookingStatus.declined => const _Chip('Declined', tone: _Tone.grey),
    BookingStatus.expired => const _Chip('Not answered', tone: _Tone.grey),
  };
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: AppTypography.labelLarge.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

/// Scales down a touch while pressed; Reduce motion keeps it still.
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.child, this.label});

  final VoidCallback onTap;
  final Widget child;
  final String? label;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down && !reduce ? 0.98 : 1,
          duration: const Duration(milliseconds: 120),
          curve: AppMotion.std,
          child: widget.child,
        ),
      ),
    );
  }
}

// ── Upcoming ─────────────────────────────────────────────────────────────

class _UpcomingList extends StatelessWidget {
  const _UpcomingList({
    super.key,
    required this.bookings,
    required this.now,
    required this.onOpen,
    required this.onPay,
    this.onFindPlace,
  });

  final List<CustomerBookingModel> bookings;
  final DateTime now;
  final ValueChanged<CustomerBookingModel> onOpen;
  final ValueChanged<CustomerBookingModel> onPay;
  final VoidCallback? onFindPlace;

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return _Empty(onFindPlace: onFindPlace);
    }
    final List<CustomerBookingModel> held = bookings
        .where((b) => b.needsPayment)
        .toList();
    final List<CustomerBookingModel> booked = bookings
        .where((b) => !b.needsPayment)
        .toList();
    final CustomerBookingModel? next = booked.isEmpty ? null : booked.first;
    final List<CustomerBookingModel> later = booked.skip(1).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final b in held)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _HeldCard(
                booking: b,
                now: now,
                onPay: () => onPay(b),
                onOpen: () => onOpen(b),
              ),
            ),
          if (next != null) ...<Widget>[
            const _Label('Next'),
            _NextCard(booking: next, now: now, onOpen: () => onOpen(next)),
          ],
          if (later.isNotEmpty) ...<Widget>[
            const _Label('Later'),
            for (int i = 0; i < later.length; i++)
              _Row(
                booking: later[i],
                first: i == 0,
                subtitle: '${_when(later[i], now)} · ${later[i].service.name}',
                trailing: Text(
                  _relative(later[i], now),
                  style: AppTypography.labelLarge.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () => onOpen(later[i]),
              ),
          ],
        ],
      ),
    );
  }
}

/// A time chosen but not yet paid: held for 15 minutes, on a violet tint,
/// with a ring that empties and Pay.
class _HeldCard extends StatelessWidget {
  const _HeldCard({
    required this.booking,
    required this.now,
    required this.onPay,
    required this.onOpen,
  });

  final CustomerBookingModel booking;
  final DateTime now;
  final VoidCallback onPay;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final DateTime? payBy = booking.deposit?.payBy;
    final Duration left = payBy == null ? Duration.zero : payBy.difference(now);
    final bool open = left > Duration.zero;
    final double share = open
        ? (left.inMilliseconds / _hold.inMilliseconds).clamp(0.0, 1.0)
        : 0;
    final String mmss =
        '${left.inMinutes.clamp(0, 99)}:'
        '${(left.inSeconds % 60).clamp(0, 59).toString().padLeft(2, '0')}';
    final double amount = booking.deposit?.amountETB ?? 0;

    return _Press(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primaryMuted),
        ),
        child: Row(
          children: <Widget>[
            Semantics(
              label: open ? '$mmss left to pay' : 'Time to pay is over',
              child: SizedBox(
                width: 52,
                height: 52,
                child: CustomPaint(
                  painter: _RingPainter(share),
                  child: Center(
                    child: ExcludeSemantics(
                      child: Text(
                        open ? mmss : '0:00',
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryHover,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    open
                        ? 'Finish paying to keep this time'
                        : 'The time to pay is over',
                    style: AppTypography.titleSmall.copyWith(
                      fontSize: 15,
                      height: 21 / 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${booking.provider.name} · ${_when(booking, now)}',
                    style: AppTypography.bodySmall.copyWith(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (open) ...<Widget>[
              const SizedBox(width: 10),
              SizedBox(
                height: 40,
                child: FilledButton(
                  onPressed: onPay,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: const StadiumBorder(),
                    textStyle: AppTypography.labelLarge.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text('Pay ${formatEtb(amount)}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The hold left, drawn as a violet ring that empties clockwise.
class _RingPainter extends CustomPainter {
  const _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2 - 4;
    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = AppColors.primaryMuted;
    canvas.drawCircle(c, r, track);
    if (share <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * share,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.primaryHover,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share;
}

/// The next visit, large: the day, the time, the place and Directions.
class _NextCard extends StatelessWidget {
  const _NextCard({
    required this.booking,
    required this.now,
    required this.onOpen,
  });

  final CustomerBookingModel booking;
  final DateTime now;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final CustomerBookingModel b = booking;
    final DepositInfo? d = b.deposit;
    final String placeLine = <String>[
      if (b.provider.location.isNotEmpty) b.provider.location,
      if (b.status == BookingStatus.pending)
        'waiting for them to accept'
      else if (d != null && d.paid)
        'deposit paid ${formatEtb(d.amountETB)}'
      else
        'pay at the business',
    ].join(' · ');

    return _Press(
      onTap: onOpen,
      label: '${b.provider.name}, ${_when(b, now)}',
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x0A1E0A3C),
              blurRadius: 14,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 56,
                    height: 62,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          _days[b.date.weekday - 1].toUpperCase(),
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          '${b.date.day}',
                          style: AppTypography.titleLarge.copyWith(
                            fontSize: 24,
                            height: 28 / 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _when(b, now),
                          style: AppTypography.titleMedium.copyWith(
                            fontSize: 19,
                            height: 25 / 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${b.service.name} · ${b.formattedDuration}',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFF0F0F2)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: <Widget>[
                  _Thumb(_kindOf(b), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          b.provider.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          placeLine,
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    BotaIcons.caretRight,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
            if (b.provider.location.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _SoftButton(
                  icon: BotaIcons.navigationArrowFill,
                  label: 'Directions',
                  onTap: () => openLink(
                    context,
                    directionsTo(
                      name: b.provider.name,
                      address: b.provider.fullAddress ?? b.provider.location,
                      lat: b.provider.lat,
                      lng: b.provider.lng,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A grey button with a violet glyph (Directions, Call).
class _SoftButton extends StatelessWidget {
  const _SoftButton({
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
            Text(
              label,
              style: AppTypography.labelLarge.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One booking in a list: picture, name, a line, and something on the right.
class _Row extends StatelessWidget {
  const _Row({
    required this.booking,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.first = false,
  });

  final CustomerBookingModel booking;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) => _Press(
    onTap: onTap,
    label: '${booking.provider.name}, $subtitle',
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: Color(0xFFF0F0F2))),
      ),
      child: Row(
        children: <Widget>[
          _Thumb(_kindOf(booking)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  booking.provider.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({this.onFindPlace});

  final VoidCallback? onFindPlace;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 40, 30, 0),
    child: Column(
      children: <Widget>[
        const BotaGlassIcon(GlassKind.book, size: 104),
        const SizedBox(height: 18),
        Text(
          'No upcoming bookings',
          textAlign: TextAlign.center,
          style: AppTypography.titleLarge.copyWith(
            fontSize: 22,
            height: 28 / 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Text(
            'When you book a time, it shows up here with everything you '
            'need on the day.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              fontSize: 15,
              height: 22 / 15,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        if (onFindPlace != null) ...<Widget>[
          const SizedBox(height: 20),
          BotaButton(
            label: 'Find a place',
            onPressed: onFindPlace,
            expand: false,
          ),
        ],
      ],
    ),
  );
}

// ── Past ─────────────────────────────────────────────────────────────────

class _PastList extends StatelessWidget {
  const _PastList({
    super.key,
    required this.bookings,
    required this.now,
    required this.onOpen,
    required this.onRate,
    required this.onDispute,
  });

  final List<CustomerBookingModel> bookings;
  final DateTime now;
  final ValueChanged<CustomerBookingModel> onOpen;
  final void Function(CustomerBookingModel, int) onRate;
  final ValueChanged<CustomerBookingModel> onDispute;

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(30, 40, 30, 0),
        child: Text(
          'Visits you have had show up here, so you can rate them.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(
            fontSize: 15,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < bookings.length; i++)
            _PastItem(
              booking: bookings[i],
              now: now,
              first: i == 0,
              onOpen: () => onOpen(bookings[i]),
              onRate: (int k) => onRate(bookings[i], k),
              onDispute: () => onDispute(bookings[i]),
            ),
        ],
      ),
    );
  }
}

class _PastItem extends StatelessWidget {
  const _PastItem({
    required this.booking,
    required this.now,
    required this.first,
    required this.onOpen,
    required this.onRate,
    required this.onDispute,
  });

  final CustomerBookingModel booking;
  final DateTime now;
  final bool first;
  final VoidCallback onOpen;
  final ValueChanged<int> onRate;
  final VoidCallback onDispute;

  @override
  Widget build(BuildContext context) {
    final Widget? foot = _foot(context);
    return Container(
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: Color(0xFFF0F0F2))),
      ),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Row(
            booking: booking,
            first: true,
            subtitle: '${_day(booking.date)} · ${booking.service.name}',
            trailing: _statusChip(booking),
            onTap: onOpen,
          ),
          if (foot != null)
            Padding(padding: const EdgeInsets.only(left: 64), child: foot),
        ],
      ),
    );
  }

  Widget? _foot(BuildContext context) {
    final TextStyle small = AppTypography.bodySmall.copyWith(
      fontSize: 13,
      height: 18 / 13,
      color: AppColors.textSecondary,
    );
    final CustomerBookingModel b = booking;
    final NoShowInfo? noShow = b.deposit?.noShow;

    if (noShow != null) {
      if (noShow.dispute == DisputeState.open) {
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            const _Chip('Under review'),
            Text("We'll message you when it's decided.", style: small),
          ],
        );
      }
      if (b.canDispute && now.isBefore(noShow.disputeBy)) {
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text('Deposit kept · ', style: small),
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: onDispute,
                child: Text(
                  'I was there',
                  style: small.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        );
      }
      final String? line = depositSummary(b, now);
      return line == null ? null : Text(line, style: small);
    }

    if (b.status == BookingStatus.completed) {
      final int? rated = b.myRating;
      if (rated != null) {
        return Row(
          children: <Widget>[
            Text(
              'You rated ',
              style: small.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Icon(
              BotaIcons.starFill,
              size: 14,
              color: AppColors.textPrimary,
            ),
            Text(
              ' $rated',
              style: small.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      }
      if (b.canReview) {
        return Row(
          children: <Widget>[
            Expanded(child: Text('Rate your visit', style: small)),
            _StarRow(onPicked: onRate),
          ],
        );
      }
      return null;
    }

    final String? money = depositSummary(b, now);
    final String what = cancelLine(b);
    return Text(money == null ? what : '$what · $money', style: small);
  }
}

/// Who ended a booking and why: "You cancelled · My plans changed",
/// "The business cancelled · Closed that day", "The business said no".
String cancelLine(CustomerBookingModel b) {
  final String head = switch (b.status) {
    BookingStatus.declined => 'The business said no',
    BookingStatus.expired => "The business didn't answer in time",
    _ when b.cancelledByBusiness == true => 'The business cancelled',
    _ when b.cancelledByBusiness == false => 'You cancelled',
    _ => 'Cancelled',
  };
  final String? why = b.cancelReason;
  return why == null || why.isEmpty ? head : '$head · $why';
}

/// Five stars right in the list. They fill one by one up to the one tapped,
/// then the review sheet opens with that many.
class _StarRow extends StatefulWidget {
  const _StarRow({required this.onPicked});

  final ValueChanged<int> onPicked;

  @override
  State<_StarRow> createState() => _StarRowState();
}

class _StarRowState extends State<_StarRow> {
  int _on = 0;

  Future<void> _pick(int k) async {
    final bool reduce = AppMotion.reduceMotionOf(context);
    for (int i = 1; i <= k; i++) {
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() => _on = i);
      if (!reduce) await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (!reduce) await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    widget.onPicked(k);
    setState(() => _on = 0);
  }

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int k = 1; k <= 5; k++)
          Semantics(
            button: true,
            label: '$k ${k == 1 ? 'star' : 'stars'}',
            child: InkResponse(
              radius: 18,
              onTap: () => _pick(k),
              child: SizedBox(
                width: 30,
                height: 30,
                child: AnimatedScale(
                  scale: k <= _on && !reduce ? 1.15 : 1,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutBack,
                  child: Icon(
                    k <= _on ? BotaIcons.starFill : BotaIcons.star,
                    size: 20,
                    color: k <= _on
                        ? AppColors.textPrimary
                        : const Color(0xFFC9C9CF),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Booking page ─────────────────────────────────────────────────────────

typedef BookingAction =
    Future<CustomerBookingModel?> Function(CustomerBookingModel booking);

/// One booking: status, day and time, the code to show, how long free
/// cancelling lasts, the payment, the place, then Move and Cancel.
class BookingPage extends StatefulWidget {
  const BookingPage({
    super.key,
    required this.booking,
    required this.now,
    this.onPay,
    this.onMove,
    this.onCancel,
    this.onDispute,
    this.onRate,
  });

  final CustomerBookingModel booking;
  final DateTime now;
  final BookingAction? onPay;
  final BookingAction? onMove;
  final BookingAction? onCancel;
  final BookingAction? onDispute;
  final Future<void> Function(CustomerBookingModel)? onRate;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  late CustomerBookingModel _b = widget.booking;
  bool _moved = false;
  bool _busy = false;

  Future<void> _run(BookingAction? action, {bool move = false}) async {
    if (action == null || _busy) return;
    setState(() => _busy = true);
    final CustomerBookingModel? updated = await action(_b);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (updated != null) {
        _b = updated;
        if (move) _moved = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final CustomerBookingModel b = _b;
    final DateTime now = widget.now;
    final DepositInfo? d = b.deposit;
    final bool upcoming = upcomingStatuses.contains(b.status);
    final bool booked = upcoming && !b.needsPayment;
    final _Chip chip = _statusChip(b) ?? const _Chip('Completed', dot: true);
    final bool reduce = AppMotion.reduceMotionOf(context);
    final String? refund = d?.refund == null ? null : depositSummary(b, now);

    // Why Move is off, said under the button.
    final String? whyNotMove = !booked
        ? null
        : b.canReschedule
        ? (d != null && d.paid ? 'You can move a paid booking once.' : null)
        : _moved
        ? 'You have already moved this booking once.'
        : d != null && d.paid && !d.freeCancelAt(now)
        ? 'Moving is possible until free cancelling ends.'
        : 'You have already moved this booking once.';

    return FlowPage(
      title: 'Booking',
      children: <Widget>[
        Align(alignment: Alignment.centerLeft, child: chip),
        const SizedBox(height: 12),
        Text(
          b.service.name,
          style: AppTypography.titleLarge.copyWith(
            fontSize: 28,
            height: 34 / 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          <String>[
            b.provider.name,
            if (b.provider.location.isNotEmpty) b.provider.location,
          ].join(' · '),
          style: AppTypography.bodyMedium.copyWith(
            fontSize: 15,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(child: _WhenTile('Date', _day(b.date), reduce: reduce)),
            const SizedBox(width: 12),
            Expanded(
              child: _WhenTile('Time', b.slot.formattedTime, reduce: reduce),
            ),
          ],
        ),
        if (_moved)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: reduce ? 1 : 0.6, end: 1),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutBack,
                builder: (_, double s, Widget? child) =>
                    Transform.scale(scale: s, child: child),
                child: const _Chip('Moved'),
              ),
            ),
          ),
        if (upcoming && b.reference != null) _Code(reference: b.reference!),
        if (b.status == BookingStatus.cancelled ||
            b.status == BookingStatus.declined) ...<Widget>[
          const FlowTitle('What happened'),
          FlowText(cancelLine(b)),
        ],
        if (booked && d != null && d.paid) _FreeCancel(deposit: d, now: now),
        if (d != null) ...<Widget>[
          const FlowTitle('Payment'),
          PriceLine(
            d.paid ? 'Deposit, paid with Chapa' : 'Deposit, not paid yet',
            formatEtb(d.amountETB),
            strong: true,
          ),
          if (d.payAtBusinessETB > 0)
            PriceLine('Pay at the business', formatEtb(d.payAtBusinessETB)),
          if (refund != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FlowText(refund),
            ),
        ] else ...<Widget>[
          const FlowTitle('Payment'),
          PriceLine('Pay at the business', b.formattedPrice, strong: true),
        ],
        if (b.partySize > 1) ...<Widget>[
          const FlowTitle('People'),
          FlowText('${b.partySize} people, at the same time'),
        ],
        if (b.homeAddress != null) ...<Widget>[
          const FlowTitle('Home visit'),
          FlowText('${b.provider.name} comes to you: ${b.homeAddress}'),
        ],
        const FlowTitle('Place'),
        _Place(booking: b),
        if (upcoming) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _QuickAction(
                  icon: BotaIcons.calendarPlusFill,
                  label: 'Add to calendar',
                  onTap: () => _addToCalendar(context, b),
                ),
              ),
              if ((b.provider.phone ?? '').isNotEmpty) ...<Widget>[
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                    icon: BotaIcons.phoneFill,
                    label: 'Call',
                    onTap: () => openLink(context, phoneUri(b.provider.phone!)),
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 26),
        if (b.needsPayment && widget.onPay != null)
          BotaButton(
            label: 'Pay ${formatEtb(d?.amountETB ?? 0)}',
            icon: BotaIcons.lockSimpleFill,
            loading: _busy,
            onPressed: () => _run(widget.onPay),
          ),
        if (booked && widget.onMove != null) ...<Widget>[
          BotaButton(
            label: 'Move to another time',
            style: BotaButtonStyle.ghost,
            onPressed: b.canReschedule && !_busy
                ? () => _run(widget.onMove, move: true)
                : null,
          ),
          if (whyNotMove != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                whyNotMove,
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
        if (upcoming && b.canCancel && widget.onCancel != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: _busy ? null : () => _run(widget.onCancel),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: AppColors.onErrorSoft,
                textStyle: AppTypography.labelLarge.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Cancel booking'),
            ),
          ),
        if (b.canDispute &&
            d?.noShow != null &&
            now.isBefore(d!.noShow!.disputeBy) &&
            widget.onDispute != null)
          BotaButton(
            label: 'I was there',
            style: BotaButtonStyle.ghost,
            onPressed: () => _run(widget.onDispute),
          ),
        if (b.status == BookingStatus.completed &&
            b.canReview &&
            widget.onRate != null)
          BotaButton(
            label: 'Rate your visit',
            style: BotaButtonStyle.ghost,
            onPressed: () => widget.onRate!(b),
          ),
      ],
    );
  }
}

/// Date or time in a grey tile. A new value rolls in from below.
class _WhenTile extends StatelessWidget {
  const _WhenTile(this.label, this.value, {required this.reduce});

  final String label;
  final String value;
  final bool reduce;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F7F8),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
        ClipRect(
          child: AnimatedSwitcher(
            duration: reduce ? AppMotion.reducedFade : AppMotion.slow,
            switchInCurve: AppMotion.emDec,
            switchOutCurve: AppMotion.emAcc,
            transitionBuilder: (child, animation) {
              final Widget faded = FadeTransition(
                opacity: animation,
                child: child,
              );
              if (reduce) return faded;
              final bool incoming = child.key == ValueKey<String>(value);
              return SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(0, incoming ? 0.6 : -0.6),
                  end: Offset.zero,
                ).animate(animation),
                child: faded,
              );
            },
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[...previous, ?current],
            ),
            child: Text(
              value,
              key: ValueKey<String>(value),
              style: AppTypography.titleSmall.copyWith(
                fontSize: 17,
                height: 24 / 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The booking code inside a dashed outline, to show at the business.
class _Code extends StatelessWidget {
  const _Code({required this.reference});

  final String reference;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: CustomPaint(
      painter: const _DashedBorder(),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Show this at the business',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            SelectableText(
              reference,
              style: AppTypography.titleLarge.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: AppColors.textPrimary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(16),
        ).deflate(0.75),
      );
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xFFD4D4DA);
    for (final metric in outline.computeMetrics()) {
      for (double t = 0; t < metric.length; t += 9) {
        canvas.drawPath(
          metric.extractPath(t, math.min(t + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

/// How long free cancelling lasts: a bar of the time left (a week fills
/// it) and the exact moment it ends.
class _FreeCancel extends StatelessWidget {
  const _FreeCancel({required this.deposit, required this.now});

  final DepositInfo deposit;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final Duration left = deposit.freeCancelUntil.difference(now);
    final bool open = left > Duration.zero;
    final double share = open
        ? (left.inMinutes / const Duration(days: 7).inMinutes).clamp(0.04, 1.0)
        : 0;
    final bool reduce = AppMotion.reduceMotionOf(context);
    final TextStyle base = AppTypography.bodyMedium.copyWith(
      fontSize: 14,
      height: 20 / 14,
      color: const Color(0xFF4F4F4F),
    );
    final TextStyle bold = base.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    final String end = formatDayTime(deposit.freeCancelUntil);

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: <Widget>[
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0xFFEFEFF2)),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: reduce ? share : 0, end: share),
                    duration: const Duration(milliseconds: 800),
                    curve: AppMotion.emDec,
                    builder: (_, double v, _) => FractionallySizedBox(
                      widthFactor: v,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(
            open
                ? TextSpan(
                    style: base,
                    children: <InlineSpan>[
                      const TextSpan(text: 'Free cancelling for '),
                      TextSpan(text: '${_span(left)} more', style: bold),
                      TextSpan(text: ', until $end.'),
                    ],
                  )
                : TextSpan(
                    style: base,
                    children: <InlineSpan>[
                      TextSpan(
                        text: 'Free cancelling has ended. ',
                        style: bold,
                      ),
                      TextSpan(
                        text:
                            'It closed $end. The deposit now goes to the '
                            "business if you cancel or don't come.",
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// The business: picture, name and area, and Directions.
Future<void> _addToCalendar(
  BuildContext context,
  CustomerBookingModel booking,
) async {
  HapticFeedback.selectionClick();
  final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
  bool opened = false;
  try {
    opened = await addBookingToCalendar(booking);
  } on Exception {
    opened = false;
  }
  if (!opened) {
    m.showSnackBar(
      const SnackBar(content: Text('No calendar app on this phone.')),
    );
  }
}

/// A quiet half-width button under the place: Add to calendar, Call.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: AppColors.textPrimary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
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

class _Place extends StatelessWidget {
  const _Place({required this.booking});

  final CustomerBookingModel booking;

  @override
  Widget build(BuildContext context) {
    final String where = booking.provider.location;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          _Thumb(_kindOf(booking), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  booking.provider.name,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (where.isNotEmpty)
                  Text(
                    where,
                    style: AppTypography.bodySmall.copyWith(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (where.isNotEmpty)
            IconButton(
              tooltip: 'Directions',
              onPressed: () => openLink(
                context,
                directionsTo(
                  name: booking.provider.name,
                  address:
                      booking.provider.fullAddress ?? booking.provider.location,
                  lat: booking.provider.lat,
                  lng: booking.provider.lng,
                ),
              ),
              icon: const Icon(
                BotaIcons.navigationArrowFill,
                size: 20,
                color: AppColors.primary,
              ),
            ),
        ],
      ),
    );
  }
}

/// "Cancel this booking?" with what happens to the money said first.
/// The reasons a customer can give; the business sees the one picked.
const List<String> kCustomerCancelReasons = <String>[
  'My plans changed',
  'I booked by mistake',
  'I found another time',
  "I'm not feeling well",
];

class CancelSheet extends StatefulWidget {
  const CancelSheet({super.key, required this.booking, required this.now});

  final CustomerBookingModel booking;
  final DateTime now;

  @override
  State<CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<CancelSheet> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    final CustomerBookingModel b = widget.booking;
    final DateTime now = widget.now;
    final DepositInfo? d = b.deposit;
    final bool paid = d != null && d.paid;
    final bool early = paid && d.freeCancelAt(now);
    final String note = cancelConsequence(b, now);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Cancel this booking?',
              style: AppTypography.titleLarge.copyWith(
                fontSize: 22,
                height: 28 / 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${b.service.name} at ${b.provider.name}, ${_when(b, now)}.',
              style: AppTypography.bodyMedium.copyWith(
                fontSize: 15,
                height: 22 / 15,
                color: AppColors.textSecondary,
              ),
            ),
            if (paid) ...<Widget>[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: early ? AppColors.primarySoft : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      early
                          ? BotaIcons.checkCircleFill
                          : BotaIcons.warningCircle,
                      size: 18,
                      color: early ? AppColors.primary : AppColors.textPrimary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        note,
                        style: AppTypography.bodyMedium.copyWith(
                          fontSize: 14,
                          height: 21 / 14,
                          color: early
                              ? const Color(0xFF4A1D80)
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Why? (optional)',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ReasonChips(
              reasons: kCustomerCancelReasons,
              selected: _reason,
              onSelected: (String? r) => setState(() => _reason = r),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: BotaButton(
                    label: 'Keep it',
                    style: BotaButtonStyle.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_reason ?? ''),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                      textStyle: AppTypography.labelLarge.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Yes, cancel'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
