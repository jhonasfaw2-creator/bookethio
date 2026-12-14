import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../models/service_model.dart' show formatEtb;
import '../services/api_client.dart';
import '../services/links.dart';
import '../widgets/settings_parts.dart';

/// One customer as the business sees them, from its own bookings.
@immutable
class BusinessCustomer {
  const BusinessCustomer({
    required this.phone,
    required this.name,
    required this.visits,
    required this.upcoming,
    required this.noShows,
    required this.spentETB,
    this.lastVisitAt,
    this.nextVisitAt,
    this.note,
  });

  final String phone;
  final String name;
  final int visits;
  final int upcoming;
  final int noShows;
  final double spentETB;
  final DateTime? lastVisitAt;
  final DateTime? nextVisitAt;
  final String? note;

  factory BusinessCustomer.fromApi(Map<String, dynamic> j) => BusinessCustomer(
    phone: j['phone'] as String,
    name: j['name'] as String,
    visits: (j['visits'] as num).toInt(),
    upcoming: (j['upcoming'] as num).toInt(),
    noShows: (j['noShows'] as num).toInt(),
    spentETB: (j['spentETB'] as num).toDouble(),
    lastVisitAt: _date(j['lastVisitAt']),
    nextVisitAt: _date(j['nextVisitAt']),
    note: j['note'] as String?,
  );
}

/// A past or coming visit on a customer's page.
@immutable
class CustomerVisit {
  const CustomerVisit({
    required this.serviceName,
    required this.start,
    required this.status,
    required this.priceETB,
    required this.walkIn,
  });

  final String serviceName;
  final DateTime start;
  final String status;
  final double priceETB;
  final bool walkIn;

  factory CustomerVisit.fromApi(Map<String, dynamic> j) => CustomerVisit(
    serviceName: j['serviceName'] as String,
    start: DateTime.parse(j['start'] as String).toLocal(),
    status: j['status'] as String,
    priceETB: (j['priceETB'] as num).toDouble(),
    walkIn: j['walkIn'] == true,
  );
}

/// Where a customer stands on the loyalty card.
@immutable
class CardProgress {
  const CardProgress({
    required this.every,
    required this.reward,
    required this.progress,
    required this.due,
  });

  final int every;
  final String reward;
  final int progress;
  final bool due;

  static CardProgress? fromApi(Object? j) => j is Map<String, dynamic>
      ? CardProgress(
          every: (j['every'] as num).toInt(),
          reward: j['reward'] as String,
          progress: (j['progress'] as num).toInt(),
          due: j['due'] == true,
        )
      : null;
}

DateTime? _date(Object? v) => v is String ? DateTime.parse(v).toLocal() : null;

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
String _day(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "3 visits · last 12 Dec · ETB 600".
String customerLine(BusinessCustomer c) => <String>[
  c.visits == 1 ? '1 visit' : '${c.visits} visits',
  if (c.lastVisitAt != null) 'last ${_day(c.lastVisitAt!)}',
  if (c.spentETB > 0) formatEtb(c.spentETB),
].join(' · ');

/// What the customer screens need from the server; tests pass a fake.
abstract interface class CustomersApi {
  Future<List<BusinessCustomer>> list();
  Future<(BusinessCustomer, List<CustomerVisit>, CardProgress?)> detail(
    String phone,
  );
  Future<void> setNote(String phone, String note);
  Future<CardProgress?> giveReward(String phone);
}

class LiveCustomersApi implements CustomersApi {
  LiveCustomersApi({ApiClient? api}) : _api = api ?? ApiClient();
  final ApiClient _api;

  @override
  Future<List<BusinessCustomer>> list() async {
    final json = await _api.get('/providers/me/customers');
    return (json['customers'] as List)
        .cast<Map<String, dynamic>>()
        .map(BusinessCustomer.fromApi)
        .toList();
  }

  @override
  Future<(BusinessCustomer, List<CustomerVisit>, CardProgress?)> detail(
    String phone,
  ) async {
    final json = await _api.get(
      '/providers/me/customers/${Uri.encodeComponent(phone)}',
    );
    return (
      BusinessCustomer.fromApi(json),
      (json['history'] as List)
          .cast<Map<String, dynamic>>()
          .map(CustomerVisit.fromApi)
          .toList(),
      CardProgress.fromApi(json['loyalty']),
    );
  }

  @override
  Future<CardProgress?> giveReward(String phone) async => CardProgress.fromApi(
    await _api.post(
      '/providers/me/customers/${Uri.encodeComponent(phone)}/reward',
    ),
  );

  @override
  Future<void> setNote(String phone, String note) async {
    await _api.put(
      '/providers/me/customers/${Uri.encodeComponent(phone)}/note',
      body: {'note': note},
    );
  }
}

/// Everyone who has booked or walked in with a number, newest first,
/// with a search box (name or number).
class ProviderCustomersScreen extends StatefulWidget {
  const ProviderCustomersScreen({super.key, CustomersApi? api}) : _api = api;

  final CustomersApi? _api;

  @override
  State<ProviderCustomersScreen> createState() =>
      _ProviderCustomersScreenState();
}

class _ProviderCustomersScreenState extends State<ProviderCustomersScreen> {
  late final CustomersApi _api = widget._api ?? LiveCustomersApi();
  final TextEditingController _q = TextEditingController();
  List<BusinessCustomer>? _all;
  String? _error;

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<BusinessCustomer> all = await _api.list();
      if (mounted) setState(() => _all = all);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(BusinessCustomer c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerPage(api: _api, customer: c),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final String q = _q.text.trim().toLowerCase();
    final List<BusinessCustomer>? shown = _all
        ?.where(
          (c) =>
              q.isEmpty ||
              c.name.toLowerCase().contains(q) ||
              c.phone.contains(q.replaceAll(' ', '')),
        )
        .toList();
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Customers'),
      body: _error != null
          ? _Message(text: _error!, action: 'Try again', onAction: _load)
          : shown == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: <Widget>[
                  if ((_all ?? const []).isNotEmpty)
                    TextField(
                      controller: _q,
                      decoration: InputDecoration(
                        hintText: 'Search by name or number',
                        prefixIcon: const Icon(
                          BotaIcons.magnifyingGlass,
                          size: 20,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceAlt,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  if ((_all ?? const []).isEmpty)
                    const _Message(
                      text:
                          'Your customers show up here after their first '
                          'booking, with their visits and your notes.',
                    ),
                  for (int i = 0; i < shown.length; i++)
                    SettingsRow(
                      icon: BotaIcons.userFill,
                      title: shown[i].name,
                      value: shown[i].nextVisitAt != null
                          ? '${customerLine(shown[i])} · next ${_day(shown[i].nextVisitAt!)}'
                          : customerLine(shown[i]),
                      divider: i < shown.length - 1,
                      onTap: () => _open(shown[i]),
                    ),
                ],
              ),
            ),
    );
  }
}

/// One customer: their numbers, a call button, the private note and every
/// visit.
class CustomerPage extends StatefulWidget {
  const CustomerPage({super.key, required this.api, required this.customer});

  final CustomersApi api;
  final BusinessCustomer customer;

  @override
  State<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends State<CustomerPage> {
  late BusinessCustomer _c = widget.customer;
  List<CustomerVisit>? _history;
  CardProgress? _card;
  late final TextEditingController _note = TextEditingController(
    text: widget.customer.note ?? '',
  );
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _note.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (BusinessCustomer c, List<CustomerVisit> h, CardProgress? card) =
          await widget.api.detail(_c.phone);
      if (mounted) {
        setState(() {
          _c = c;
          _history = h;
          _card = card;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _history = const <CustomerVisit>[]);
    }
  }

  Future<void> _giveReward() async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    try {
      final CardProgress? card = await widget.api.giveReward(_c.phone);
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => _card = card);
      m.showSnackBar(
        const SnackBar(content: Text('Reward given. Their card starts again.')),
      );
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _saveNote() async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    final FocusScopeNode focus = FocusScope.of(context);
    setState(() => _saving = true);
    try {
      await widget.api.setNote(_c.phone, _note.text.trim());
      HapticFeedback.selectionClick();
      m.showSnackBar(const SnackBar(content: Text('Note saved.')));
      focus.unfocus();
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool changed = _note.text.trim() != (widget.customer.note ?? '');
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BotaAppBar(title: _c.name),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          Row(
            children: <Widget>[
              _Stat(value: '${_c.visits}', label: 'Visits'),
              const SizedBox(width: 10),
              _Stat(value: formatEtb(_c.spentETB), label: 'Spent'),
              const SizedBox(width: 10),
              _Stat(value: '${_c.noShows}', label: 'No-shows'),
            ],
          ),
          const SizedBox(height: 12),
          SettingsRow(
            icon: BotaIcons.phoneFill,
            title: 'Call',
            value: _c.phone,
            divider: false,
            onTap: () => openLink(context, phoneUri(_c.phone)),
          ),
          if (_card != null) ...<Widget>[
            const SettingsLabel('Loyalty card'),
            Text(
              _card!.due
                  ? 'Card full: give ${_card!.reward}.'
                  : '${_card!.progress} of ${_card!.every} visits toward ${_card!.reward}.',
              style: AppTypography.bodyLarge,
            ),
            if (_card!.due) ...<Widget>[
              const SizedBox(height: 10),
              BotaButton(label: 'Give reward', onPressed: _giveReward),
            ],
          ],
          const SettingsLabel('Your note'),
          GroupedFields(
            fields: <GroupedField>[
              GroupedField(
                label: 'Only you can see this',
                controller: _note,
                hint: 'Likes a low fade. Allergic to…',
              ),
            ],
          ),
          if (changed) ...<Widget>[
            const SizedBox(height: 10),
            BotaButton(
              label: 'Save note',
              loading: _saving,
              semanticsLabel: 'Saving',
              onPressed: _saveNote,
            ),
          ],
          const SettingsLabel('Visits'),
          if (_history == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final CustomerVisit v in _history!)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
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
                            v.walkIn
                                ? '${v.serviceName} · walk-in'
                                : v.serviceName,
                            style: AppTypography.bodyLarge.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${_day(v.start)} · ${_status(v.status)}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatEtb(v.priceETB),
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  static String _status(String s) => switch (s) {
    'COMPLETED' => 'Done',
    'CONFIRMED' => 'Coming up',
    'PENDING' => 'Request',
    'IN_PROGRESS' => 'With you',
    'NO_SHOW' => 'No-show',
    'CANCELLED' => 'Cancelled',
    'DECLINED' => 'Declined',
    'EXPIRED' => 'Not answered',
    _ => s,
  };
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.titleLarge.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            label,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          text,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}
