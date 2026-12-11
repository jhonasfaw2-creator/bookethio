import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Pay the deposit')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          _AmountCard(booking: booking, deposit: deposit),
          const SizedBox(height: 12),
          _HoldBanner(payBy: _payBy, now: widget.now(), timeOver: _timeOver),
          const SizedBox(height: 20),
          if (_timeOver)
            const SizedBox.shrink()
          else if (_loadError != null)
            _Notice(
              text: _loadError!,
              action: TextButton(
                onPressed: _loadMethods,
                child: const Text('Try again'),
              ),
            )
          else if (_methods == null)
            const Center(child: CircularProgressIndicator())
          else if (_methods!.isEmpty)
            const _Notice(
              text:
                  "Paying in the app isn't available right now. Please try again later.",
            )
          else ...<Widget>[
            Text('How do you want to pay?', style: AppTypography.titleSmall),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _method,
              onChanged: (String? m) => setState(() => _method = m),
              child: Column(
                children: <Widget>[
                  for (final String m in _methods!)
                    _MethodTile(method: m, selected: m == _method),
                ],
              ),
            ),
          ],
          if (_message != null) ...<Widget>[
            const SizedBox(height: 12),
            _Notice(text: _message!),
          ],
          if (deposit != null) ...<Widget>[
            const SizedBox(height: 20),
            _PolicyText(deposit: deposit),
          ],
        ],
      ),
      bottomNavigationBar: _timeOver
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    FilledButton(
                      onPressed: _method == null || _starting ? null : _pay,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: _starting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppColors.onPrimary,
                              ),
                            )
                          : Text(
                              _opened
                                  ? 'Open the payment page again'
                                  : 'Pay ${deposit == null ? '' : formatEtb(deposit.amountETB)}'
                                        .trim(),
                            ),
                    ),
                    if (_opened) ...<Widget>[
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _checking ? null : _check,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: Text(
                          _checking ? 'Checking…' : "I've paid, check now",
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

const Map<String, (String, String)> _methodLabels = <String, (String, String)>{
  'chapa': ('Chapa', 'telebirr, mobile banking or a card'),
  'telebirr': ('telebirr', 'Pay from your telebirr wallet'),
  'mock': ('Test payment', 'Development only: no money moves'),
};

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.method, required this.selected});

  final String method;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final (String title, String subtitle) = _methodLabels[method]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: RadioListTile<String>(
          value: method,
          title: Text(title, style: AppTypography.titleSmall),
          subtitle: Text(subtitle, style: AppTypography.bodySmall),
        ),
      ),
    );
  }
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.booking, required this.deposit});

  final CustomerBookingModel booking;
  final DepositInfo? deposit;

  @override
  Widget build(BuildContext context) {
    final DepositInfo? d = deposit;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(booking.provider.name, style: AppTypography.titleSmall),
          const SizedBox(height: 2),
          Text(
            '${booking.service.name} · ${booking.formattedDate} · ${booking.slot.formattedTime}',
            style: AppTypography.bodySmall,
          ),
          if (d != null) ...<Widget>[
            const Divider(height: 24),
            _AmountRow(
              label: 'Pay now',
              value: formatEtb(d.amountETB),
              strong: true,
            ),
            const SizedBox(height: 6),
            _AmountRow(
              label: 'At the business',
              value: formatEtb(d.payAtBusinessETB),
            ),
          ],
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(child: Text(label, style: AppTypography.bodyMedium)),
      Text(
        value,
        style: strong
            ? AppTypography.titleMedium.copyWith(color: AppColors.primary)
            : AppTypography.bodyMedium,
      ),
    ],
  );
}

/// "Your time is held for 12:34" — or that it's over.
class _HoldBanner extends StatelessWidget {
  const _HoldBanner({
    required this.payBy,
    required this.now,
    required this.timeOver,
  });

  final DateTime? payBy;
  final DateTime now;
  final bool timeOver;

  @override
  Widget build(BuildContext context) {
    final DateTime? until = payBy;
    if (until == null) return const SizedBox.shrink();
    final Duration left = until.difference(now);
    final String text = timeOver
        ? 'The time to pay is over and this time was released. Please book again.'
        : 'We hold this time for you for ${_mmss(left)}. Pay before then to confirm it.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: timeOver ? AppColors.errorSoft : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            timeOver ? Icons.timer_off_outlined : Icons.timer_outlined,
            color: timeOver ? AppColors.error : AppColors.primary,
          ),
          const SizedBox(width: 10),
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
  Widget build(BuildContext context) => Text(
    'Free cancellation until ${formatDayTime(deposit.freeCancelUntil)}: '
    'your deposit comes back to you, or you can move the booking once. '
    'After that, or if you don\'t come, the business keeps the deposit.',
    style: AppTypography.bodySmall,
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: <Widget>[
        Expanded(child: Text(text, style: AppTypography.bodyMedium)),
        ?action,
      ],
    ),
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
