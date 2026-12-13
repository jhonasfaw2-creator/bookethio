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

/// The deposit statuses whose money stays with the business: the visit is
/// coming, happening, done, or the customer didn't come.
const Set<ProviderAppointmentStatus> _kept = <ProviderAppointmentStatus>{
  ProviderAppointmentStatus.confirmed,
  ProviderAppointmentStatus.inProgress,
  ProviderAppointmentStatus.completed,
  ProviderAppointmentStatus.noShow,
};

/// One bar: a label and the business's share for that span.
@immutable
class EarningsBar {
  const EarningsBar(this.label, this.amountETB);

  final String label;
  final double amountETB;
}

/// The business's share of deposits for a week or a month, worked out from
/// its bookings by visit day. Cancellations are left out: the booking list
/// doesn't say whether the deposit was refunded.
@immutable
class EarningsSummary {
  const EarningsSummary({required this.bars, required this.recent});

  final List<EarningsBar> bars;
  final List<ProviderAppointmentModel> recent;

  double get total => bars.fold<double>(0, (s, b) => s + b.amountETB);

  static double shareOf(ProviderAppointmentModel a) =>
      _kept.contains(a.status) ? a.depositPaidETB * (1 - kBotaFeeShare) : 0;

  /// Monday to Sunday of the week holding [now].
  static EarningsSummary week(
    List<ProviderAppointmentModel> all,
    DateTime now,
  ) {
    final DateTime monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    const List<String> names = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    final List<double> sums = List<double>.filled(7, 0);
    for (final ProviderAppointmentModel a in all) {
      final int d = DateTime(
        a.start.year,
        a.start.month,
        a.start.day,
      ).difference(monday).inDays;
      if (d >= 0 && d < 7) sums[d] += shareOf(a);
    }
    return EarningsSummary(
      bars: <EarningsBar>[
        for (int i = 0; i < 7; i++) EarningsBar(names[i], sums[i]),
      ],
      recent: _recent(all, monday, monday.add(const Duration(days: 7))),
    );
  }

  /// The month holding [now], in spans of 1 to 7, 8 to 14, 15 to 21 and
  /// 22 to the end.
  static EarningsSummary month(
    List<ProviderAppointmentModel> all,
    DateTime now,
  ) {
    final int last = DateTime(now.year, now.month + 1, 0).day;
    final List<(int, int)> spans = <(int, int)>[
      (1, 7),
      (8, 14),
      (15, 21),
      (22, last),
    ];
    final List<double> sums = List<double>.filled(4, 0);
    for (final ProviderAppointmentModel a in all) {
      if (a.start.year != now.year || a.start.month != now.month) continue;
      for (int i = 0; i < 4; i++) {
        if (a.start.day >= spans[i].$1 && a.start.day <= spans[i].$2) {
          sums[i] += shareOf(a);
        }
      }
    }
    return EarningsSummary(
      bars: <EarningsBar>[
        for (int i = 0; i < 4; i++)
          EarningsBar('${spans[i].$1}–${spans[i].$2}', sums[i]),
      ],
      recent: _recent(
        all,
        DateTime(now.year, now.month),
        DateTime(now.year, now.month + 1),
      ),
    );
  }

  static List<ProviderAppointmentModel> _recent(
    List<ProviderAppointmentModel> all,
    DateTime from,
    DateTime to,
  ) =>
      all
          .where(
            (a) =>
                shareOf(a) > 0 &&
                !a.start.isBefore(from) &&
                a.start.isBefore(to),
          )
          .toList()
        ..sort((a, b) => b.start.compareTo(a.start));
}

/// Earnings on the business side, from the approved prototype: the share of
/// deposits after BOTA's cut as violet bars for the week or the month,
/// where Chapa sends it (or that it is waiting), and recent deposits.
class ProviderEarningsScreen extends StatefulWidget {
  const ProviderEarningsScreen({
    super.key,
    required this.appointments,
    required this.loadPayout,
    required this.onOpenPayout,
    this.clock,
  });

  final List<ProviderAppointmentModel> appointments;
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

  @override
  void initState() {
    super.initState();
    _loadPayout();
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
    final EarningsSummary sum = _month
        ? EarningsSummary.month(widget.appointments, now)
        : EarningsSummary.week(widget.appointments, now);
    final int selected =
        _selected ??
        (_month ? ((now.day - 1) ~/ 7).clamp(0, 3) : now.weekday - 1);
    final bool reduce = AppMotion.reduceMotionOf(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        edgeOffset: pad.top,
        onRefresh: _loadPayout,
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
                },
              ),
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: reduce ? AppMotion.reducedFade : AppMotion.base,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Text(
                  formatEtb(sum.total),
                  key: ValueKey<String>('${_month}_${sum.total}'),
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
              if (sum.recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    _month
                        ? 'No deposits this month yet.'
                        : 'No deposits this week yet.',
                    style: _muted(14),
                  ),
                ),
              for (final ProviderAppointmentModel a in sum.recent.take(10))
                _RecentRow(booking: a),
              const SizedBox(height: 14),
              Text(
                "What customers pay at your place isn't counted here. "
                'Worked out from your bookings by visit day; cancelled '
                'bookings are left out.',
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
  const _RecentRow({required this.booking});

  final ProviderAppointmentModel booking;

  @override
  Widget build(BuildContext context) {
    final ProviderAppointmentModel a = booking;
    final double share = EarningsSummary.shareOf(a);
    final String what = switch (a.status) {
      ProviderAppointmentStatus.noShow => 'No-show, deposit kept',
      ProviderAppointmentStatus.cancelled => 'Cancelled',
      ProviderAppointmentStatus.declined => 'Declined',
      ProviderAppointmentStatus.expired => 'Not answered',
      _ => '${a.serviceName} deposit',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: <Widget>[
          InitialsAvatar(a.customerName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  a.customerName,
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
            share > 0 ? '+ ${formatEtb(share)}' : '—',
            style: AppTypography.titleSmall.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: share > 0
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
