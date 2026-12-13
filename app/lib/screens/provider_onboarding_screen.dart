import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../design_system/widgets/pen_loader.dart';
import '../models/provider_models.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/photo_picker.dart';
import '../services/provider_api.dart';
import '../services/side_preference.dart';
import '../widgets/app_page_route.dart';
import '../widgets/location_selector_bar.dart' show DeliveryArea;
import 'provider_root_shell.dart';

/// A kind of business the server knows, with its glass icon.
typedef BusinessKind = ({String id, String name, GlassKind glass});

const List<BusinessKind> kBusinessKinds = <BusinessKind>[
  (id: 'barber', name: 'Barber', glass: GlassKind.barber),
  (id: 'beauty', name: 'Beauty', glass: GlassKind.beauty),
  (id: 'fitness', name: 'Fitness', glass: GlassKind.fitness),
  (id: 'medical', name: 'Clinic', glass: GlassKind.clinic),
  (id: 'auto', name: 'Car care', glass: GlassKind.car),
  (id: 'photography', name: 'Photography', glass: GlassKind.photo),
  (id: 'cleaning', name: 'Cleaning', glass: GlassKind.home),
  (id: 'moving', name: 'Moving', glass: GlassKind.all),
  (id: 'other', name: 'Other', glass: GlassKind.book),
];

/// The kind the server calls "other": the business names it itself.
const String kOtherKind = 'other';

/// One service on the menu, before the business exists.
class DraftService {
  const DraftService(
    this.name,
    this.minutes,
    this.priceETB, {
    this.premium = false,
    this.included = const <String>[],
  });

  final String name;
  final int minutes;
  final double priceETB;

  /// A premium service gets its own dark card, listing [included].
  final bool premium;
  final List<String> included;

  Map<String, dynamic> toApi() => <String, dynamic>{
    'name': name,
    'durationMins': minutes,
    'priceETB': priceETB,
    'isPremium': premium,
    'included': premium ? included : const <String>[],
  };
}

/// "Hot towel, head massage" → ["Hot towel", "Head massage"], at most 10.
List<String> splitIncluded(String text) => text
    .split(RegExp(r'[,\n]'))
    .map((String s) => s.trim())
    .where((String s) => s.isNotEmpty)
    .map((String s) => s.length > 60 ? s.substring(0, 60) : s)
    .map((String s) => s[0].toUpperCase() + s.substring(1))
    .take(10)
    .toList();

/// Everything the three parts collect, sent in one go at Go live.
class SignUpDraft {
  String? kind;

  /// With [kOtherKind]: what the business does, in its own words.
  String customKind = '';
  String name = '';
  String? area;
  String otherArea = '';
  String street = '';
  String phone = '';

  /// Monday first, as the week reads on the screen.
  final List<bool> openDays = <bool>[true, true, true, true, true, true, false];
  TimeOfDay opens = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay closes = const TimeOfDay(hour: 19, minute: 0);
  bool lunch = false;
  TimeOfDay lunchFrom = const TimeOfDay(hour: 12, minute: 30);
  TimeOfDay lunchTo = const TimeOfDay(hour: 13, minute: 30);
  int capacity = 1;

  final List<DraftService> services = <DraftService>[];
  bool fixedDeposit = false;
  int percent = 20;
  int fixedETB = 100;
  int cancelHours = 24;

  PayoutBank? bank;
  String accountNumber = '';
  String accountName = '';

  PickedPhoto? cover;
  PickedPhoto? face;
  final List<PickedPhoto> more = <PickedPhoto>[];

  String get location =>
      area == null ? otherArea.trim() : (area == '' ? otherArea.trim() : area!);

  DepositSetting get deposit => fixedDeposit
      ? DepositSetting.fixed(fixedETB)
      : DepositSetting.percent(percent);

  bool get hasPayout =>
      bank != null &&
      accountNumber.trim().length >= 6 &&
      accountName.trim().length >= 2;

  /// Monday = 1 … Sunday = 0, as the server counts.
  static int dayOfWeek(int mondayFirst) => (mondayFirst + 1) % 7;

  static String hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static int mins(TimeOfDay t) => t.hour * 60 + t.minute;

  String? get hoursProblem {
    if (!openDays.contains(true)) return 'Pick at least one open day.';
    if (mins(opens) >= mins(closes)) return 'Closing must be after opening.';
    if (lunch &&
        !(mins(lunchFrom) > mins(opens) &&
            mins(lunchFrom) < mins(lunchTo) &&
            mins(lunchTo) < mins(closes))) {
      return 'The lunch break must fit inside opening hours.';
    }
    return null;
  }

  List<Map<String, dynamic>> workingHours() => <Map<String, dynamic>>[
    for (int i = 0; i < 7; i++)
      if (openDays[i])
        <String, dynamic>{
          'dayOfWeek': dayOfWeek(i),
          'openTime': hhmm(opens),
          'closeTime': hhmm(closes),
          if (lunch) 'breakStart': hhmm(lunchFrom),
          if (lunch) 'breakEnd': hhmm(lunchTo),
        },
  ];
}

enum _Step {
  intro1,
  kind,
  place,
  hours,
  intro2,
  services,
  deposit,
  intro3,
  payout,
  photos,
  review,
}

const List<List<_Step>> _parts = <List<_Step>>[
  <_Step>[_Step.intro1, _Step.kind, _Step.place, _Step.hours],
  <_Step>[_Step.intro2, _Step.services, _Step.deposit],
  <_Step>[_Step.intro3, _Step.payout, _Step.photos, _Step.review],
];

const List<String> _weekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Listing a business, in three parts with intros, progress, Back and Next
/// (the Airbnb host pattern, from the approved provider sign-up v2). The
/// business is created only at Go live, then the deposit, payout and photos
/// are saved to it.
class ProviderOnboardingScreen extends StatefulWidget {
  const ProviderOnboardingScreen({super.key, this.onSetupComplete});

  final VoidCallback? onSetupComplete;

  @override
  State<ProviderOnboardingScreen> createState() =>
      _ProviderOnboardingScreenState();
}

class _ProviderOnboardingScreenState extends State<ProviderOnboardingScreen> {
  final SignUpDraft _d = SignUpDraft();
  _Step _step = _Step.intro1;
  bool _forward = true;

  late final TextEditingController _name = TextEditingController();
  late final TextEditingController _customKind = TextEditingController();
  late final TextEditingController _otherArea = TextEditingController();
  late final TextEditingController _street = TextEditingController();
  late final TextEditingController _phone = TextEditingController(
    text: _localPhone(AuthService.instance.session?.phoneNumber),
  );
  late final TextEditingController _account = TextEditingController();
  late final TextEditingController _holder = TextEditingController();

  List<PayoutBank>? _banks;
  bool _banksFailed = false;

  static String _localPhone(String? e164) {
    if (e164 == null) return '';
    return e164.startsWith('+251') ? '0${e164.substring(4)}' : e164;
  }

  @override
  void initState() {
    super.initState();
    for (final TextEditingController c in <TextEditingController>[
      _name,
      _customKind,
      _otherArea,
      _street,
      _phone,
      _account,
      _holder,
    ]) {
      c.addListener(_sync);
    }
    _sync();
    _loadBanks();
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _name,
      _customKind,
      _otherArea,
      _street,
      _phone,
      _account,
      _holder,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _sync() => setState(() {
    _d
      ..name = _name.text
      ..customKind = _customKind.text
      ..otherArea = _otherArea.text
      ..street = _street.text
      ..phone = _phone.text
      ..accountNumber = _account.text
      ..accountName = _holder.text;
  });

  Future<void> _loadBanks() async {
    try {
      final List<PayoutBank> banks = await ProviderApi.instance
          .listPayoutBanks();
      if (mounted) setState(() => _banks = banks);
    } catch (_) {
      if (mounted) setState(() => _banksFailed = true);
    }
  }

  int get _part => _parts.indexWhere((p) => p.contains(_step));

  bool get _canNext => switch (_step) {
    _Step.kind =>
      _d.kind != null &&
          (_d.kind != kOtherKind || _d.customKind.trim().length >= 2),
    _Step.place =>
      _d.name.trim().length >= 2 &&
          _d.location.length >= 2 &&
          AuthService.normalizeEthiopianPhone(_d.phone) != null,
    _Step.hours => _d.hoursProblem == null,
    _Step.services => _d.services.isNotEmpty,
    _Step.photos => _d.cover != null,
    _ => true,
  };

  String get _nextLabel => switch (_step) {
    _Step.intro1 || _Step.intro2 || _Step.intro3 => 'Start',
    _Step.payout => _d.hasPayout ? 'Next' : 'Skip for now',
    _Step.review => 'Go live',
    _ => 'Next',
  };

  void _go(_Step to) {
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = to.index > _step.index;
      _step = to;
    });
  }

  void _next() {
    if (_step == _Step.review) {
      _goLive();
      return;
    }
    _go(_Step.values[_step.index + 1]);
  }

  void _back() {
    if (_step == _Step.intro1) {
      Navigator.of(context).maybePop();
      return;
    }
    _go(_Step.values[_step.index - 1]);
  }

  Future<void> _goLive() async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        pageBuilder: (_, _, _) => GoLiveScreen(draft: _d, onDone: _finish),
        transitionsBuilder: (_, Animation<double> a, _, Widget child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _finish() async {
    await SidePreference.instance.save(AppSide.business);
    if (!mounted) return;
    if (widget.onSetupComplete != null) {
      widget.onSetupComplete!();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => const ProviderRootShell()),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return PopScope(
      canPop: _step == _Step.intro1,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(BotaIcons.x, size: 22),
                    ),
                    const Spacer(),
                    if (_step != _Step.intro1)
                      Text(
                        'Part ${_part + 1} of 3',
                        style: AppTypography.labelMedium.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: AppMotion.durationOf(
                    context,
                    const Duration(milliseconds: 320),
                  ),
                  switchInCurve: AppMotion.emDec,
                  switchOutCurve: AppMotion.emAcc,
                  transitionBuilder: (Widget child, Animation<double> a) {
                    if (reduce) return FadeTransition(opacity: a, child: child);
                    final bool incoming = child.key == ValueKey<_Step>(_step);
                    final double dx = (incoming == _forward) ? 0.08 : -0.08;
                    return FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(dx, 0),
                          end: Offset.zero,
                        ).animate(a),
                        child: child,
                      ),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey<_Step>(_step),
                    child: _body(),
                  ),
                ),
              ),
              _Footer(
                part: _part,
                fill: List<double>.generate(3, (int i) {
                  if (i < _part) return 1;
                  if (i > _part) return 0;
                  final List<_Step> p = _parts[i];
                  return (p.indexOf(_step) + 1) / p.length;
                }),
                onBack: _step == _Step.intro1 ? null : _back,
                nextLabel: _nextLabel,
                onNext: _canNext ? _next : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() => switch (_step) {
    _Step.intro1 => const _Intro(
      part: 1,
      title: 'Tell us about your business',
      body:
          'What you do, where you are and when you are open. Any business '
          'that works by appointment can join. No licence needed.',
      glass: GlassKind.book,
    ),
    _Step.intro2 => const _Intro(
      part: 2,
      title: 'Set up what you offer',
      body:
          'Your services with their time and price, and the deposit '
          'customers pay to hold a time.',
      glass: GlassKind.all,
    ),
    _Step.intro3 => const _Intro(
      part: 3,
      title: 'Add photos and go live',
      body:
          'Where your money goes, the photos customers see first, and one '
          'last look before you go live.',
      glass: GlassKind.photo,
    ),
    _Step.kind => _kind(),
    _Step.place => _place(),
    _Step.hours => _hours(),
    _Step.services => _services(),
    _Step.deposit => _deposit(),
    _Step.payout => _payout(),
    _Step.photos => _photos(),
    _Step.review => _review(),
  };

  // ── Part 1 ───────────────────────────────────────────────────────────────

  Widget _kind() => _Page(
    title: 'What kind of business is it?',
    children: <Widget>[
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.95,
        children: <Widget>[
          for (final BusinessKind k in kBusinessKinds)
            _KindTile(
              kind: k,
              selected: _d.kind == k.id,
              onTap: () => setState(() => _d.kind = k.id),
            ),
        ],
      ),
      if (_d.kind == kOtherKind) ...<Widget>[
        const _Label('What do you do?'),
        GroupedFields(
          fields: <GroupedField>[
            GroupedField(
              label: 'Your kind of business',
              controller: _customKind,
              hint: 'Tailor, tutor, henna…',
            ),
          ],
        ),
      ],
    ],
  );

  Widget _place() => _Page(
    title: 'Where can customers find you?',
    children: <Widget>[
      GroupedFields(
        fields: <GroupedField>[
          GroupedField(
            label: 'Business name',
            controller: _name,
            hint: 'Abebe Barbershop',
            textInputAction: TextInputAction.next,
          ),
          GroupedField(
            label: 'Phone for customers',
            controller: _phone,
            hint: '09…',
            keyboardType: TextInputType.phone,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
            ],
          ),
        ],
      ),
      const _Label('Area'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final DeliveryArea a in DeliveryArea.known.where(
            (DeliveryArea a) => a.id != DeliveryArea.all.id,
          ))
            _Chip(
              label: a.name,
              selected: _d.area == a.name,
              onTap: () => setState(() => _d.area = a.name),
            ),
          _Chip(
            label: 'Another area',
            selected: _d.area == '',
            onTap: () => setState(() => _d.area = ''),
          ),
        ],
      ),
      if (_d.area == '') ...<Widget>[
        const SizedBox(height: 12),
        GroupedFields(
          fields: <GroupedField>[
            GroupedField(
              label: 'Your area',
              controller: _otherArea,
              hint: 'Ayat',
            ),
          ],
        ),
      ],
      const _Label('Street or landmark (optional)'),
      GroupedFields(
        fields: <GroupedField>[
          GroupedField(
            label: 'Street or landmark',
            controller: _street,
            hint: 'Next to Edna Mall, 2nd floor',
          ),
        ],
      ),
    ],
  );

  Future<TimeOfDay?> _pick(TimeOfDay initial) =>
      showTimePicker(context: context, initialTime: initial);

  Widget _hours() {
    final String? problem = _d.hoursProblem;
    return _Page(
      title: 'When are you open?',
      children: <Widget>[
        for (int i = 0; i < 7; i++)
          _SwitchLine(
            label: _weekdays[i],
            value: _d.openDays[i],
            onChanged: (bool v) => setState(() => _d.openDays[i] = v),
          ),
        const _Label('Hours on open days'),
        Row(
          children: <Widget>[
            Expanded(
              child: _TimeBox(
                label: 'Opens',
                time: _d.opens,
                onTap: () async {
                  final TimeOfDay? t = await _pick(_d.opens);
                  if (t != null) setState(() => _d.opens = t);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TimeBox(
                label: 'Closes',
                time: _d.closes,
                onTap: () async {
                  final TimeOfDay? t = await _pick(_d.closes);
                  if (t != null) setState(() => _d.closes = t);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _SwitchLine(
          label: 'Lunch break',
          value: _d.lunch,
          onChanged: (bool v) => setState(() => _d.lunch = v),
        ),
        if (_d.lunch)
          Row(
            children: <Widget>[
              Expanded(
                child: _TimeBox(
                  label: 'From',
                  time: _d.lunchFrom,
                  onTap: () async {
                    final TimeOfDay? t = await _pick(_d.lunchFrom);
                    if (t != null) setState(() => _d.lunchFrom = t);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TimeBox(
                  label: 'To',
                  time: _d.lunchTo,
                  onTap: () async {
                    final TimeOfDay? t = await _pick(_d.lunchTo);
                    if (t != null) setState(() => _d.lunchTo = t);
                  },
                ),
              ),
            ],
          ),
        if (problem != null) _Note(problem, error: true),
        const _Label('Customers at the same time'),
        _Stepper(
          value: _d.capacity,
          caption: _d.capacity == 1
              ? 'One customer at a time'
              : '${_d.capacity} chairs, rooms or staff',
          onChanged: (int v) => setState(() => _d.capacity = v.clamp(1, 50)),
        ),
      ],
    );
  }

  // ── Part 2 ───────────────────────────────────────────────────────────────

  Future<void> _addService([int? index]) async {
    final DraftService? s = await showModalBottomSheet<DraftService>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _ServiceSheet(initial: index == null ? null : _d.services[index]),
    );
    if (s == null) return;
    setState(() {
      if (index == null) {
        _d.services.add(s);
      } else {
        _d.services[index] = s;
      }
    });
  }

  Widget _services() => _Page(
    title: 'What can customers book?',
    subtitle:
        'Add each service with its time and price. You can change them any time.',
    children: <Widget>[
      for (int i = 0; i < _d.services.length; i++)
        _ServiceLine(
          service: _d.services[i],
          onEdit: () => _addService(i),
          onRemove: () => setState(() => _d.services.removeAt(i)),
        ),
      const SizedBox(height: 12),
      BotaButton(
        label: _d.services.isEmpty ? 'Add a service' : 'Add another',
        style: BotaButtonStyle.ghost,
        icon: BotaIcons.plus,
        onPressed: () => _addService(),
      ),
    ],
  );

  Widget _deposit() {
    final double price = _d.services.isEmpty ? 300 : _d.services.first.priceETB;
    final String service = _d.services.isEmpty
        ? 'a service'
        : _d.services.first.name;
    final double dep = _d.deposit.depositFor(price);
    return _Page(
      title: 'The deposit',
      subtitle: 'Customers pay it to hold a time. It stops empty chairs.',
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _Chip(
                label: 'Part of the price',
                selected: !_d.fixedDeposit,
                wide: true,
                onTap: () => setState(() => _d.fixedDeposit = false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Chip(
                label: 'A fixed amount',
                selected: _d.fixedDeposit,
                wide: true,
                onTap: () => setState(() => _d.fixedDeposit = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (!_d.fixedDeposit) ...<Widget>[
          Text(
            '${_d.percent}%',
            style: AppTypography.display.copyWith(
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          Slider(
            value: _d.percent.toDouble(),
            min: 10,
            max: 100,
            divisions: 18,
            label: '${_d.percent}%',
            onChanged: (double v) => setState(() => _d.percent = v.round()),
          ),
        ] else
          _Stepper(
            value: _d.fixedETB,
            step: 50,
            caption: 'ETB ${_d.fixedETB}',
            onChanged: (int v) =>
                setState(() => _d.fixedETB = v.clamp(50, 100000)),
          ),
        _Note(
          'For $service at ETB ${price.toStringAsFixed(0)}, the customer pays '
          'ETB ${dep.toStringAsFixed(0)} now and ETB ${(price - dep).toStringAsFixed(0)} at your place.',
          violet: true,
        ),
        const _Label('Free cancelling until this long before'),
        Row(
          children: <Widget>[
            for (final int h in const <int>[12, 24, 48]) ...<Widget>[
              Expanded(
                child: _Chip(
                  label: '$h hours',
                  selected: _d.cancelHours == h,
                  wide: true,
                  onTap: () => setState(() => _d.cancelHours = h),
                ),
              ),
              if (h != 48) const SizedBox(width: 8),
            ],
          ],
        ),
        const _Note(
          'BOTA keeps 10% of each deposit. The rest is yours. If a customer '
          'cancels in time, the deposit goes back to them. If they cancel late '
          'or don\'t come, you keep your share. Deposits are at least 10% of '
          'the price and ETB 50.',
        ),
      ],
    );
  }

  // ── Part 3 ───────────────────────────────────────────────────────────────

  Widget _payout() {
    final List<PayoutBank> banks = _banks ?? const <PayoutBank>[];
    final List<PayoutBank> wallets = banks
        .where((b) => b.type == 'mobile_money')
        .toList();
    final List<PayoutBank> realBanks = banks
        .where((b) => b.type != 'mobile_money')
        .toList();
    return _Page(
      title: 'Where should Chapa send your money?',
      subtitle:
          'Your share of each deposit goes here. You can add it later in Business › Payout.',
      children: <Widget>[
        if (_banks == null && !_banksFailed)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: PenLoader(size: 48, semanticsLabel: 'Loading banks'),
            ),
          )
        else if (banks.isEmpty)
          const _Note(
            'Payouts can be set up after you go live, from Business › Payout.',
          )
        else ...<Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final PayoutBank b in <PayoutBank>[
                ...wallets,
                ...realBanks.take(6),
              ])
                _Chip(
                  label: b.name,
                  selected: _d.bank?.slug == b.slug,
                  onTap: () => setState(() => _d.bank = b),
                ),
            ],
          ),
          if (realBanks.length > 6) ...<Widget>[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue:
                  realBanks.skip(6).any((b) => b.slug == _d.bank?.slug)
                  ? _d.bank!.slug
                  : null,
              hint: const Text('Another bank'),
              items: <DropdownMenuItem<String>>[
                for (final PayoutBank b in realBanks.skip(6))
                  DropdownMenuItem<String>(value: b.slug, child: Text(b.name)),
              ],
              onChanged: (String? slug) => setState(
                () => _d.bank = realBanks.firstWhere((b) => b.slug == slug),
              ),
            ),
          ],
          if (_d.bank != null) ...<Widget>[
            const SizedBox(height: 16),
            GroupedFields(
              fields: <GroupedField>[
                GroupedField(
                  label: _d.bank!.type == 'mobile_money'
                      ? 'Phone number'
                      : 'Account number',
                  controller: _account,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                ),
                GroupedField(label: 'Name on the account', controller: _holder),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Future<void> _pickInto(void Function(PickedPhoto p) put) async {
    final PickedPhoto? p = await pickPhoto(context);
    if (p != null && mounted) setState(() => put(p));
  }

  Widget _photos() => _Page(
    title: 'Add your photos',
    subtitle: 'The cover is what customers see first. The rest are optional.',
    children: <Widget>[
      _CoverPicker(
        cover: _d.cover,
        face: _d.face,
        onCover: () => _pickInto((p) => _d.cover = p),
        onFace: () => _pickInto((p) => _d.face = p),
      ),
      const SizedBox(height: 44),
      Row(
        children: <Widget>[
          for (int i = 0; i < 4; i++) ...<Widget>[
            Expanded(
              child: _PhotoSlot(
                photo: i < _d.more.length ? _d.more[i] : null,
                enabled: i <= _d.more.length,
                onTap: () => _pickInto((p) {
                  if (i < _d.more.length) {
                    _d.more[i] = p;
                  } else {
                    _d.more.add(p);
                  }
                }),
              ),
            ),
            if (i < 3) const SizedBox(width: 8),
          ],
        ],
      ),
    ],
  );

  Widget _review() {
    final BusinessKind? k = kBusinessKinds
        .where((x) => x.id == _d.kind)
        .firstOrNull;
    final List<String> days = <String>[
      for (int i = 0; i < 7; i++)
        if (_d.openDays[i]) _weekdays[i],
    ];
    String t(TimeOfDay x) => SignUpDraft.hhmm(x);
    return _Page(
      title: 'One last look',
      children: <Widget>[
        _ReviewBlock(
          title: 'About your business',
          lines: <String>[
            '${_d.name.trim()} · ${_d.kind == kOtherKind ? _d.customKind.trim() : (k?.name ?? '')}',
            [
              _d.location,
              if (_d.street.trim().isNotEmpty) _d.street.trim(),
            ].join(', '),
            '${days.join(', ')} · ${t(_d.opens)} to ${t(_d.closes)}'
                '${_d.lunch ? ', lunch ${t(_d.lunchFrom)} to ${t(_d.lunchTo)}' : ''}',
            _d.capacity == 1
                ? 'One customer at a time'
                : '${_d.capacity} customers at a time',
          ],
          onEdit: () => _go(_Step.kind),
        ),
        _ReviewBlock(
          title: 'What you offer',
          lines: <String>[
            for (final DraftService s in _d.services)
              '${s.name} · ${s.minutes} min · ETB ${s.priceETB.toStringAsFixed(0)}',
            'Deposit: ${_d.deposit.label} · free cancelling ${_d.cancelHours} hours before',
          ],
          onEdit: () => _go(_Step.services),
        ),
        _ReviewBlock(
          title: 'Photos and payout',
          lines: <String>[
            '${1 + (_d.face == null ? 0 : 1) + _d.more.length} photo${_d.more.isEmpty && _d.face == null ? '' : 's'}',
            _d.hasPayout
                ? 'Payout: ${_d.bank!.name} ·••• ${_d.accountNumber.substring(_d.accountNumber.length - 4)}'
                : 'Payout: not set yet. Add it later in Business › Payout.',
          ],
          attention: !_d.hasPayout,
          onEdit: () => _go(_Step.payout),
        ),
        const _Note(
          'You are listed as soon as you go live. The Verified badge comes '
          'after BOTA checks your business.',
        ),
      ],
    );
  }
}

// ── Go live ─────────────────────────────────────────────────────────────────

/// Saves everything: the business first, then its deposit and capacity,
/// payout and photos. Only the first call can fail the whole thing; a later
/// failure is named on "You're on BOTA" so it can be fixed from Business.
class GoLiveScreen extends StatefulWidget {
  const GoLiveScreen({
    super.key,
    required this.draft,
    required this.onDone,
    this.api,
  });

  final SignUpDraft draft;
  final Future<void> Function() onDone;
  final ProviderApi? api;

  @override
  State<GoLiveScreen> createState() => _GoLiveScreenState();
}

class _GoLiveScreenState extends State<GoLiveScreen> {
  bool _done = false;
  String? _error;
  final List<String> _later = <String>[];

  ProviderApi get _api => widget.api ?? ProviderApi.instance;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _error = null;
      _later.clear();
    });
    final SignUpDraft d = widget.draft;
    final DateTime started = DateTime.now();
    try {
      await _api.createBusiness(
        businessName: d.name.trim(),
        categoryId: d.kind!,
        customCategory: d.kind == kOtherKind ? d.customKind.trim() : null,
        phone: AuthService.normalizeEthiopianPhone(d.phone)!,
        location: d.location,
        fullAddress: d.street.trim().isEmpty ? null : d.street.trim(),
        openTime: d.opens.hour,
        closeTime: d.closes.minute > 0
            ? (d.closes.hour + 1).clamp(1, 24)
            : d.closes.hour,
        services: <Map<String, dynamic>>[
          for (final DraftService s in d.services) s.toApi(),
        ],
        workingHours: d.workingHours(),
      );
    } on ApiException catch (e) {
      if (e.code != 'BUSINESS_EXISTS') {
        if (mounted) setState(() => _error = e.message);
        return;
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not reach BOTA. Check your connection and try again.',
        );
      }
      return;
    }

    Future<void> attempt(String what, Future<Object?> Function() call) async {
      try {
        await call();
      } catch (_) {
        _later.add(what);
      }
    }

    await attempt(
      'the deposit',
      () => _api.updateBusiness(
        deposit: d.deposit,
        cancelWindowHours: d.cancelHours,
        capacity: d.capacity,
      ),
    );
    if (d.hasPayout) {
      await attempt(
        'the payout',
        () => _api.setPayout(
          bankSlug: d.bank!.slug,
          accountNumber: d.accountNumber.trim(),
          accountName: d.accountName.trim(),
        ),
      );
    }
    if (d.cover != null) {
      await attempt(
        'the cover photo',
        () => _api.setCover(d.cover!.bytes, d.cover!.filename),
      );
    }
    for (final PickedPhoto p in <PickedPhoto>[
      if (d.face != null) d.face!,
      ...d.more,
    ]) {
      await attempt('a photo', () => _api.addGalleryPhoto(p.bytes, p.filename));
    }

    // Let the B finish writing once, so the moment reads.
    final Duration spent = DateTime.now().difference(started);
    const Duration minimum = Duration(milliseconds: 1400);
    if (spent < minimum) await Future<void>.delayed(minimum - spent);
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final SignUpDraft d = widget.draft;
    final List<String> later = _later.toSet().toList();
    return PopScope(
      canPop: _error != null,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: AnimatedSwitcher(
              duration: AppMotion.durationOf(
                context,
                const Duration(milliseconds: 360),
              ),
              child: _error != null
                  ? Column(
                      key: const ValueKey<String>('error'),
                      children: <Widget>[
                        const Spacer(),
                        Text(
                          'Could not go live',
                          style: AppTypography.screenTitle,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyLarge.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        BotaButton(label: 'Try again', onPressed: _run),
                        const SizedBox(height: 8),
                        BotaButton(
                          label: 'Back to the review',
                          style: BotaButtonStyle.ghost,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    )
                  : !_done
                  ? Column(
                      key: const ValueKey<String>('busy'),
                      children: <Widget>[
                        const Spacer(),
                        const PenLoader(size: 84, semanticsLabel: 'Going live'),
                        const SizedBox(height: 20),
                        Text(
                          'Putting ${d.name.trim()} on BOTA',
                          textAlign: TextAlign.center,
                          style: AppTypography.titleMedium.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                      ],
                    )
                  : Column(
                      key: const ValueKey<String>('done'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Spacer(),
                        const Center(
                          child: BotaGlassIcon(GlassKind.book, size: 88),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          "You're on BOTA",
                          textAlign: TextAlign.center,
                          style: AppTypography.screenTitle,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Customers can find and book ${d.name.trim()} now. The '
                          'Verified badge comes after our check.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyLarge.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (!d.hasPayout)
                          const _Note(
                            'Add where Chapa sends your money in Business › Payout, '
                            'so your share of deposits reaches you.',
                            violet: true,
                          ),
                        if (later.isNotEmpty)
                          _Note(
                            'We could not save ${later.join(', ')}. Add it again from the Business tab.',
                          ),
                        const Spacer(),
                        BotaButton(
                          label: 'Open Today',
                          onPressed: () => widget.onDone(),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Parts ───────────────────────────────────────────────────────────────────

class _Footer extends StatelessWidget {
  const _Footer({
    required this.part,
    required this.fill,
    required this.nextLabel,
    this.onBack,
    this.onNext,
  });

  final int part;
  final List<double> fill;
  final String nextLabel;
  final VoidCallback? onBack;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Row(
        children: <Widget>[
          for (int i = 0; i < 3; i++) ...<Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: fill[i]),
                  duration: AppMotion.durationOf(
                    context,
                    const Duration(milliseconds: 420),
                  ),
                  curve: AppMotion.emDec,
                  builder: (_, double v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 4,
                    color: AppColors.textPrimary,
                    backgroundColor: AppColors.border,
                  ),
                ),
              ),
            ),
            if (i < 2) const SizedBox(width: 4),
          ],
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Row(
          children: <Widget>[
            if (onBack != null)
              TextButton(
                onPressed: onBack,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  textStyle: AppTypography.button.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
                child: const Text('Back'),
              ),
            const Spacer(),
            SizedBox(
              width: 170,
              child: BotaButton(label: nextLabel, onPressed: onNext),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Intro extends StatelessWidget {
  const _Intro({
    required this.part,
    required this.title,
    required this.body,
    required this.glass,
  });

  final int part;
  final String title;
  final String body;
  final GlassKind glass;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        BotaGlassIcon(glass, size: 72),
        const SizedBox(height: 28),
        Text(
          'Step $part',
          style: AppTypography.labelLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.screenTitle),
        ),
        const SizedBox(height: 12),
        Text(
          body,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 80),
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: <Widget>[
      Semantics(
        header: true,
        child: Text(title, style: AppTypography.screenTitle),
      ),
      if (subtitle != null) ...<Widget>[
        const SizedBox(height: 8),
        Text(
          subtitle!,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
      const SizedBox(height: 22),
      ...children,
    ],
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(
      text,
      style: AppTypography.titleSmall.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.violet = false, this.error = false});

  final String text;
  final bool violet;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error
          ? AppColors.errorSoft
          : violet
          ? AppColors.primarySoft
          : AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      text,
      style: AppTypography.bodyMedium.copyWith(
        color: error ? AppColors.onErrorSoft : AppColors.textPrimary,
      ),
    ),
  );
}

class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final BusinessKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: kind.name,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.durationOf(
          context,
          const Duration(milliseconds: 200),
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BotaGlassIcon(kind.glass, size: 48, lite: true),
            const SizedBox(height: 8),
            Text(
              kind.name,
              style: AppTypography.labelLarge.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.wide = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.durationOf(
          context,
          const Duration(milliseconds: 180),
        ),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.borderStrong,
          ),
        ),
        child: Row(
          mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.labelLarge.copyWith(
                  color: selected ? AppColors.surface : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: wide ? 14 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SwitchLine extends StatelessWidget {
  const _SwitchLine({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: <Widget>[
        Expanded(child: Text(label, style: AppTypography.bodyLarge)),
        Switch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.label,
    required this.time,
    required this.onTap,
  });

  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: AppTypography.labelMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(time.format(context), style: AppTypography.titleMedium),
          ],
        ),
      ),
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.caption,
    required this.onChanged,
    this.step = 1,
  });

  final int value;
  final String caption;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(child: Text(caption, style: AppTypography.bodyLarge)),
      _Round(
        icon: Icons.remove,
        label: 'Less',
        onTap: () => onChanged(value - step),
      ),
      SizedBox(
        width: 48,
        child: Text(
          step == 1 ? '$value' : '',
          textAlign: TextAlign.center,
          style: AppTypography.titleMedium,
        ),
      ),
      _Round(
        icon: BotaIcons.plus,
        label: 'More',
        onTap: () => onChanged(value + step),
      ),
    ],
  );
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    style: IconButton.styleFrom(
      side: const BorderSide(color: AppColors.borderStrong),
      fixedSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 18, color: AppColors.textPrimary),
  );
}

class _ServiceLine extends StatelessWidget {
  const _ServiceLine({
    required this.service,
    required this.onEdit,
    required this.onRemove,
  });

  final DraftService service;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onEdit,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  service.name,
                  style: AppTypography.bodyLarge.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (service.premium)
                  Text(
                    'Premium · ${service.included.join(', ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.primaryHover,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  '${service.minutes} min · ETB ${service.priceETB.toStringAsFixed(0)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove ${service.name}',
            onPressed: onRemove,
            icon: const Icon(
              BotaIcons.x,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ServiceSheet extends StatefulWidget {
  const _ServiceSheet({this.initial});

  final DraftService? initial;

  @override
  State<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<_ServiceSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.initial?.priceETB.toStringAsFixed(0),
  );
  late int _minutes = widget.initial?.minutes ?? 30;
  late bool _premium = widget.initial?.premium ?? false;
  late final TextEditingController _included = TextEditingController(
    text: widget.initial?.included.join(', '),
  );

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _included.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.initial == null ? 'Add a service' : 'Edit service',
            style: AppTypography.titleLarge,
          ),
          const SizedBox(height: 16),
          GroupedFields(
            fields: <GroupedField>[
              GroupedField(label: 'Name', controller: _name, hint: 'Haircut'),
              GroupedField(
                label: 'Price',
                controller: _price,
                prefix: 'ETB',
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
              ),
            ],
          ),
          const _Label('How long it takes'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final int m in const <int>[15, 30, 45, 60, 90, 120])
                _Chip(
                  label: m < 60
                      ? '$m min'
                      : (m % 60 == 0 ? '${m ~/ 60} h' : '1 h 30'),
                  selected: _minutes == m,
                  onTap: () => setState(() => _minutes = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _SwitchLine(
            label: 'Premium service',
            value: _premium,
            onChanged: (bool v) => setState(() => _premium = v),
          ),
          if (_premium)
            GroupedFields(
              fields: <GroupedField>[
                GroupedField(
                  label: "What's included",
                  controller: _included,
                  hint: 'Hot towel, head massage',
                ),
              ],
            ),
          const SizedBox(height: 22),
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              _name,
              _price,
              _included,
            ]),
            builder: (_, _) {
              final double? p = double.tryParse(_price.text);
              final List<String> inc = splitIncluded(_included.text);
              final bool valid =
                  _name.text.trim().isNotEmpty &&
                  p != null &&
                  (!_premium || inc.isNotEmpty);
              return BotaButton(
                label: 'Save',
                onPressed: valid
                    ? () => Navigator.of(context).pop(
                        DraftService(
                          _name.text.trim(),
                          _minutes,
                          p,
                          premium: _premium,
                          included: inc,
                        ),
                      )
                    : null,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CoverPicker extends StatelessWidget {
  const _CoverPicker({
    this.cover,
    this.face,
    required this.onCover,
    required this.onFace,
  });

  final PickedPhoto? cover;
  final PickedPhoto? face;
  final VoidCallback onCover;
  final VoidCallback onFace;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 190,
    child: Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: Semantics(
            button: true,
            label: cover == null
                ? 'Add a cover photo'
                : 'Change the cover photo',
            child: GestureDetector(
              onTap: onCover,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                  image: cover == null
                      ? null
                      : DecorationImage(
                          image: MemoryImage(Uint8List.fromList(cover!.bytes)),
                          fit: BoxFit.cover,
                        ),
                ),
                alignment: Alignment.center,
                child: cover == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            BotaIcons.imageFill,
                            color: AppColors.primary,
                            size: 28,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Add a cover',
                            style: AppTypography.labelLarge.copyWith(
                              color: AppColors.primaryHover,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    : null,
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          bottom: -34,
          child: Semantics(
            button: true,
            label: face == null
                ? 'Add a profile photo'
                : 'Change the profile photo',
            child: GestureDetector(
              onTap: onFace,
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surfaceAlt,
                  border: Border.all(color: AppColors.surface, width: 4),
                  image: face == null
                      ? null
                      : DecorationImage(
                          image: MemoryImage(Uint8List.fromList(face!.bytes)),
                          fit: BoxFit.cover,
                        ),
                ),
                alignment: Alignment.center,
                child: face == null
                    ? const Icon(BotaIcons.plus, color: AppColors.textSecondary)
                    : null,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({this.photo, required this.enabled, required this.onTap});

  final PickedPhoto? photo;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: Semantics(
      button: true,
      enabled: enabled,
      label: photo == null ? 'Add a photo' : 'Change this photo',
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            image: photo == null
                ? null
                : DecorationImage(
                    image: MemoryImage(Uint8List.fromList(photo!.bytes)),
                    fit: BoxFit.cover,
                  ),
          ),
          child: photo == null
              ? Icon(
                  BotaIcons.plus,
                  color: enabled ? AppColors.textSecondary : AppColors.border,
                )
              : null,
        ),
      ),
    ),
  );
}

class _ReviewBlock extends StatelessWidget {
  const _ReviewBlock({
    required this.title,
    required this.lines,
    required this.onEdit,
    this.attention = false,
  });

  final String title;
  final List<String> lines;
  final VoidCallback onEdit;
  final bool attention;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 16),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (int i = 0; i < lines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    lines[i],
                    style: AppTypography.bodyMedium.copyWith(
                      color: attention && i == lines.length - 1
                          ? AppColors.primaryHover
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        TextButton(
          onPressed: onEdit,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            textStyle: AppTypography.labelLarge.copyWith(
              decoration: TextDecoration.underline,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: const Text('Edit'),
        ),
      ],
    ),
  );
}
