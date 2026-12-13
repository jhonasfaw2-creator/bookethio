import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../models/provider_models.dart';

/// Where a business is paid: first the kind (a mobile wallet such as
/// telebirr, or a bank account), then which one. Banks open a searchable
/// list (Material's "searchable list" for long single choices; a wrap of
/// chips stops working past a handful). Used at sign-up and in
/// Business › Payout.
class PayoutPicker extends StatefulWidget {
  const PayoutPicker({
    super.key,
    required this.banks,
    required this.selected,
    required this.onSelected,
  });

  /// Everything Chapa pays out to, wallets and banks.
  final List<PayoutBank> banks;
  final PayoutBank? selected;
  final ValueChanged<PayoutBank?> onSelected;

  @override
  State<PayoutPicker> createState() => _PayoutPickerState();
}

enum _Kind { wallet, bank }

bool isWallet(PayoutBank b) => b.type == 'mobile_money';

class _PayoutPickerState extends State<PayoutPicker> {
  late _Kind? _kind = widget.selected == null
      ? null
      : (isWallet(widget.selected!) ? _Kind.wallet : _Kind.bank);

  List<PayoutBank> get _wallets => widget.banks.where(isWallet).toList();
  List<PayoutBank> get _realBanks =>
      widget.banks.where((b) => !isWallet(b)).toList();

  void _choose(_Kind kind) {
    HapticFeedback.selectionClick();
    setState(() => _kind = kind);
    final PayoutBank? now = widget.selected;
    final bool fits = now != null && (kind == _Kind.wallet) == isWallet(now);
    if (fits) return;
    // One wallet on offer: pick it straight away; banks open the list.
    if (kind == _Kind.wallet) {
      widget.onSelected(_wallets.length == 1 ? _wallets.first : null);
    } else {
      widget.onSelected(null);
      _openBanks();
    }
  }

  Future<void> _openBanks() async {
    final PayoutBank? b = await showBankPicker(
      context,
      banks: _realBanks,
      selected: widget.selected,
    );
    if (b != null && mounted) widget.onSelected(b);
  }

  @override
  Widget build(BuildContext context) {
    final List<PayoutBank> wallets = _wallets;
    final String walletLine = wallets.isEmpty
        ? 'Not offered yet'
        : wallets.map((b) => b.name).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KindCard(
                icon: BotaIcons.phoneFill,
                title: 'Mobile wallet',
                line: walletLine,
                selected: _kind == _Kind.wallet,
                enabled: wallets.isNotEmpty,
                onTap: () => _choose(_Kind.wallet),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _KindCard(
                icon: BotaIcons.bankFill,
                title: 'Bank account',
                line: '${_realBanks.length} banks',
                selected: _kind == _Kind.bank,
                enabled: _realBanks.isNotEmpty,
                onTap: () => _choose(_Kind.bank),
              ),
            ),
          ],
        ),
        if (wallets.isEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            'telebirr payouts appear here once Chapa offers them on BOTA. '
            'Use a bank for now; you can change it any time.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        AnimatedSize(
          duration: AppMotion.durationOf(
            context,
            const Duration(milliseconds: 220),
          ),
          curve: AppMotion.std,
          alignment: Alignment.topCenter,
          child: switch (_kind) {
            _Kind.wallet when wallets.length > 1 => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final PayoutBank w in wallets)
                    _WalletPill(
                      label: w.name,
                      selected: widget.selected?.slug == w.slug,
                      onTap: () => widget.onSelected(w),
                    ),
                ],
              ),
            ),
            _Kind.bank => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _BankButton(bank: widget.selected, onTap: _openBanks),
            ),
            _ => const SizedBox(width: double.infinity),
          },
        ),
      ],
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.icon,
    required this.title,
    required this.line,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String line;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    enabled: enabled,
    child: GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: AppMotion.durationOf(
          context,
          const Duration(milliseconds: 180),
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, size: 24, color: AppColors.primary),
              const SizedBox(height: 10),
              Text(
                title,
                style: AppTypography.bodyLarge.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WalletPill extends StatelessWidget {
  const _WalletPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelLarge.copyWith(
            color: selected ? AppColors.onPrimary : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

/// The chosen bank, or "Choose your bank"; opens the list.
class _BankButton extends StatelessWidget {
  const _BankButton({required this.bank, required this.onTap});

  final PayoutBank? bank;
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Bank',
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      bank?.name ?? 'Choose your bank',
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: bank == null
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                BotaIcons.caretDown,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A full list of banks with a search box at the top; pops with the bank.
Future<PayoutBank?> showBankPicker(
  BuildContext context, {
  required List<PayoutBank> banks,
  PayoutBank? selected,
}) => showModalBottomSheet<PayoutBank>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => _BankList(banks: banks, selected: selected),
);

class _BankList extends StatefulWidget {
  const _BankList({required this.banks, this.selected});

  final List<PayoutBank> banks;
  final PayoutBank? selected;

  @override
  State<_BankList> createState() => _BankListState();
}

class _BankListState extends State<_BankList> {
  final TextEditingController _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String q = _q.text.trim().toLowerCase();
    final List<PayoutBank> shown = widget.banks
        .where((b) => q.isEmpty || b.name.toLowerCase().contains(q))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                'Choose your bank',
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _q,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search banks',
                  prefixIcon: const Icon(
                    BotaIcons.magnifyingGlass,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  filled: true,
                  fillColor: AppColors.surfaceAlt,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.textPrimary,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No bank called "${_q.text.trim()}". Check the '
                        'spelling, or pick from the full list.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      itemCount: shown.length,
                      itemBuilder: (BuildContext context, int i) {
                        final PayoutBank b = shown[i];
                        final bool on = widget.selected?.slug == b.slug;
                        return Semantics(
                          button: true,
                          selected: on,
                          child: InkWell(
                            onTap: () => Navigator.pop(context, b),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 60),
                              decoration: BoxDecoration(
                                border: i < shown.length - 1
                                    ? const Border(
                                        bottom: BorderSide(
                                          color: AppColors.border,
                                        ),
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primarySoft,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      b.name.characters.first.toUpperCase(),
                                      style: AppTypography.labelLarge.copyWith(
                                        color: AppColors.primaryHover,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      b.name,
                                      style: AppTypography.bodyLarge.copyWith(
                                        fontWeight: on
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (on)
                                    const Icon(
                                      BotaIcons.checkCircleFill,
                                      size: 22,
                                      color: AppColors.textPrimary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
