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

  @override
  void dispose() {
    _percent.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// The setting as typed, or null with [_depositError] set.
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
    DepositKind.percent =>
      'Enter a percent from ${DepositSetting.minPercent} to 100.',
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

  @override
  Widget build(BuildContext context) {
    final DepositSetting? setting = _setting();
    final double? price = widget.examplePriceETB;
    return PopScope<ProviderBusinessModel?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) Navigator.of(context).pop(_saved);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Deposits and payouts')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Text('Deposit to book', style: AppTypography.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Customers pay this when they book, and the booking is '
              'confirmed right away. The rest is paid at your business.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 12),
            SegmentedButton<DepositKind>(
              segments: const <ButtonSegment<DepositKind>>[
                ButtonSegment(
                  value: DepositKind.percent,
                  label: Text('Percent'),
                ),
                ButtonSegment(value: DepositKind.fixed, label: Text('Amount')),
                ButtonSegment(
                  value: DepositKind.full,
                  label: Text('Full price'),
                ),
              ],
              selected: <DepositKind>{_kind},
              onSelectionChanged: (Set<DepositKind> s) => setState(() {
                _kind = s.first;
                _depositError = null;
              }),
            ),
            const SizedBox(height: 12),
            if (_kind == DepositKind.percent)
              TextField(
                controller: _percent,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: const InputDecoration(
                  labelText: 'Percent of the price',
                  suffixText: '%',
                ),
                onChanged: (_) => setState(() => _depositError = null),
              )
            else if (_kind == DepositKind.fixed)
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: 'ETB ',
                ),
                onChanged: (_) => setState(() => _depositError = null),
              ),
            const SizedBox(height: 8),
            Text(
              'The smallest deposit is ${DepositSetting.minPercent}% of the price '
              'and at least ETB ${DepositSetting.minETB}, never more than the price.',
              style: AppTypography.bodySmall,
            ),
            if (price != null && price > 0 && setting != null) ...<Widget>[
              const SizedBox(height: 12),
              _Example(priceETB: price, depositETB: setting.depositFor(price)),
            ],
            const SizedBox(height: 24),
            Text('Free cancellation', style: AppTypography.titleMedium),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _window,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Customers can cancel for free',
              ),
              items: <DropdownMenuItem<int>>[
                for (final int h in cancelWindowChoices)
                  DropdownMenuItem<int>(
                    value: h,
                    child: Text(cancelWindowLabel(h)),
                  ),
              ],
              onChanged: (int? h) => setState(() => _window = h ?? _window),
            ),
            const SizedBox(height: 8),
            Text(
              'Earlier, they get the deposit back or can move the booking once. '
              'Later, or if they don\'t come, you keep the deposit.',
              style: AppTypography.bodySmall,
            ),
            if (_depositError != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _depositError!,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_saving ? 'Saving…' : 'Save deposit settings'),
            ),
            const Divider(height: 48),
            _PayoutSection(payments: widget.payments),
          ],
        ),
      ),
    );
  }
}

class _Example extends StatelessWidget {
  const _Example({required this.priceETB, required this.depositETB});

  final double priceETB;
  final double depositETB;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'For a ${formatEtb(priceETB)} service, customers pay '
      '${formatEtb(depositETB)} to book and '
      '${formatEtb(priceETB - depositETB)} at your business.',
      style: AppTypography.bodyMedium,
    ),
  );
}

/// The bank or wallet deposits are paid into.
class _PayoutSection extends StatefulWidget {
  const _PayoutSection({required this.payments});

  final BusinessPayments payments;

  @override
  State<_PayoutSection> createState() => _PayoutSectionState();
}

class _PayoutSectionState extends State<_PayoutSection> {
  PayoutInfo? _info;
  List<PayoutBank>? _banks;
  String? _loadError;
  bool _editing = false;
  bool _saving = false;
  String? _error;
  PayoutBank? _bank;
  final TextEditingController _number = TextEditingController();
  final TextEditingController _name = TextEditingController();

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
      final PayoutInfo info = await widget.payments.loadPayout();
      final List<PayoutBank> banks = info.available
          ? await widget.payments.loadBanks()
          : const <PayoutBank>[];
      if (!mounted) return;
      setState(() {
        _info = info;
        _banks = banks;
        _editing = info.available && !info.hasAccount;
        _bank = banks.where((b) => b.slug == info.bankSlug).firstOrNull;
        _name.text = info.accountName ?? '';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _save() async {
    final String number = _number.text.replaceAll(RegExp(r'[\s-]'), '');
    final String name = _name.text.trim();
    if (_bank == null) {
      setState(() => _error = 'Choose a wallet or a bank.');
      return;
    }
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
      if (!mounted) return;
      setState(() {
        _info = info;
        _editing = false;
        _number.clear();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final PayoutInfo? info = _info;
    final List<Widget> body;
    if (_loadError != null) {
      body = <Widget>[
        Text(_loadError!, style: AppTypography.bodyMedium),
        TextButton(onPressed: _load, child: const Text('Try again')),
      ];
    } else if (info == null) {
      body = const <Widget>[Center(child: CircularProgressIndicator())];
    } else if (!info.available) {
      body = <Widget>[
        Text(
          "Online payments aren't switched on yet. You can set your payout "
          'account once they are.',
          style: AppTypography.bodyMedium,
        ),
      ];
    } else if (!_editing && info.hasAccount) {
      body = <Widget>[
        SettingsRow(
          icon: BotaIcons.bankFill,
          title: '${info.bankName} ····${info.accountNumberEnd}',
          value: info.accountName ?? '',
          divider: false,
          onTap: () => setState(() => _editing = true),
          trailing: Text(
            'Change',
            style: AppTypography.labelLarge.copyWith(
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ];
    } else {
      final bool wallet = _bank != null && isWallet(_bank!);
      body = <Widget>[
        PayoutPicker(
          banks: _banks ?? const <PayoutBank>[],
          selected: _bank,
          onSelected: (PayoutBank? b) => setState(() {
            _bank = b;
            _error = null;
          }),
        ),
        if (_bank != null) ...<Widget>[
          const SizedBox(height: 16),
          GroupedFields(
            errorText: _error,
            fields: <GroupedField>[
              GroupedField(
                label: wallet ? 'Phone number' : 'Account number',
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
        ] else if (_error != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: AppTypography.bodyMedium.copyWith(color: AppColors.error),
          ),
        ],
        const SizedBox(height: 18),
        BotaButton(
          label: 'Save payout account',
          loading: _saving,
          semanticsLabel: 'Saving',
          onPressed: _bank == null ? null : _save,
        ),
        if (info.hasAccount)
          Center(
            child: TextButton(
              onPressed: () => setState(() {
                _editing = false;
                _error = null;
              }),
              child: const Text('Keep the current one'),
            ),
          ),
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Payout account', style: AppTypography.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Your share of each deposit (90%) is paid straight into this '
          'account. BOTA keeps 10%.',
          style: AppTypography.bodySmall,
        ),
        if (info != null && info.available && !info.ready) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Until you add one, BOTA receives your deposits and pays you '
              'your share later.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.onWarningSoft,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        ...body,
      ],
    );
  }
}
