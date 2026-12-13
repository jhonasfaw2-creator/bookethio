import 'package:flutter/material.dart';

import '../models/booking_models.dart';
import 'pay_deposit_screen.dart';
import '../models/service_model.dart' show formatEtb;

export 'bookings_screen.dart' show BookingsScreen;
export 'you_screen.dart' show ProfileScreen;
export 'search_screen.dart' show SearchScreen;

/// One line about the deposit on a booking card, or null when there is none.
String? depositSummary(CustomerBookingModel booking, DateTime now) {
  final DepositInfo? d = booking.deposit;
  if (d == null) return null;
  final DepositRefund? refund = d.refund;
  if (refund != null) {
    final String amount = formatEtb(refund.amountETB);
    return switch (refund.state) {
      RefundState.pending => '$amount refund on its way',
      RefundState.done => '$amount refunded',
      RefundState.failed =>
        "Your $amount refund didn't go through. We're looking into it.",
    };
  }
  final NoShowInfo? noShow = d.noShow;
  if (noShow != null) {
    final String amount = formatEtb(d.amountETB);
    return switch (noShow.dispute) {
      DisputeState.open =>
        'Marked as a no-show. We are looking at your dispute.',
      DisputeState.rejected =>
        'Marked as a no-show. The no-show stands; the business keeps the '
            '$amount deposit.',
      DisputeState.refunded => 'Your dispute was accepted.',
      null when noShow.canDispute && now.isBefore(noShow.disputeBy) =>
        'Marked as a no-show, so the business keeps the $amount deposit. '
            'Were you there? Dispute it by ${formatDayTime(noShow.disputeBy)}.',
      null => 'Marked as a no-show. The business kept the $amount deposit.',
    };
  }
  if (!d.paid) {
    final DateTime? payBy = d.payBy;
    if (booking.needsPayment && payBy != null && now.isBefore(payBy)) {
      return 'Held until ${formatDayTime(payBy)}. '
          '${formatEtb(d.payAtBusinessETB)} at the business.';
    }
    return null;
  }
  final String rest = d.payAtBusinessETB > 0
      ? ' · ${formatEtb(d.payAtBusinessETB)} at the business'
      : '';
  return 'Deposit ${formatEtb(d.amountETB)} paid$rest';
}

/// What cancelling does to the money, said before the customer decides.
String cancelConsequence(CustomerBookingModel booking, DateTime now) {
  final String place = booking.provider.name;
  final DepositInfo? d = booking.deposit;
  if (d == null || !d.paid) {
    return 'Cancel your appointment at $place?';
  }
  final String amount = formatEtb(d.amountETB);
  if (d.freeCancelAt(now)) {
    return "Your $amount deposit comes back through Chapa, less Chapa's "
        'small fee.';
  }
  return 'It is too late for a free cancellation, so the $amount deposit '
      "goes to $place. You won't pay the rest.";
}

/// Asks why the customer disputes a no-show. Pops with the reason, or null.
class DisputeDialog extends StatefulWidget {
  const DisputeDialog({super.key, required this.booking});

  final CustomerBookingModel booking;

  @override
  State<DisputeDialog> createState() => _DisputeDialogState();
}

class _DisputeDialogState extends State<DisputeDialog> {
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String reason = _reason.text.trim();
    return AlertDialog(
      title: const Text('Were you there?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${widget.booking.provider.name} says you didn\'t come. Tell us '
            'what happened. BOTA decides, and refunds the deposit if you '
            'were there. You can dispute once.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLength: 500,
            maxLines: 4,
            minLines: 2,
            autofocus: true,
            decoration: const InputDecoration(
              hintText:
                  'For example: I arrived at 10:05 and the shop was closed.',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.pop(context, reason),
          child: const Text('Send dispute'),
        ),
      ],
    );
  }
}
