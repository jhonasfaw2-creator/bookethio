import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_payments.dart';
import '../../models/service_model.dart' show formatEtb;
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

String _when(DateTime d) =>
    '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';

String _errorText(Object? e, String fallback) =>
    e is ApiException ? e.message : fallback;

/// Money that needs a person (BOTA decision 28): failed refunds and no-show
/// disputes first, then what BOTA owes businesses, then every payment.
class AdminPaymentsScreen extends StatelessWidget {
  const AdminPaymentsScreen({super.key, this.source});

  /// Defaults to the server.
  final AdminPaymentsSource? source;

  @override
  Widget build(BuildContext context) {
    final AdminPaymentsSource src = source ?? AdminApi.instance;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: const BotaAppBar(
          title: 'Payments',
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Needs attention'),
              Tab(text: 'Owed'),
              Tab(text: 'All payments'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _AttentionTab(source: src),
            _OwedTab(source: src),
            _PaymentsTab(source: src),
          ],
        ),
      ),
    );
  }
}

/// Runs an admin action, then reports how it went in a snack bar.
Future<bool> _act(
  BuildContext context,
  Future<void> Function() work,
  String done,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await work();
    messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Asks for a note (and an optional yes/no) before an action.
Future<String?> _askNote(
  BuildContext context, {
  required String title,
  required String message,
  required String hint,
  required String confirm,
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _NoteDialog(title: title, message: message, hint: hint, confirm: confirm),
);

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.message,
    required this.hint,
    required this.confirm,
  });
  final String title;
  final String message;
  final String hint;
  final String confirm;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = _note.text.trim();
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 500,
            maxLines: 3,
            minLines: 1,
            autofocus: true,
            decoration: InputDecoration(hintText: widget.hint),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: note.length < 3
              ? null
              : () => Navigator.pop(context, note),
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}

class _Loaded<T> extends StatelessWidget {
  const _Loaded({
    required this.future,
    required this.onRetry,
    required this.builder,
    required this.what,
  });
  final Future<T> future;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;
  final String what;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return AdminLoadError(
          message: _errorText(snapshot.error, 'Could not load $what.'),
          onRetry: onRetry,
        );
      }
      return builder(snapshot.data as T);
    },
  );
}

// ── Needs attention ──────────────────────────────────────────────────────────

class _AttentionTab extends StatefulWidget {
  const _AttentionTab({required this.source});
  final AdminPaymentsSource source;
  @override
  State<_AttentionTab> createState() => _AttentionTabState();
}

typedef _Attention = ({List<AdminDispute> disputes, List<AdminRefund> refunds});

class _AttentionTabState extends State<_AttentionTab> {
  late Future<_Attention> _data = _load();

  Future<_Attention> _load() async {
    final disputes = widget.source.openDisputes();
    final refunds = widget.source.failedRefunds();
    return (disputes: await disputes, refunds: await refunds);
  }

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _decide(AdminDispute d, bool refund) async {
    final note = await _askNote(
      context,
      title: refund ? 'Refund the customer?' : 'Keep the no-show?',
      message: refund
          ? '${d.customerName} gets everything they paid back. Both sides '
                'see your note.'
          : '${d.businessName} keeps the ${formatEtb(d.depositETB)} deposit. '
                'Both sides see your note.',
      hint: refund
          ? 'For example: the shop was closed that morning.'
          : 'For example: the business showed the empty appointment.',
      confirm: refund ? 'Refund' : 'Keep no-show',
    );
    if (note == null || !mounted) return;
    final ok = await _act(
      context,
      () => widget.source.decideDispute(d.id, refund: refund, note: note),
      refund
          ? 'Refund queued. Both sides told.'
          : 'No-show kept. Both sides told.',
    );
    if (ok) _reload();
  }

  Future<void> _retry(AdminRefund r) async {
    final ok = await _act(
      context,
      () => widget.source.retryRefund(r.id),
      'Refund will be tried again in a minute.',
    );
    if (ok) _reload();
  }

  Future<void> _resolve(AdminRefund r) async {
    final note = await _askNote(
      context,
      title: 'Settled by hand?',
      message:
          'Only if you sent ${formatEtb(r.amountETB)} to ${r.customerName ?? 'the customer'} '
          'another way. Say how, with the transfer reference.',
      hint: 'For example: telebirr transfer, ref TX123',
      confirm: 'Mark settled',
    );
    if (note == null || !mounted) return;
    final ok = await _act(
      context,
      () => widget.source.resolveRefund(r.id, note),
      'Marked as settled.',
    );
    if (ok) _reload();
  }

  @override
  Widget build(BuildContext context) => _Loaded<_Attention>(
    future: _data,
    onRetry: _reload,
    what: 'payments that need attention',
    builder: (data) {
      if (data.disputes.isEmpty && data.refunds.isEmpty) {
        return const AdminEmptyState(
          message: 'Nothing needs you right now.',
          icon: BotaIcons.checkCircleFill,
        );
      }
      return RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (data.disputes.isNotEmpty) ...[
              AdminSectionHeader(
                title: 'No-show disputes',
                subtitle: '${data.disputes.length} waiting for a decision',
              ),
              for (final d in data.disputes) ...[
                _DisputeCard(
                  dispute: d,
                  onRefund: () => _decide(d, true),
                  onReject: () => _decide(d, false),
                ),
                const SizedBox(height: 10),
              ],
            ],
            if (data.refunds.isNotEmpty) ...[
              AdminSectionHeader(
                title: 'Refunds that failed',
                subtitle: 'The customer is still owed this money',
              ),
              for (final r in data.refunds) ...[
                _FailedRefundCard(
                  refund: r,
                  onRetry: () => _retry(r),
                  onResolve: () => _resolve(r),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ),
      );
    },
  );
}

class _DisputeCard extends StatelessWidget {
  const _DisputeCard({
    required this.dispute,
    required this.onRefund,
    required this.onReject,
  });
  final AdminDispute dispute;
  final VoidCallback onRefund;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final d = dispute;
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${d.serviceName} · ${d.bookingReference}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                formatEtb(d.depositETB),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${d.customerName} (${d.customerPhone}) vs ${d.businessName} '
            '(${d.businessPhone})',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          Text(
            'Appointment ${_when(d.scheduledAt)}'
            '${d.noShowAt != null ? ' · marked ${_when(d.noShowAt!)}' : ''}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '“${d.reason}”',
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  child: const Text('Keep no-show'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: onRefund,
                  child: const Text('Refund customer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FailedRefundCard extends StatelessWidget {
  const _FailedRefundCard({
    required this.refund,
    required this.onRetry,
    required this.onResolve,
  });
  final AdminRefund refund;
  final VoidCallback onRetry;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final r = refund;
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r.customerName ?? 'Customer'} · ${r.bookingReference ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                formatEtb(r.amountETB),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${refundReasonLabel(r.reason)} · ${r.businessName ?? ''} · '
            '${r.gateway ?? ''}',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          if (r.customerPhone != null)
            Text(
              r.customerPhone!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          if (r.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              r.lastError!,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onResolve,
                  child: const Text('Settled by hand'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Owed to businesses ──────────────────────────────────────────────────────

class _OwedTab extends StatefulWidget {
  const _OwedTab({required this.source});
  final AdminPaymentsSource source;
  @override
  State<_OwedTab> createState() => _OwedTabState();
}

class _OwedTabState extends State<_OwedTab> {
  late Future<List<OwedBusiness>> _data = widget.source.owed();

  void _reload() => setState(() {
    _data = widget.source.owed();
  });

  Future<void> _pay(OwedBusiness b) async {
    final reference = await _askNote(
      context,
      title: 'Record a payout',
      message:
          'Send ${formatEtb(b.owedETB)} to ${b.businessName}'
          '${b.hasAccount ? ' (${b.bankName}, ${b.accountName}, ${b.accountNumber})' : ''}'
          ', then enter the transfer reference here.',
      hint: 'Transfer reference',
      confirm: 'Record ${formatEtb(b.owedETB)}',
    );
    if (reference == null || !mounted) return;
    final ok = await _act(
      context,
      () => widget.source.recordPayout(
        businessId: b.businessId,
        amountETB: b.owedETB,
        reference: reference,
      ),
      'Payout recorded. ${b.businessName} was told.',
    );
    if (ok) _reload();
  }

  @override
  Widget build(BuildContext context) => _Loaded<List<OwedBusiness>>(
    future: _data,
    onRetry: _reload,
    what: 'what BOTA owes',
    builder: (rows) {
      if (rows.isEmpty) {
        return const AdminEmptyState(
          message: 'BOTA holds no deposits for any business.',
          icon: BotaIcons.bankFill,
        );
      }
      return RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => _OwedCard(
            business: rows[i],
            onPay: rows[i].owedETB > 0 ? () => _pay(rows[i]) : null,
          ),
        ),
      );
    },
  );
}

class _OwedCard extends StatelessWidget {
  const _OwedCard({required this.business, this.onPay});
  final OwedBusiness business;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final b = business;
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  b.businessName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                'Owed ${formatEtb(b.owedETB)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: b.owedETB > 0
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Earned ${formatEtb(b.earnedETB)} · sent ${formatEtb(b.paidOutETB)}'
            '${b.onHoldETB > 0 ? ' · on hold ${formatEtb(b.onHoldETB)}' : ''}',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          Text(
            b.hasAccount
                ? '${b.bankName} · ${b.accountName} · ${b.accountNumber}'
                : 'No payout account yet: ask the business to add one.',
            style: TextStyle(
              fontSize: 12,
              color: b.hasAccount ? AppColors.textSecondary : AppColors.error,
            ),
          ),
          if (onPay != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: onPay,
                child: const Text('Record payout'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── All payments ─────────────────────────────────────────────────────────────

class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab({required this.source});
  final AdminPaymentsSource source;
  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> {
  final _search = TextEditingController();
  late Future<List<AdminPayment>> _data = widget.source.payments();

  void _reload() => setState(() {
    _data = widget.source.payments(query: _search.text);
  });

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        color: AppColors.surface,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: AdminSearchBar(
          controller: _search,
          hint: 'Search by reference, customer or business',
          onChanged: (_) => _reload(),
        ),
      ),
      Expanded(
        child: _Loaded<List<AdminPayment>>(
          future: _data,
          onRetry: _reload,
          what: 'payments',
          builder: (rows) => rows.isEmpty
              ? const AdminEmptyState(
                  message: 'No payments yet.',
                  icon: BotaIcons.receiptFill,
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _PaymentRow(payment: rows[i]),
                ),
        ),
      ),
    ],
  );
}

/// One line about a payment's money, e.g. "BOTA 5 · fee 1.25 · split 45".
String paymentBreakdown(AdminPayment p) {
  final parts = <String>[
    'BOTA ${formatEtb(p.platformFeeETB)}',
    if (p.customerFeeETB > 0) 'customer fee ${formatEtb(p.customerFeeETB)}',
    if (p.splitETB > 0)
      'sent to business ${formatEtb(p.splitETB)}'
    else
      'held by BOTA',
  ];
  return parts.join(' · ');
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});
  final AdminPayment payment;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final refund = p.refund;
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${p.bookingReference} · ${p.businessName}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                formatEtb(p.amountETB),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${p.customerName} · ${p.gateway} · ${p.status.toLowerCase()} · '
            '${_when(p.paidAt ?? p.createdAt)}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          if (p.status == 'SUCCEEDED')
            Text(
              paymentBreakdown(p),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          if (refund != null)
            Text(
              'Refund ${formatEtb(refund.amountETB)} '
              '${refund.status.toLowerCase()} · ${refundReasonLabel(refund.reason)}'
              '${refund.resolvedNote != null ? ' · by hand: ${refund.resolvedNote}' : ''}',
              style: TextStyle(
                fontSize: 12,
                color: refund.status == 'FAILED'
                    ? AppColors.error
                    : AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
