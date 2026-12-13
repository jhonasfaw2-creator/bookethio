import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../models/provider_models.dart';
import '../models/service_model.dart' show formatEtb;
import '../services/api_client.dart';
import '../services/provider_api.dart';
import '../widgets/payout_picker.dart';
import '../widgets/settings_parts.dart';

/// What the payments screen needs from the server; tests pass a fake.
abstract interface class BusinessPayments {
  Future<ProviderBusinessModel> saveDeposit(
    DepositSetting deposit,
    int cancelWindowHours,
  );
  Future<PayoutInfo> loadPayout();
  Future<List<PayoutBank>> loadBanks();
  Future<PayoutInfo> savePayout({
    required String bankSlug,
    required String accountNumber,
    required String accountName,
  });
}

class _LiveBusinessPayments implements BusinessPayments {
  const _LiveBusinessPayments();

  @override
  Future<ProviderBusinessModel> saveDeposit(
    DepositSetting deposit,
    int cancelWindowHours,
  ) => ProviderApi.instance.updateBusiness(
    deposit: deposit,
    cancelWindowHours: cancelWindowHours,
  );

  @override
  Future<PayoutInfo> loadPayout() => ProviderApi.instance.getPayout();

  @override
  Future<List<PayoutBank>> loadBanks() =>
      ProviderApi.instance.listPayoutBanks();

  @override
  Future<PayoutInfo> savePayout({
    required String bankSlug,
    required String accountNumber,
    required String accountName,
  }) => ProviderApi.instance.setPayout(
    bankSlug: bankSlug,
    accountNumber: accountNumber,
    accountName: accountName,
  );
}

/// The free-cancellation windows a business can pick, in hours.
const List<int> cancelWindowChoices = <int>[0, 2, 6, 12, 24, 48, 72];

String cancelWindowLabel(int hours) => switch (hours) {
  0 => 'Until the appointment starts',
  1 => '1 hour before',
  < 24 => '$hours hours before',
  24 => '1 day before',
  _ when hours % 24 == 0 => '${hours ~/ 24} days before',
  _ => '$hours hours before',
};

/// A business's deposit, free-cancellation window and payout account
/// (BOTA decisions 24 and 27). Pops with the updated business after a save.
class ProviderPaymentsScreen extends StatefulWidget {
  const ProviderPaymentsScreen({
    super.key,
    required this.business,
    this.examplePriceETB,
    this.payments = const _LiveBusinessPayments(),
  });

  final ProviderBusinessModel business;

  /// A real service price for the "what customers pay" example.
  final double? examplePriceETB;
  final BusinessPayments payments;

  @override
  State<ProviderPaymentsScreen> createState() => _ProviderPaymentsScreenState();
}

class _ProviderPaymentsScreenState extends State<ProviderPaymentsScreen> {
  late DepositKind _kind = widget.business.deposit.kind;
  late final TextEditingController _percent = TextEditingController(
    text: '${widget.business.deposit.percent ?? DepositSetting.minPercent}',
  );
  late final TextEditingController _amount = TextEditingController(
    text: '${widget.business.deposit.amountETB ?? DepositSetting.minETB}',
  );
  late int _window =
      cancelWindowChoices.contains(widget.business.cancelWindowHours)
      ? widget.business.cancelWindowHours
      : 24;
  bool _saving = false;
  String? _depositError;
  ProviderBusinessModel? _saved;
  PayoutInfo? _payout;
  String? _payoutError;

  @override
  void initState() {
    super.initState();
    _percent.addListener(_typed);
    _amount.addListener(_typed);
    _loadPayout();
  }

  void _typed() => setState(() => _depositError = null);

  Future<void> _loadPayout() async {
    setState(() => _payoutError = null);
    try {
      final PayoutInfo info = await widget.payments.loadPayout();
      if (mounted) setState(() => _payout = info);
    } on ApiException catch (e) {
      if (mounted) setState(() => _payoutError = e.message);
    }
  }

  @override
  void dispose() {
    _percent.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// The setting as typed, or null when it isn't valid.
  DepositSetting? _setting() {
    switch (_kind) {
      case DepositKind.full:
        return const DepositSetting.full();
      case DepositKind.percent:
        final int? p = int.tryParse(_percent.text.trim());
        if (p == null || p < DepositSetting.minPercent || p > 100) {
          return null;
        }
        return DepositSetting.percent(p);
      case DepositKind.fixed:
        final int? a = int.tryParse(_amount.text.trim());
        if (a == null || a < 1 || a > 100000) return null;
        return DepositSetting.fixed(a);
    }
  }

  String get _settingProblem => switch (_kind) {
    DepositKind.percent => 'Use ${DepositSetting.minPercent} to 100 percent.',
    DepositKind.fixed => 'Enter an amount in birr, like 100.',
    DepositKind.full => '',
  };

  Future<void> _save() async {
    final DepositSetting? setting = _setting();
    if (setting == null) {
      setState(() => _depositError = _settingProblem);
      return;
    }
    setState(() {
      _saving = true;
      _depositError = null;
    });
    try {
      final ProviderBusinessModel updated = await widget.payments.saveDeposit(
        setting,
        _window,
      );
      if (!mounted) return;
      _saved = updated;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Deposit settings saved.')));
    } on ApiException catch (e) {
      if (mounted) setState(() => _depositError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickWindow() async {
    final int? h = await showChoiceSheet<int>(
      context,
      title: 'Free cancellation',
      current: _window,
      choices: <Choice<int>>[
        for (final int h in cancelWindowChoices)
          Choice<int>(h, cancelWindowLabel(h)),
      ],
    );
    if (h != null && mounted) setState(() => _window = h);
  }

  Future<void> _openPayout() async {
    final PayoutInfo? info = await showModalBottomSheet<PayoutInfo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      barrierColor: AppColors.backdrop,
      builder: (_) => PayoutSheet(payments: widget.payments, current: _payout),
    );
    if (info != null && mounted) {
      setState(() => _payout = info);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Payout account saved.')));
    }
  }

  String get _payoutValue {
    final PayoutInfo? p = _payout;
    if (_payoutError != null) return "Couldn't load. Tap to try again.";
    if (p == null) return 'Loading…';
    if (!p.available) return 'Opens once online payments are on';
    if (!p.hasAccount) return 'Not set yet. Tap to add.';
    return '${p.bankName} ····${p.accountNumberEnd}';
  }

  @override
  Widget build(BuildContext context) {
    final DepositSetting? setting = _setting();
    final double? price = widget.examplePriceETB;
    final PayoutInfo? payout = _payout;
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    return PopScope<ProviderBusinessModel?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) Navigator.of(context).pop(_saved);
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const BotaAppBar(title: 'Deposit and payout'),
        body: Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: <Widget>[
                  Text(
                    'Deposit to book',
                    style: AppTypography.titleMedium.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      for (final (DepositKind k, String label)
                          in const <(DepositKind, String)>[
                            (DepositKind.percent, 'Percent'),
                            (DepositKind.fixed, 'Amount'),
                            (DepositKind.full, 'Full price'),
                          ]) ...<Widget>[
                        if (k != DepositKind.percent) const SizedBox(width: 8),
                        Expanded(
                          child: _KindPill(
                            label: label,
                            selected: _kind == k,
                            onTap: () => setState(() {
                              HapticFeedback.selectionClick();
                              _kind = k;
                              _depositError = null;
                            }),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_kind != DepositKind.full) ...<Widget>[
                    const SizedBox(height: 12),
                    GroupedFields(
                      errorText: _depositError,
                      fields: <GroupedField>[
                        if (_kind == DepositKind.percent)
                          GroupedField(
                            label: 'Percent of the price (%)',
                            controller: _percent,
                            hint: '${DepositSetting.minPercent}',
                            keyboardType: TextInputType.number,
                            inputFormatters: <TextInputFormatter>[
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                          )
                        else
                          GroupedField(
                            label: 'Amount',
                            controller: _amount,
                            hint: '${DepositSetting.minETB}',
                            prefix: 'ETB',
                            keyboardType: TextInputType.number,
                            inputFormatters: <TextInputFormatter>[
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                          ),
                      ],
                    ),
                  ],
                  if (price != null && price > 0 && setting != null)
                    _Example(
                      priceETB: price,
                      depositETB: setting.depositFor(price),
                    ),
                  const SizedBox(height: 10),
                  SettingsRow(
                    icon: BotaIcons.clockFill,
                    title: 'Free cancellation',
                    value: cancelWindowLabel(_window),
                    onTap: _pickWindow,
                  ),
                  SettingsRow(
                    icon: BotaIcons.walletFill,
                    title: 'Where your money goes',
                    value: _payoutValue,
                    attention:
                        payout != null &&
                        payout.available &&
                        !payout.hasAccount,
                    divider: false,
                    onTap: _payoutError != null
                        ? _loadPayout
                        : payout != null && payout.available
                        ? _openPayout
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You get 90% of each deposit. BOTA keeps 10%.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, pad.bottom + 16),
              child: BotaButton(
                label: 'Save deposit settings',
                loading: _saving,
                semanticsLabel: 'Saving',
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KindPill extends StatelessWidget {
  const _KindPill({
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
        height: 44,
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

/// "Customers pay ETB 60 now, ETB 240 at your place."
class _Example extends StatelessWidget {
  const _Example({required this.priceETB, required this.depositETB});

  final double priceETB;
  final double depositETB;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text.rich(
      TextSpan(
        style: AppTypography.bodyMedium.copyWith(
          color: AppColors.textSecondary,
        ),
        children: <InlineSpan>[
          TextSpan(text: 'On a ${formatEtb(priceETB)} service: '),
          TextSpan(
            text: '${formatEtb(depositETB)} now',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: ', ${formatEtb(priceETB - depositETB)} at your place.',
          ),
        ],
      ),
    ),
  );
}

/// Add or change the payout account, in a sheet: the wallet-or-bank picker,
/// two fields and Save. Pops with the saved account.
class PayoutSheet extends StatefulWidget {
  const PayoutSheet({super.key, required this.payments, this.current});

  final BusinessPayments payments;
  final PayoutInfo? current;

  @override
  State<PayoutSheet> createState() => _PayoutSheetState();
}

class _PayoutSheetState extends State<PayoutSheet> {
  List<PayoutBank>? _banks;
  String? _loadError;
  bool _saving = false;
  String? _error;
  PayoutBank? _bank;
  final TextEditingController _number = TextEditingController();
  late final TextEditingController _name = TextEditingController(
    text: widget.current?.accountName ?? '',
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final List<PayoutBank> banks = await widget.payments.loadBanks();
      if (!mounted) return;
      setState(() {
        _banks = banks;
        _bank = banks
            .where((b) => b.slug == widget.current?.bankSlug)
            .firstOrNull;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _save() async {
    final String number = _number.text.replaceAll(RegExp(r'[\s-]'), '');
    final String name = _name.text.trim();
    if (!RegExp(r'^\d{6,24}$').hasMatch(number)) {
      setState(
        () => _error = 'Enter the account or phone number, digits only.',
      );
      return;
    }
    if (name.length < 2) {
      setState(() => _error = 'Enter the name on the account.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final PayoutInfo info = await widget.payments.savePayout(
        bankSlug: _bank!.slug,
        accountNumber: number,
        accountName: name,
      );
      if (mounted) Navigator.of(context).pop(info);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final PayoutBank? bank = _bank;
    final bool wallet = bank != null && isWallet(bank);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(
                'Where your money goes',
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                child: _loadError != null
                    ? Text(_loadError!, style: AppTypography.bodyMedium)
                    : _banks == null
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          PayoutPicker(
                            banks: _banks!,
                            selected: bank,
                            onSelected: (PayoutBank? b) => setState(() {
                              _bank = b;
                              _error = null;
                            }),
                          ),
                          if (bank != null) ...<Widget>[
                            const SizedBox(height: 16),
                            GroupedFields(
                              errorText: _error,
                              fields: <GroupedField>[
                                GroupedField(
                                  label: wallet
                                      ? 'Phone number'
                                      : 'Account number',
                                  controller: _number,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: <TextInputFormatter>[
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                ),
                                GroupedField(
                                  label: 'Name on the account',
                                  controller: _name,
                                  hint: 'As the bank has it',
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: BotaButton(
                label: 'Save payout account',
                loading: _saving,
                semanticsLabel: 'Saving',
                onPressed: bank == null ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
