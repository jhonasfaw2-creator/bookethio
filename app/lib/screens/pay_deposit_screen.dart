import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/pen_loader.dart';
import '../widgets/booking_flow_parts.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';

/// What [PayDepositScreen] needs from the server; tests pass a fake.
abstract interface class DepositPayments {
  Future<List<String>> listPaymentMethods();
  Future<PaymentCheckout> startPayment(String bookingId, String method);
  Future<CustomerBookingModel> checkPayment(String bookingId);
}

class _LiveDepositPayments implements DepositPayments {
  const _LiveDepositPayments();

  @override
  Future<List<String>> listPaymentMethods() =>
      CustomerApi.instance.listPaymentMethods();

  @override
  Future<PaymentCheckout> startPayment(String bookingId, String method) =>
      CustomerApi.instance.startPayment(bookingId, method);

  @override
  Future<CustomerBookingModel> checkPayment(String bookingId) =>
      CustomerApi.instance.checkPayment(bookingId);
}

/// Opens a checkout page outside the app; tests replace it.
typedef CheckoutOpener = Future<bool> Function(Uri url);

Future<bool> _openOutside(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Paying a held booking's deposit (BOTA decision 25).
///
/// The customer picks a way to pay and finishes on the payment company's
/// page. Coming back to the app, the screen asks the server to check, and
/// it keeps checking every few seconds while open, so the booking confirms
/// on its own (Stripe: fulfil from the return as well as the webhook).
/// Pops with the confirmed booking, or null if the customer leaves first.
class PayDepositScreen extends StatefulWidget {
  const PayDepositScreen({
    super.key,
    required this.booking,
    this.payments = const _LiveDepositPayments(),
    this.openCheckout = _openOutside,
    this.pollEvery = const Duration(seconds: 5),
    this.now = DateTime.now,
  });

  final CustomerBookingModel booking;
  final DepositPayments payments;
  final CheckoutOpener openCheckout;
  final Duration pollEvery;
  final DateTime Function() now;

  @override
  State<PayDepositScreen> createState() => _PayDepositScreenState();
}

class _PayDepositScreenState extends State<PayDepositScreen>
    with WidgetsBindingObserver {
  List<String>? _methods;
  String? _loadError;
  String? _method;
  bool _starting = false;
  bool _checking = false;
  bool _opened = false;
  String? _message;
  Timer? _tick;
  Timer? _poll;

  DepositInfo? get _deposit => widget.booking.deposit;
  DateTime? get _payBy => _deposit?.payBy;
  bool get _timeOver {
    final DateTime? payBy = _payBy;
    return payBy != null && !widget.now().isBefore(payBy);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _loadMethods();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _opened) _check();
  }

  Future<void> _loadMethods() async {
    setState(() => _loadError = null);
    try {
      final List<String> methods = (await widget.payments.listPaymentMethods())
          .where(_methodLabels.containsKey)
          .toList();
      if (!mounted) return;
      setState(() {
        _methods = methods;
        _method = methods.isEmpty ? null : methods.first;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _pay() async {
    final String? method = _method;
    if (method == null || _starting) return;
    setState(() {
      _starting = true;
      _message = null;
    });
    try {
      final PaymentCheckout checkout = await widget.payments.startPayment(
        widget.booking.id,
        method,
      );
      final bool opened = await widget.openCheckout(
        Uri.parse(checkout.checkoutUrl),
      );
      if (!mounted) return;
      setState(() {
        _opened = true;
        _message = opened
            ? null
            : "Couldn't open the payment page on this phone.";
      });
      _poll?.cancel();
      _poll = Timer.periodic(widget.pollEvery, (_) => _check(quiet: true));
    } on ApiException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Asks the server how the payment went. Pops when it's confirmed.
  Future<void> _check({bool quiet = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final CustomerBookingModel updated = await widget.payments.checkPayment(
        widget.booking.id,
      );
      if (!mounted) return;
      if (!updated.needsPayment && updated.deposit?.paid == true) {
        _poll?.cancel();
        Navigator.of(context).pop(updated);
        return;
      }
      if (!quiet) {
        setState(
          () => _message = updated.needsPayment
              ? "We haven't received the payment yet. If you paid, it can take a moment."
              : 'This booking is no longer waiting for payment.',
        );
      }
    } on ApiException catch (e) {
      if (mounted && !quiet) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DepositInfo? deposit = _deposit;
    final CustomerBookingModel booking = widget.booking;
    final String amount = deposit == null ? '' : formatEtb(deposit.amountETB);
    final List<String> methods = _methods ?? const <String>[];

    return FlowPage(
      title: 'Pay the deposit',
      bottom: _timeOver
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                BotaButton(
                  label: _opened
                      ? 'Open the payment page again'
                      : 'Pay $amount'.trim(),
                  icon: _opened ? null : BotaIcons.lockSimpleFill,
                  loading: _starting,
                  onPressed: _method == null || _starting ? null : _pay,
                ),
                if (_opened) ...<Widget>[
                  const SizedBox(height: 8),
                  BotaButton(
                    label: _checking ? 'Checking…' : "I've paid, check now",
                    style: BotaButtonStyle.ghost,
                    onPressed: _checking ? null : _check,
                  ),
                ],
              ],
            ),
      children: <Widget>[
        _HoldRow(payBy: _payBy, now: widget.now(), timeOver: _timeOver),
        if (_message != null) FlowNotice(_message!),
        const SizedBox(height: 14),
        BookingCard(
          provider: booking.provider,
          serviceLine: booking.service.name,
          rows: <(String, String)>[
            ('Date', booking.formattedDate),
            ('Time', booking.slot.formattedTime),
          ],
        ),
        if (deposit != null) ...<Widget>[
          const FlowTitle('Price'),
          PriceLine('Pay now', formatEtb(deposit.amountETB), strong: true),
          PriceLine('At the business', formatEtb(deposit.payAtBusinessETB)),
        ],
        if (_opened && !_timeOver)
          const _Waiting()
        else if (!_timeOver) ...<Widget>[
          const FlowTitle('Pay with'),
          if (_loadError != null)
            FlowNotice(
              _loadError!,
              action: TextButton(
                onPressed: _loadMethods,
                child: const Text('Try again'),
              ),
            )
          else if (_methods == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: PenLoader(size: 48)),
            )
          else if (methods.isEmpty)
            const FlowNotice(
              "Paying in the app isn't available right now. Please try again later.",
            )
          else ...<Widget>[
            for (final String m in methods)
              _MethodTile(
                method: m,
                selected: m == _method,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _method = m);
                },
              ),
            if (!methods.contains('telebirr')) const _ComingSoonTile(),
            const _SecureNote(),
          ],
        ],
        if (deposit != null) ...<Widget>[
          const FlowTitle('Cancelling'),
          _PolicyText(deposit: deposit),
        ],
      ],
    );
  }
}

const Map<String, (String, String)> _methodLabels = <String, (String, String)>{
  'chapa': ('Chapa', 'telebirr, CBE Birr or a bank card'),
  'telebirr': ('telebirr', 'Pay from your telebirr wallet'),
  'mock': ('Test payment', 'Development only: no money moves'),
};

/// A way to pay, with an ink ring that fills when chosen (choices are ink;
/// violet is kept for the Pay button).
class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final String method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (String title, String subtitle) = _methodLabels[method]!;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.textPrimary : const Color(0xFFDDDDDD),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppTypography.titleSmall.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? AppColors.textPrimary
                        : const Color(0xFFB9B9BE),
                    width: selected ? 7 : 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// telebirr direct waits for Ethio Telecom's merchant approval.
class _ComingSoonTile extends StatelessWidget {
  const _ComingSoonTile();

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFDDDDDD)),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'telebirr',
                    style: AppTypography.titleSmall.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Straight from your wallet',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Coming soon',
              style: AppTypography.labelMedium.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecureNote extends StatelessWidget {
  const _SecureNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            BotaIcons.lockSimpleFill,
            size: 14,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Chapa opens its secure page, where you pay with telebirr, CBE '
            'Birr or a bank card. BOTA never sees your PIN or card number.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shown after the payment page opens: the pen-line loader while the
/// server waits to hear from Chapa.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 22),
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: <Widget>[
        const PenLoader(size: 64, semanticsLabel: 'Waiting for the payment'),
        const SizedBox(height: 12),
        Text(
          'Finish paying on Chapa',
          style: AppTypography.titleSmall.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          "Come back here when you're done. We confirm your booking as soon "
          'as Chapa tells us.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}

/// A ring that empties as the hold runs out, and the words beside it.
class _HoldRow extends StatelessWidget {
  const _HoldRow({
    required this.payBy,
    required this.now,
    required this.timeOver,
  });

  final DateTime? payBy;
  final DateTime now;
  final bool timeOver;

  /// The server holds an unpaid booking for 15 minutes.
  static const Duration _hold = Duration(minutes: 15);

  @override
  Widget build(BuildContext context) {
    final DateTime? until = payBy;
    if (until == null) return const SizedBox.shrink();
    final Duration left = until.difference(now);
    final double share = timeOver
        ? 0
        : (left.inMilliseconds / _hold.inMilliseconds).clamp(0.0, 1.0);
    final String text = timeOver
        ? 'The time to pay is over and this time was released. Please book again.'
        : 'We hold this time for you for ${_mmss(left)}. Pay before then to confirm it.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: timeOver ? AppColors.errorSoft : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              value: share,
              strokeWidth: 3.5,
              backgroundColor: AppColors.primaryMuted,
              color: timeOver ? AppColors.error : AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: AppTypography.bodyMedium.copyWith(
                color: timeOver ? AppColors.error : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _mmss(Duration d) {
  final int s = d.inSeconds.clamp(0, 99 * 60);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The deposit rules, in plain words, before the customer pays.
class _PolicyText extends StatelessWidget {
  const _PolicyText({required this.deposit});

  final DepositInfo deposit;

  @override
  Widget build(BuildContext context) => FlowText(
    'Free cancellation until ${formatDayTime(deposit.freeCancelUntil)}: '
    'your deposit comes back to you, or you can move the booking once. '
    'After that, or if you don\'t come, the business keeps the deposit.',
  );
}

/// "Thu 10 Dec, 2:30 PM" in the phone's time zone.
String formatDayTime(DateTime t) {
  const List<String> days = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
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
  final int hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final String minute = t.minute.toString().padLeft(2, '0');
  final String ampm = t.hour < 12 ? 'AM' : 'PM';
  return '${days[t.weekday - 1]} ${t.day} ${months[t.month - 1]}, $hour:$minute $ampm';
}
