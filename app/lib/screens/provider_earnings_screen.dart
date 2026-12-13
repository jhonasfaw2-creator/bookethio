import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../models/provider_models.dart';
import '../models/service_model.dart' show formatEtb;
import '../widgets/bota_tab_bar.dart';
import 'provider_today_screen.dart' show InitialsAvatar, kBotaFeeShare;

/// One bar: a label and the business's share for that span.
@immutable
class EarningsBar {
  const EarningsBar(this.label, this.amountETB);

  final String label;
  final double amountETB;
}

/// One deposit paid in the period, with the business's share of it.
@immutable
class EarningsEntry {
  const EarningsEntry({
    required this.customerName,
    required this.serviceName,
    required this.status,
    required this.paidAt,
    required this.shareETB,
  });

  factory EarningsEntry.fromApi(Map<String, dynamic> json) => EarningsEntry(
    customerName: json['customerName'] as String? ?? 'Customer',
    serviceName: json['serviceName'] as String? ?? '',
    status: json['status'] as String? ?? '',
    paidAt: DateTime.parse(json['paidAt'] as String).toLocal(),
    shareETB: (json['shareETB'] as num?)?.toDouble() ?? 0,
  );

  final String customerName;
  final String serviceName;

  /// The booking's status now, as the server spells it ("NO_SHOW").
  final String status;
  final DateTime paidAt;
  final double shareETB;
}

/// The business's share of deposits for a week (Mon to Sun) or a month (four
/// spans), from `GET /providers/me/earnings`: by the day each was paid,
/// refunds left out.
@immutable
class EarningsSummary {
  const EarningsSummary({
    required this.bars,
    required this.recent,
    required this.total,
  });

  factory EarningsSummary.fromApi(Map<String, dynamic> json) => EarningsSummary(
    total: (json['totalETB'] as num?)?.toDouble() ?? 0,
    bars: <EarningsBar>[
      for (final Map<String, dynamic> b
          in (json['bars'] as List? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>())
        EarningsBar(
          b['label'] as String? ?? '',
          (b['amountETB'] as num?)?.toDouble() ?? 0,
        ),
    ],
    recent: <EarningsEntry>[
      for (final Map<String, dynamic> r
          in (json['recent'] as List? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>())
        EarningsEntry.fromApi(r),
    ],
  );

  final List<EarningsBar> bars;
  final List<EarningsEntry> recent;
  final double total;
}

/// Loads the summary for this week, or this month when [month].
typedef LoadEarnings = Future<EarningsSummary> Function({required bool month});

/// Earnings on the business side, from the approved prototype: the share of
/// deposits after BOTA's cut as violet bars for the week or the month,
/// where Chapa sends it (or that it is waiting), and recent deposits.
class ProviderEarningsScreen extends StatefulWidget {
  const ProviderEarningsScreen({
    super.key,
    required this.load,
    required this.loadPayout,
    required this.onOpenPayout,
    this.clock,
  });

  final LoadEarnings load;
  final Future<PayoutInfo> Function() loadPayout;

  /// Opens the deposit and payout settings.
  final VoidCallback onOpenPayout;
  final DateTime Function()? clock;

  @override
  State<ProviderEarningsScreen> createState() => _ProviderEarningsScreenState();
}

class _ProviderEarningsScreenState extends State<ProviderEarningsScreen> {
  bool _month = false;
  int? _selected;
  PayoutInfo? _payout;

  /// Week and month, each loaded once and again on pull to refresh.
  final Map<bool, EarningsSummary> _sums = <bool, EarningsSummary>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPayout();
    _load();
  }

  Future<void> _load() async {
    final bool month = _month;
    setState(() => _error = null);
    try {
      final EarningsSummary sum = await widget.load(month: month);
      if (mounted) setState(() => _sums[month] = sum);
    } on Exception {
      if (mounted && month == _month) {
        setState(() => _error = 'Could not load your earnings.');
      }
    }
  }

  Future<void> _refresh() async {
    _sums.clear();
    await Future.wait(<Future<void>>[_load(), _loadPayout()]);
  }

  Future<void> _loadPayout() async {
    try {
      final PayoutInfo p = await widget.loadPayout();
      if (mounted) setState(() => _payout = p);
    } on Exception {
      // The payout card simply stays hidden.
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime now = widget.clock?.call() ?? DateTime.now();
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    final EarningsSummary sum =
        _sums[_month] ??
        EarningsSummary(
          total: 0,
          recent: const <EarningsEntry>[],
          bars: <EarningsBar>[
            for (int i = 0; i < (_month ? 4 : 7); i++) const EarningsBar('', 0),
          ],
        );
    final bool loading = _sums[_month] == null && _error == null;
    final int selected =
        _selected ??
        (_month ? ((now.day - 1) ~/ 7).clamp(0, 3) : now.weekday - 1);
    final bool reduce = AppMotion.reduceMotionOf(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        edgeOffset: pad.top,
        onRefresh: _refresh,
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
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  'Earnings',
                  style: AppTypography.display.copyWith(
                    fontSize: 34,
                    height: 40 / 34,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.9,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                "Your share of deposits, after BOTA's "
                '${(kBotaFeeShare * 100).round()}%',
                style: _muted(15),
              ),
              const SizedBox(height: 16),
              _RangeSwitch(
                month: _month,
                onChanged: (bool m) {
                  if (m == _month) return;
                  HapticFeedback.selectionClick();
                  setState(() {
                    _month = m;
                    _selected = null;
                  });
                  if (_sums[m] == null) _load();
                },
              ),
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: reduce ? AppMotion.reducedFade : AppMotion.base,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Text(
                  loading ? 'ETB …' : formatEtb(sum.total),
                  key: ValueKey<String>('${_month}_${loading}_${sum.total}'),
                  style: AppTypography.display.copyWith(
                    fontSize: 40,
                    height: 46 / 40,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _Bars(
                key: ValueKey<bool>(_month),
                bars: sum.bars,
                selected: selected,
                onSelect: (int i) {
                  HapticFeedback.selectionClick();
                  setState(() => _selected = i);
                },
              ),
              if (_payout != null) ...<Widget>[
                const SizedBox(height: 20),
                _PayoutCard(
                  payout: _payout!,
                  total: sum.total,
                  onOpen: widget.onOpenPayout,
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 22, bottom: 4),
                child: Text(
                  'Recent',
                  style: AppTypography.labelLarge.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(_error!, style: _muted(14))),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              else if (!loading && sum.recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    _month
                        ? 'No deposits this month yet.'
                        : 'No deposits this week yet.',
                    style: _muted(14),
                  ),
                ),
              for (final EarningsEntry e in sum.recent.take(10))
                _RecentRow(entry: e),
              const SizedBox(height: 14),
              Text(
                "What customers pay at your place isn't counted here. "
                'Deposits count on the day they were paid; ones given back '
                'are left out.',
                style: _muted(13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _muted(double size) => AppTypography.bodyMedium.copyWith(
  fontSize: size,
  height: 1.4,
  color: AppColors.textSecondary,
);

class _RangeSwitch extends StatelessWidget {
  const _RangeSwitch({required this.month, required this.onChanged});

  final bool month;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    Widget label(bool m, String text) => Expanded(
      child: Semantics(
        button: true,
        selected: month == m,
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => onChanged(m),
          child: SizedBox(
            height: 34,
            child: Center(
              child: Text(
                text,
                style: AppTypography.labelLarge.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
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
            alignment: month ? Alignment.centerRight : Alignment.centerLeft,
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
              label(false, 'This week'),
              label(true, 'This month'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Violet bars that grow in; the selected one is darker and shows its
/// amount above it.
class _Bars extends StatelessWidget {
  const _Bars({
    super.key,
    required this.bars,
    required this.selected,
    required this.onSelect,
  });

  final List<EarningsBar> bars;
  final int selected;
  final ValueChanged<int> onSelect;

  static const double _height = 140;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    final double max = bars.fold<double>(
      0,
      (m, b) => b.amountETB > m ? b.amountETB : m,
    );
    return SizedBox(
      height: _height + 56,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (int i = 0; i < bars.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label:
                    '${bars[i].label}: '
                    '${bars[i].amountETB > 0 ? formatEtb(bars[i].amountETB) : 'nothing yet'}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      SizedBox(
                        height: 22,
                        child: i == selected
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  bars[i].amountETB > 0
                                      ? formatEtb(bars[i].amountETB)
                                      : 'Nothing yet',
                                  style: AppTypography.labelSmall.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 4),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: reduce ? 1 : 0, end: 1),
                        duration: Duration(milliseconds: 550 + i * 40),
                        curve: AppMotion.emDec,
                        builder: (_, double v, _) => Container(
                          width: bars.length > 4 ? 22 : 40,
                          height:
                              (max <= 0
                                  ? 4
                                  : (bars[i].amountETB / max * _height).clamp(
                                      4,
                                      _height,
                                    )) *
                              v,
                          decoration: BoxDecoration(
                            color: i == selected
                                ? AppColors.primary
                                : AppColors.primaryMuted,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        bars[i].label,
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 12,
                          color: i == selected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where Chapa sends the money, or that it is waiting for an account.
class _PayoutCard extends StatelessWidget {
  const _PayoutCard({
    required this.payout,
    required this.total,
    required this.onOpen,
  });

  final PayoutInfo payout;
  final double total;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final bool waiting = !payout.hasAccount;
    final String title = waiting
        ? (total > 0
              ? '${formatEtb(total)} is waiting for you'
              : 'Add where your money goes')
        : 'Sent to ${payout.bankName ?? 'your account'} ·••• '
              '${payout.accountNumberEnd}';
    final String sub = waiting
        ? 'Add a bank or telebirr, and Chapa sends your share.'
        : 'Chapa pays your share as each deposit comes in.';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: waiting ? AppColors.primarySoft : const Color(0xFFF7F7F8),
        borderRadius: BorderRadius.circular(18),
        border: waiting ? Border.all(color: AppColors.primaryMuted) : null,
      ),
      child: Row(
        children: <Widget>[
          const Icon(BotaIcons.bankFill, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(sub, style: _muted(13)),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpen,
            style: TextButton.styleFrom(
              foregroundColor: waiting
                  ? AppColors.primaryHover
                  : AppColors.textPrimary,
            ),
            child: Text(waiting ? 'Add' : 'Edit'),
          ),
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.entry});

  final EarningsEntry entry;

  @override
  Widget build(BuildContext context) {
    final EarningsEntry e = entry;
    final String what = switch (e.status) {
      'NO_SHOW' => 'No-show, deposit kept',
      'CANCELLED' => 'Cancelled late, deposit kept',
      _ => e.serviceName.isEmpty ? 'Deposit' : '${e.serviceName} deposit',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: <Widget>[
          InitialsAvatar(e.customerName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.customerName,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(what, style: _muted(13)),
              ],
            ),
          ),
          Text(
            '+ ${formatEtb(e.shareETB)}',
            style: AppTypography.titleSmall.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
