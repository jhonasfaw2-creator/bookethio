import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../models/provider_booking_rules.dart';
import '../models/provider_models.dart';
import 'reason_chips.dart';
import '../models/service_model.dart' show formatEtb;
import '../design_system/bota_icons.dart';

/// One booking as the provider sees it: who, what, when, its real status,
/// and only the buttons the server will accept right now.
///
/// [onAction] sends the change; the card shows a spinner until it returns
/// and asks first before declining, cancelling or marking a no-show.
class ProviderAppointmentCard extends StatefulWidget {
  const ProviderAppointmentCard({
    super.key,
    required this.appointment,
    this.onTap,
    this.onAction,
    this.now,
  });

  final ProviderAppointmentModel appointment;
  final VoidCallback? onTap;
  final Future<void> Function(ProviderAction action, {String? reason})?
  onAction;

  /// The clock, for tests. Defaults to [DateTime.now].
  final DateTime? now;

  @override
  State<ProviderAppointmentCard> createState() =>
      _ProviderAppointmentCardState();
}

class _ProviderAppointmentCardState extends State<ProviderAppointmentCard> {
  ProviderAction? _busy;

  Future<void> _run(ProviderAction action) async {
    String? reason;
    if (action == ProviderAction.decline || action == ProviderAction.cancel) {
      final String name = widget.appointment.customerName;
      final double deposit = widget.appointment.depositPaidETB;
      final String? picked = await showBusinessCancelSheet(
        context,
        title: action == ProviderAction.decline
            ? 'Decline this request?'
            : 'Cancel this booking?',
        body: action == ProviderAction.decline
            ? "$name will be told you can't take it."
            : deposit > 0
            ? '$name will be told and gets the ${formatEtb(deposit)} '
                  'deposit back in full.'
            : '$name will be told the booking is cancelled.',
        act: action.label,
      );
      if (picked == null) return;
      reason = picked.isEmpty ? null : picked;
    } else if (action.needsConfirmation && !await _confirm(action)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = action);
    try {
      await widget.onAction!(action, reason: reason);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<bool> _confirm(ProviderAction action) async {
    final String name = widget.appointment.customerName;
    final double deposit = widget.appointment.depositPaidETB;
    final (String title, String body) = switch (action) {
      ProviderAction.decline => (
        'Decline this request?',
        '$name will be told you can\'t take it.',
      ),
      ProviderAction.cancel => (
        'Cancel this booking?',
        deposit > 0
            ? '$name will be told the booking is cancelled and gets the '
                  '${formatEtb(deposit)} deposit back in full.'
            : '$name will be told the booking is cancelled.',
      ),
      _ => (
        'Mark as no-show?',
        deposit > 0
            ? '$name didn\'t come to this booking. You keep the '
                  '${formatEtb(deposit)} deposit.'
            : '$name didn\'t come to this booking.',
      ),
    };
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(action.label),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = widget.appointment;
    final DateTime now = widget.now ?? DateTime.now();
    final List<ProviderAction> actions = widget.onAction == null
        ? const []
        : a.actionsAt(now);

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      a.customerInitial,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          a.customerPhone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(status: a.status),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: AppColors.border),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.serviceLine,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              BotaIcons.clock,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${dayLabel(a.start, now)} · '
                                '${a.formattedStart} · ${a.formattedDuration}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        a.formattedPrice,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppColors.primary,
                        ),
                      ),
                      if (a.depositPaidETB > 0)
                        Text(
                          '${formatEtb(a.depositPaidETB)} paid',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.onSuccessSoft,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (int i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _ActionButton(
                          action: actions[i],
                          primary: i == actions.length - 1,
                          busy: _busy == actions[i],
                          onPressed: _busy == null
                              ? () => _run(actions[i])
                              : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.action,
    required this.primary,
    required this.busy,
    required this.onPressed,
  });

  final ProviderAction action;
  final bool primary;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    final Widget label = busy
        ? const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(action.label, maxLines: 1);
    if (primary && !action.needsConfirmation) {
      return FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: action == ProviderAction.complete
              ? AppColors.success
              : AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          shape: shape,
        ),
        onPressed: onPressed,
        child: label,
      );
    }
    final Color color = action.needsConfirmation
        ? AppColors.error
        : AppColors.primary;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color),
        shape: shape,
      ),
      onPressed: onPressed,
      child: label,
    );
  }
}

/// The booking's real status, in its colour.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});

  final ProviderAppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      ProviderAppointmentStatus.pending => (
        AppColors.warningSoft,
        AppColors.onWarningSoft,
      ),
      ProviderAppointmentStatus.confirmed => (
        AppColors.primarySoft,
        AppColors.primary,
      ),
      ProviderAppointmentStatus.inProgress => (
        AppColors.infoSoft,
        AppColors.onInfoSoft,
      ),
      ProviderAppointmentStatus.completed => (
        AppColors.successSoft,
        AppColors.onSuccessSoft,
      ),
      _ => (AppColors.errorSoft, AppColors.onErrorSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
