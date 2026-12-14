import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../models/service_model.dart' show formatEtb;
import '../services/api_client.dart';
import '../widgets/settings_parts.dart';

/// A gift as the buyer or the recipient sees it.
@immutable
class GiftCard {
  const GiftCard({
    required this.id,
    required this.businessName,
    required this.amountETB,
    required this.balanceETB,
    required this.status,
    required this.recipientName,
    required this.sent,
    this.code,
    this.message,
    this.expiresAt,
  });

  final String id;
  final String businessName;
  final double amountETB;
  final double balanceETB;

  /// AWAITING_PAYMENT, ACTIVE, USED or EXPIRED.
  final String status;
  final String recipientName;

  /// True for a gift I sent; false for one I received.
  final bool sent;
  final String? code;
  final String? message;
  final DateTime? expiresAt;

  factory GiftCard.fromApi(Map<String, dynamic> j) => GiftCard(
    id: j['id'] as String,
    businessName: j['businessName'] as String,
    amountETB: (j['amountETB'] as num).toDouble(),
    balanceETB: (j['balanceETB'] as num).toDouble(),
    status: j['status'] as String,
    recipientName: j['recipientName'] as String,
    sent: j['direction'] == 'sent',
    code: j['code'] as String?,
    message: j['message'] as String?,
    expiresAt: j['expiresAt'] is String
        ? DateTime.parse(j['expiresAt'] as String).toLocal()
        : null,
  );
}

/// The gift as the business sees it at the till.
@immutable
class TillGift {
  const TillGift({
    required this.code,
    required this.recipientName,
    required this.amountETB,
    required this.balanceETB,
    required this.status,
  });

  final String code;
  final String recipientName;
  final double amountETB;
  final double balanceETB;
  final String status;

  factory TillGift.fromApi(Map<String, dynamic> j) => TillGift(
    code: j['code'] as String,
    recipientName: j['recipientName'] as String,
    amountETB: (j['amountETB'] as num).toDouble(),
    balanceETB: (j['balanceETB'] as num).toDouble(),
    status: j['status'] as String,
  );
}

/// What the gift screens need from the server; tests pass a fake.
abstract interface class GiftApi {
  Future<List<String>> methods();
  Future<(String giftId, String checkoutUrl)> buy({
    required String businessId,
    required int amountETB,
    required String recipientName,
    required String recipientPhone,
    String? message,
    required String method,
  });
  Future<GiftCard> check(String giftId);
  Future<List<GiftCard>> mine();
  Future<TillGift> lookup(String code);
  Future<TillGift> redeem(String code, double amountETB);
}

class LiveGiftApi implements GiftApi {
  LiveGiftApi({ApiClient? api}) : _api = api ?? ApiClient();
  final ApiClient _api;

  @override
  Future<List<String>> methods() async =>
      ((await _api.get('/payments/methods'))['methods'] as List).cast<String>();

  @override
  Future<(String, String)> buy({
    required String businessId,
    required int amountETB,
    required String recipientName,
    required String recipientPhone,
    String? message,
    required String method,
  }) async {
    final json = await _api.post(
      '/gifts',
      body: {
        'businessId': businessId,
        'amountETB': amountETB,
        'recipientName': recipientName,
        'recipientPhone': recipientPhone,
        'message': ?message,
        'method': method,
      },
    );
    return (json['giftId'] as String, json['checkoutUrl'] as String);
  }

  @override
  Future<GiftCard> check(String giftId) async =>
      GiftCard.fromApi(await _api.post('/gifts/$giftId/payment/check'));

  @override
  Future<List<GiftCard>> mine() async =>
      ((await _api.get('/me/gifts'))['gifts'] as List)
          .cast<Map<String, dynamic>>()
          .map(GiftCard.fromApi)
          .toList();

  @override
  Future<TillGift> lookup(String code) async => TillGift.fromApi(
    await _api.get('/providers/me/gifts/${Uri.encodeComponent(code)}'),
  );

  @override
  Future<TillGift> redeem(String code, double amountETB) async =>
      TillGift.fromApi(
        await _api.post(
          '/providers/me/gifts/${Uri.encodeComponent(code)}/redeem',
          body: {'amountETB': amountETB},
        ),
      );
}

const List<String> _months = <String>[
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
String _day(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Buy a gift for someone at one business: an amount, who it's for, a
/// short message, then pay through Chapa. The recipient gets a text with
/// the code once it's paid.
class SendGiftScreen extends StatefulWidget {
  const SendGiftScreen({
    super.key,
    required this.businessId,
    required this.businessName,
    this.api,
    this.openCheckout,
    this.pollEvery = const Duration(seconds: 4),
  });

  final String businessId;
  final String businessName;
  final GiftApi? api;
  final Future<bool> Function(Uri url)? openCheckout;
  final Duration pollEvery;

  @override
  State<SendGiftScreen> createState() => _SendGiftScreenState();
}

class _SendGiftScreenState extends State<SendGiftScreen>
    with WidgetsBindingObserver {
  late final GiftApi _api = widget.api ?? LiveGiftApi();
  int _amount = 500;
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _message = TextEditingController();
  String? _giftId;
  GiftCard? _done;
  bool _busy = false;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final TextEditingController c in <TextEditingController>[
      _name,
      _phone,
    ]) {
      c.addListener(() => setState(() => _error = null));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _name.dispose();
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _giftId != null) _check();
  }

  bool get _ready =>
      _name.text.trim().length >= 2 &&
      _phone.text.replaceAll(RegExp(r'\D'), '').length >= 9;

  Future<void> _pay() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final List<String> methods = await _api.methods();
      if (methods.isEmpty) {
        setState(() => _error = 'Paying in the app is not switched on yet.');
        return;
      }
      final (String giftId, String url) = await _api.buy(
        businessId: widget.businessId,
        amountETB: _amount,
        recipientName: _name.text.trim(),
        recipientPhone: _phone.text.trim(),
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
        method: methods.first,
      );
      _giftId = giftId;
      await (widget.openCheckout ??
          (Uri u) => launchUrl(u, mode: LaunchMode.externalApplication))(
        Uri.parse(url),
      );
      _poll?.cancel();
      _poll = Timer.periodic(widget.pollEvery, (_) => _check());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final String? id = _giftId;
    if (id == null) return;
    try {
      final GiftCard g = await _api.check(id);
      if (!mounted || g.status != 'ACTIVE') return;
      _poll?.cancel();
      HapticFeedback.heavyImpact();
      setState(() => _done = g);
    } on ApiException {
      // Try again on the next tick.
    }
  }

  @override
  Widget build(BuildContext context) {
    final GiftCard? done = _done;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Send a gift'),
      body: done != null
          ? _Sent(gift: done, onDone: () => Navigator.of(context).pop())
          : ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: <Widget>[
                Text(
                  'Money to spend at ${widget.businessName}. They get a text '
                  'with a code to show there. It lasts a year.',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SettingsLabel('Amount'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final int a in const <int>[200, 500, 1000, 2000])
                      InkPill(
                        label: formatEtb(a.toDouble()),
                        selected: _amount == a,
                        onTap: () => setState(() => _amount = a),
                      ),
                  ],
                ),
                const SettingsLabel('Who is it for?'),
                GroupedFields(
                  errorText: _error,
                  fields: <GroupedField>[
                    GroupedField(
                      label: 'Their name',
                      controller: _name,
                      hint: 'Selam',
                      textInputAction: TextInputAction.next,
                    ),
                    GroupedField(
                      label: 'Their phone',
                      controller: _phone,
                      prefix: '+251',
                      hint: '911 234 567',
                      keyboardType: TextInputType.phone,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                      ],
                    ),
                    GroupedField(
                      label: 'Message (optional)',
                      controller: _message,
                      hint: 'Happy birthday!',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Gifts are not refunded.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                BotaButton(
                  label: _giftId == null
                      ? 'Pay ${formatEtb(_amount.toDouble())}'
                      : 'Waiting for the payment…',
                  loading: _busy,
                  semanticsLabel: 'Opening the payment page',
                  onPressed: _ready && _giftId == null ? _pay : null,
                ),
                if (_giftId != null)
                  TextButton(
                    onPressed: _check,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                    ),
                    child: const Text('I paid, check again'),
                  ),
              ],
            ),
    );
  }
}

class _Sent extends StatelessWidget {
  const _Sent({required this.gift, required this.onDone});

  final GiftCard gift;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Spacer(),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              BotaIcons.checkCircleFill,
              size: 36,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Gift sent',
          textAlign: TextAlign.center,
          style: AppTypography.titleLarge.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${gift.recipientName} gets a text with the ${formatEtb(gift.amountETB)} '
          'gift for ${gift.businessName}. Code ${gift.code ?? ''}.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const Spacer(),
        BotaButton(label: 'Done', onPressed: onDone),
      ],
    ),
  );
}

/// The gifts I sent and the gifts sent to me, with codes.
class MyGiftsScreen extends StatefulWidget {
  const MyGiftsScreen({super.key, this.api});

  final GiftApi? api;

  @override
  State<MyGiftsScreen> createState() => _MyGiftsScreenState();
}

class _MyGiftsScreenState extends State<MyGiftsScreen> {
  late final GiftApi _api = widget.api ?? LiveGiftApi();
  List<GiftCard>? _gifts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final List<GiftCard> g = await _api.mine();
      if (mounted) setState(() => _gifts = g);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  static String _state(GiftCard g) => switch (g.status) {
    'AWAITING_PAYMENT' => 'Not paid',
    'USED' => 'Used up',
    'EXPIRED' => 'Expired',
    _ =>
      g.balanceETB < g.amountETB
          ? '${formatEtb(g.balanceETB)} left'
          : 'Until ${g.expiresAt == null ? '' : _day(g.expiresAt!)}',
  };

  @override
  Widget build(BuildContext context) {
    final List<GiftCard>? gifts = _gifts;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Gifts'),
      body: _error != null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, style: AppTypography.bodyLarge),
            )
          : gifts == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: <Widget>[
                if (gifts.isEmpty)
                  Text(
                    'Gifts you send or receive show up here. Send one from '
                    'any business page.',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                for (int i = 0; i < gifts.length; i++)
                  SettingsRow(
                    icon: gifts[i].sent
                        ? BotaIcons.shareNetworkFill
                        : BotaIcons.sparkleFill,
                    title:
                        '${formatEtb(gifts[i].amountETB)} at ${gifts[i].businessName}',
                    value: <String>[
                      gifts[i].sent
                          ? 'To ${gifts[i].recipientName}'
                          : 'For you',
                      if (gifts[i].code != null) 'Code ${gifts[i].code}',
                      _state(gifts[i]),
                    ].join(' · '),
                    divider: i < gifts.length - 1,
                  ),
              ],
            ),
    );
  }
}

/// At the till: type the code the customer shows, see what's left, take an
/// amount off the bill.
class RedeemGiftScreen extends StatefulWidget {
  const RedeemGiftScreen({super.key, this.api});

  final GiftApi? api;

  @override
  State<RedeemGiftScreen> createState() => _RedeemGiftScreenState();
}

class _RedeemGiftScreenState extends State<RedeemGiftScreen> {
  late final GiftApi _api = widget.api ?? LiveGiftApi();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _take = TextEditingController();
  TillGift? _gift;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() => _error = null));
    _take.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _code.dispose();
    _take.dispose();
    super.dispose();
  }

  Future<void> _run(Future<TillGift> Function() f, {String? said}) async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final TillGift g = await f();
      if (!mounted) return;
      setState(() => _gift = g);
      if (said != null) {
        HapticFeedback.mediumImpact();
        _take.clear();
        m.showSnackBar(SnackBar(content: Text(said)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final TillGift? g = _gift;
    final double? take = double.tryParse(_take.text.trim());
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Redeem a gift'),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          GroupedFields(
            errorText: g == null ? _error : null,
            fields: <GroupedField>[
              GroupedField(
                label: 'Gift code',
                controller: _code,
                hint: '8 letters and numbers',
                textInputAction: TextInputAction.search,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                ],
                onSubmitted: (_) =>
                    _run(() => _api.lookup(_code.text.trim().toUpperCase())),
              ),
            ],
          ),
          const SizedBox(height: 12),
          BotaButton(
            label: 'Look up',
            style: BotaButtonStyle.ghost,
            loading: _busy && g == null,
            onPressed: _code.text.trim().length < 4
                ? null
                : () =>
                      _run(() => _api.lookup(_code.text.trim().toUpperCase())),
          ),
          if (g != null) ...<Widget>[
            const SettingsLabel('Gift'),
            SettingsRow(
              icon: BotaIcons.sparkleFill,
              title: '${g.recipientName} · ${formatEtb(g.balanceETB)} left',
              value:
                  'Of ${formatEtb(g.amountETB)}${g.status == 'ACTIVE' ? '' : ' · ${g.status == 'USED' ? 'used up' : 'expired'}'}',
              divider: false,
            ),
            if (g.status == 'ACTIVE') ...<Widget>[
              const SizedBox(height: 8),
              GroupedFields(
                errorText: _error,
                fields: <GroupedField>[
                  GroupedField(
                    label: 'Take off the bill',
                    controller: _take,
                    prefix: 'ETB',
                    hint: g.balanceETB.toStringAsFixed(0),
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BotaButton(
                label: 'Use ${take == null ? '' : formatEtb(take)}'.trim(),
                loading: _busy,
                onPressed: take == null || take <= 0
                    ? null
                    : () => _run(
                        () => _api.redeem(g.code, take),
                        said: '${formatEtb(take)} taken off the bill.',
                      ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
