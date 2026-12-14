import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/idempotency_key.dart';
import '../services/calendar_service.dart';
import '../services/links.dart';
import '../widgets/booking_flow_parts.dart';
import 'pay_deposit_screen.dart';

/// Review and pay, then "You're booked" (approved booking prototype).
///
/// Review shows the booking card with Change, the price split (the deposit
/// paid now and the rest at the business) and the cancelling rule, with a
/// glass Pay bar. Paying holds the time on the server and opens
/// [PayDepositScreen]; once paid, the page becomes "You're booked": a
/// violet circle springs in, the check draws, and the ticket shows the
/// code to show at the business.
class BookingConfirmationScreen extends StatefulWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.draft,
    this.customerName = '',
    this.customerPhone = '',
    this.onConfirm,
    this.onViewBooking,
    this.onBackToHome,
    this.payDeposit,
  });

  /// Opens the pay step for a held booking; returns the booking once paid,
  /// or null if the customer left without paying. Tests replace it.
  final Future<CustomerBookingModel?> Function(
    BuildContext context,
    CustomerBookingModel booking,
  )?
  payDeposit;

  /// The complete booking selection to confirm.
  final BookingDraftModel draft;

  /// Customer identity display fields.
  final String customerName;
  final String customerPhone;

  /// Called when the customer confirms; returns the database booking.
  final Future<CustomerBookingModel> Function(BookingDraftModel draft)?
  onConfirm;

  /// Opens the Bookings tab.
  final VoidCallback? onViewBooking;

  /// Back to Home (Done).
  final VoidCallback? onBackToHome;

  @override
  State<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  bool _submitting = false;
  String? _reference;
  String? _submitError;
  bool _pendingApproval = false;
  CustomerBookingModel? _booking;

  /// Booked, but the customer left the pay step: the time is only held.
  DateTime? _heldUntil;

  /// One key per booking attempt, reused if the connection drops so a retry
  /// gets the same booking back instead of a second one.
  String _attemptKey = newIdempotencyKey();

  Future<void> _handleConfirm() async {
    if (_submitting) return;
    HapticFeedback.lightImpact();
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    CustomerBookingModel? booking;
    try {
      final handler = widget.onConfirm;
      if (handler != null) {
        booking = await handler(widget.draft);
      } else {
        final draft = widget.draft;
        booking = await CustomerApi.instance.createBooking(
          providerId: draft.provider.id,
          serviceId: draft.service.id,
          scheduledAt: DateTime.parse(draft.slot.id),
          partySize: draft.partySize,
          homeAddress: draft.homeAddress,
          homeLat: draft.homeLat,
          homeLng: draft.homeLng,
          idempotencyKey: _attemptKey,
        );
      }
    } on ApiException catch (error) {
      if (!keepKeyAfter(error.code)) _attemptKey = newIdempotencyKey();
      if (mounted) {
        setState(() {
          _submitError =
              error.code == 'SLOT_TAKEN' || error.code == 'SLOT_UNAVAILABLE'
              ? 'Someone just took that time. Tap Change and pick another.'
              : error.message;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() => _submitError = 'Booking failed. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }

    if (booking == null || !mounted) return;

    if (booking.needsPayment) {
      final open = widget.payDeposit ?? _openPayStep;
      final CustomerBookingModel? paid = await open(context, booking);
      if (!mounted) return;
      if (paid == null) {
        setState(() {
          _heldUntil = booking!.deposit?.payBy;
          _booking = booking;
          _reference = booking.reference ?? booking.id;
        });
        return;
      }
      booking = paid;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _booking = booking;
      _pendingApproval = booking!.status == BookingStatus.pending;
      _reference = booking.reference ?? booking.id;
    });
  }

  static Future<CustomerBookingModel?> _openPayStep(
    BuildContext context,
    CustomerBookingModel booking,
  ) => Navigator.of(context).push<CustomerBookingModel>(
    MaterialPageRoute<CustomerBookingModel>(
      builder: (_) => PayDepositScreen(booking: booking),
    ),
  );

  void _goHome() =>
      (widget.onBackToHome ??
      () => Navigator.of(
        context,
      ).popUntil((Route<dynamic> route) => route.isFirst))();

  @override
  Widget build(BuildContext context) {
    final String? reference = _reference;
    if (reference != null) {
      return _BookedView(
        draft: widget.draft,
        booking: _booking,
        reference: reference,
        pendingApproval: _pendingApproval,
        heldUntil: _heldUntil,
        onDone: _goHome,
        onViewBooking:
            widget.onViewBooking ??
            () => Navigator.of(
              context,
            ).popUntil((Route<dynamic> route) => route.isFirst),
      );
    }

    final BookingDraftModel draft = widget.draft;
    final ServiceModel s = draft.service;
    final double? deposit = s.depositETB;
    final bool pays = deposit != null && deposit > 0;
    final String payLabel = pays
        ? 'Pay ${s.formattedDeposit}'
        : 'Confirm booking';

    return FlowPage(
      title: pays ? 'Review and pay' : 'Review',
      bottom: BotaButton(
        label: payLabel,
        icon: pays ? BotaIcons.lockSimpleFill : null,
        loading: _submitting,
        onPressed: _submitting ? null : _handleConfirm,
      ),
      children: <Widget>[
        if (_submitError != null) FlowNotice(_submitError!, error: true),
        if (_submitError != null) const SizedBox(height: 12),
        BookingCard(
          provider: draft.provider,
          serviceLine: '${s.name} · ${s.formattedDuration}',
          rows: <(String, String)>[
            ('Date', draft.formattedDate),
            ('Time', _timeRange(draft)),
            (
              'Where',
              draft.homeAddress ??
                  draft.provider.fullAddress ??
                  draft.provider.location,
            ),
            if (draft.partySize > 1) ('People', '${draft.partySize}'),
            if (widget.customerName.isNotEmpty ||
                widget.customerPhone.isNotEmpty)
              (
                'Booked for',
                widget.customerName.isNotEmpty
                    ? widget.customerName
                    : widget.customerPhone,
              ),
          ],
          onChange: () => Navigator.of(context).maybePop(),
        ),
        const FlowTitle('Price'),
        if (draft.partySize > 1 || draft.atHome) ...<Widget>[
          PriceLine(
            draft.partySize > 1 ? '${s.name} × ${draft.partySize}' : s.name,
            formatEtb(s.priceETB * draft.partySize),
          ),
          if (draft.atHome)
            PriceLine('Home visit', formatEtb(draft.provider.homeFeeETB)),
          PriceLine('Total', draft.formattedPrice, strong: true),
          if (pays)
            const FlowText(
              'The deposit for the whole booking is shown on the next '
              'step, before you pay.',
            ),
        ] else ...<Widget>[
          PriceLine(s.name, s.formattedPrice),
          if (pays) ...<Widget>[
            PriceLine('Deposit, pay now', s.formattedDeposit!, strong: true),
            PriceLine(
              'Pay at the business',
              formatEtb(math.max(0, s.priceETB - deposit)),
            ),
          ] else
            const PriceLine('Pay at the business', 'All of it'),
        ],
        const FlowTitle('Cancelling'),
        FlowText(
          pays
              ? 'Cancel in good time and your deposit comes back, or move '
                    'the booking once. Cancel late or don\'t come, and the '
                    'business keeps the deposit. You\'ll see the exact '
                    'deadline before you pay.'
              : 'Free to cancel or move any time before your appointment.',
        ),
      ],
    );
  }
}

/// "10:30 AM to 11:30 AM".
String _timeRange(BookingDraftModel d) {
  final int start = d.slot.hour * 60 + d.slot.minute;
  final int end = start + d.service.durationMinutes;
  String fmt(int m) {
    final int h = (m ~/ 60) % 24;
    final String mm = (m % 60).toString().padLeft(2, '0');
    return '${h % 12 == 0 ? 12 : h % 12}:$mm ${h < 12 ? 'AM' : 'PM'}';
  }

  return '${fmt(start)} to ${fmt(end)}';
}

// ── You're booked ────────────────────────────────────────────────────────────

class _BookedView extends StatelessWidget {
  const _BookedView({
    required this.draft,
    required this.booking,
    required this.reference,
    required this.pendingApproval,
    required this.heldUntil,
    required this.onDone,
    required this.onViewBooking,
  });

  final BookingDraftModel draft;
  final CustomerBookingModel? booking;
  final String reference;
  final bool pendingApproval;
  final DateTime? heldUntil;
  final VoidCallback onDone;
  final VoidCallback onViewBooking;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    final bool held = heldUntil != null;
    final DepositInfo? deposit = booking?.deposit;
    final String title = held
        ? 'Pay to confirm'
        : pendingApproval
        ? 'Request sent!'
        : "You're booked";
    final String body = held
        ? 'We hold this time until ${formatDayTime(heldUntil!)}. Pay the '
              'deposit from Bookings before then, or the time is released.'
        : pendingApproval
        ? '${draft.provider.name} will look at your request. '
              "We'll text you when they answer."
        : "${draft.provider.name} has your time. We'll text you a reminder "
              'the day before.';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, 16),
              children: <Widget>[
                Center(child: _BookedMark(waiting: held || pendingApproval)),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLarge.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyLarge.copyWith(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                BookingCard(
                  provider: draft.provider,
                  serviceLine:
                      '${draft.service.name} · ${draft.service.formattedDuration}',
                  rows: <(String, String)>[
                    ('Date', draft.formattedDate),
                    ('Time', draft.formattedTime),
                    if (draft.partySize > 1) ('People', '${draft.partySize}'),
                    if (draft.atHome) ('Where', draft.homeAddress!),
                    if (deposit != null && deposit.paid) ...<(String, String)>[
                      ('Paid now', formatEtb(deposit.amountETB)),
                      ('At the business', formatEtb(deposit.payAtBusinessETB)),
                    ] else
                      ('Price', draft.formattedPrice),
                  ],
                  footer: _Code(reference: reference),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _Shortcut(
                        icon: BotaIcons.navigationArrowFill,
                        label: 'Directions',
                        onTap: () => openLink(
                          context,
                          directionsTo(
                            name: draft.provider.name,
                            address:
                                draft.provider.fullAddress ??
                                draft.provider.location,
                            lat: draft.provider.lat,
                            lng: draft.provider.lng,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Shortcut(
                        icon: BotaIcons.shareNetworkFill,
                        label: 'Share',
                        onTap: () => SharePlus.instance.share(
                          ShareParams(
                            text:
                                '${draft.service.name} at ${draft.provider.name}, '
                                '${draft.formattedDate} at ${draft.formattedTime}. '
                                'Booked on BOTA.',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: booking != null && !held
                          ? _Shortcut(
                              icon: BotaIcons.calendarPlusFill,
                              label: 'Calendar',
                              onTap: () async {
                                final ScaffoldMessengerState m =
                                    ScaffoldMessenger.of(context);
                                bool opened = false;
                                try {
                                  opened = await addBookingToCalendar(booking!);
                                } on Exception {
                                  opened = false;
                                }
                                if (!opened) {
                                  m.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'No calendar app on this phone.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            )
                          : _Shortcut(
                              icon: BotaIcons.calendarCheck,
                              label: 'Bookings',
                              onTap: onViewBooking,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, pad.bottom + 16),
            child: BotaButton(label: 'Done', onPressed: onDone),
          ),
        ],
      ),
    );
  }
}

/// "Show this at the business" with the booking code; tap to copy.
class _Code extends StatelessWidget {
  const _Code({required this.reference});

  final String reference;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Booking code $reference. Tap to copy.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: reference));
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Code copied.')));
          }
        },
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(14),
          ),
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
              Text(
                reference,
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.primaryHover,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (Rect r) => const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFFB98CF0), AppColors.primaryHover],
                ).createShader(r),
                child: Icon(icon, size: 22, color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: AppTypography.labelMedium.copyWith(
                  fontSize: 13,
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
}

/// The violet circle springs in, two rings spread from it, and the check
/// draws itself. A held or pending booking shows a clock instead of the
/// check. With Reduce motion everything is simply there.
class _BookedMark extends StatefulWidget {
  const _BookedMark({required this.waiting});

  final bool waiting;

  @override
  State<_BookedMark> createState() => _BookedMarkState();
}

class _BookedMarkState extends State<_BookedMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotionOf(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: AnimatedBuilder(
        animation: _c,
        builder: (BuildContext context, _) {
          final double v = _c.value;
          final double pop = Curves.elasticOut.transform(
            (v / 0.55).clamp(0.0, 1.0),
          );
          final double ring = Curves.easeOut.transform(
            ((v - 0.15) / 0.7).clamp(0.0, 1.0),
          );
          final double draw = Curves.easeInOut.transform(
            ((v - 0.4) / 0.45).clamp(0.0, 1.0),
          );
          return CustomPaint(
            painter: _MarkPainter(
              pop: pop,
              ring: ring,
              draw: draw,
              waiting: widget.waiting,
            ),
          );
        },
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.pop,
    required this.ring,
    required this.draw,
    required this.waiting,
  });

  final double pop;
  final double ring;
  final double draw;
  final bool waiting;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    const double r = 42;
    for (final double lag in <double>[0, 0.25]) {
      final double t = ((ring - lag) / (1 - lag)).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      canvas.drawCircle(
        c,
        r + 26 * t,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.primary.withValues(alpha: 0.35 * (1 - t)),
      );
    }
    canvas.drawCircle(c, r * pop, Paint()..color = AppColors.primary);
    if (draw <= 0) return;
    final Paint ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    final Path path = waiting
        ? (Path()
            ..moveTo(c.dx, c.dy - 16)
            ..lineTo(c.dx, c.dy)
            ..lineTo(c.dx + 12, c.dy + 8))
        : (Path()
            ..moveTo(c.dx - 16, c.dy + 1.5)
            ..lineTo(c.dx - 5.5, c.dy + 12)
            ..lineTo(c.dx + 17, c.dy - 11));
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * draw), ink);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.pop != pop || old.ring != ring || old.draw != draw;
}
