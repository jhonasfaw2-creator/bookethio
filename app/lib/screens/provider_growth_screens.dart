import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../services/api_client.dart';
import '../widgets/settings_parts.dart';

/// What the loyalty sheet hands back: a card, or [off].
@immutable
class LoyaltyDraft {
  const LoyaltyDraft({this.every, this.reward});
  const LoyaltyDraft.off() : every = null, reward = null;

  final int? every;
  final String? reward;
  bool get off => every == null;
}

/// "Every 5 visits = a free haircut", or Off.
String loyaltyLine(int? every, String? reward) =>
    every == null || reward == null ? 'Off' : 'Every $every visits: $reward';

/// Turn the loyalty card on (how many visits, what they get) or off.
Future<LoyaltyDraft?> showLoyaltySheet(
  BuildContext context, {
  int? every,
  String? reward,
}) => showModalBottomSheet<LoyaltyDraft>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => _LoyaltySheet(every: every, reward: reward),
);

class _LoyaltySheet extends StatefulWidget {
  const _LoyaltySheet({this.every, this.reward});

  final int? every;
  final String? reward;

  @override
  State<_LoyaltySheet> createState() => _LoyaltySheetState();
}

class _LoyaltySheetState extends State<_LoyaltySheet> {
  late int _every = widget.every ?? 5;
  late final TextEditingController _reward = TextEditingController(
    text: widget.reward ?? '',
  );

  @override
  void initState() {
    super.initState();
    _reward.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _reward.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Loyalty card',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Customers see their progress on your page. When a card is full '
            'they are told, and you give the reward at your place.',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Every',
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final int n in const <int>[3, 5, 8, 10])
                GrowthPill(
                  label: '$n visits',
                  selected: _every == n,
                  onTap: () => setState(() => _every = n),
                ),
            ],
          ),
          const SizedBox(height: 16),
          GroupedFields(
            fields: <GroupedField>[
              GroupedField(
                label: 'They get',
                controller: _reward,
                hint: 'a free haircut',
              ),
            ],
          ),
          const SizedBox(height: 18),
          BotaButton(
            label: 'Save loyalty card',
            onPressed: _reward.text.trim().length < 3
                ? null
                : () => Navigator.pop(
                    context,
                    LoyaltyDraft(every: _every, reward: _reward.text.trim()),
                  ),
          ),
          if (widget.every != null)
            TextButton(
              onPressed: () => Navigator.pop(context, const LoyaltyDraft.off()),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Turn off'),
            ),
        ],
      ),
    ),
  );
}

/// The come-back reminder choices, in weeks; null is off.
const List<int?> kComeBackWeeks = <int?>[null, 2, 3, 4, 6, 8, 12];

String comeBackLine(int? weeks) =>
    weeks == null ? 'Off' : 'After $weeks weeks without a visit';

/// A running deal.
@immutable
class BusinessOffer {
  const BusinessOffer({
    required this.id,
    required this.title,
    required this.endsAt,
    this.details,
  });

  final String id;
  final String title;
  final String? details;
  final DateTime endsAt;

  factory BusinessOffer.fromApi(Map<String, dynamic> j) => BusinessOffer(
    id: j['id'] as String,
    title: j['title'] as String,
    details: j['details'] as String?,
    endsAt: DateTime.parse(j['endsAt'] as String).toLocal(),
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

/// "Until 21 Dec".
String offerUntil(DateTime d) => 'Until ${d.day} ${_months[d.month - 1]}';

/// What the offers page needs from the server; tests pass a fake.
abstract interface class OffersApi {
  Future<List<BusinessOffer>> list();
  Future<List<BusinessOffer>> add(String title, String? details, int days);
  Future<List<BusinessOffer>> remove(String id);
}

class LiveOffersApi implements OffersApi {
  LiveOffersApi({ApiClient? api}) : _api = api ?? ApiClient();
  final ApiClient _api;

  List<BusinessOffer> _read(Map<String, dynamic> j) => (j['offers'] as List)
      .cast<Map<String, dynamic>>()
      .map(BusinessOffer.fromApi)
      .toList();

  @override
  Future<List<BusinessOffer>> list() async =>
      _read(await _api.get('/providers/me/offers'));

  @override
  Future<List<BusinessOffer>> add(
    String title,
    String? details,
    int days,
  ) async => _read(
    await _api.post(
      '/providers/me/offers',
      body: {'title': title, 'details': ?details, 'days': days},
    ),
  );

  @override
  Future<List<BusinessOffer>> remove(String id) async =>
      _read(await _api.delete('/providers/me/offers/$id'));
}

/// The business's running offers (up to three), with Add and Remove.
class ProviderOffersScreen extends StatefulWidget {
  const ProviderOffersScreen({super.key, this.api});

  final OffersApi? api;

  @override
  State<ProviderOffersScreen> createState() => _ProviderOffersScreenState();
}

class _ProviderOffersScreenState extends State<ProviderOffersScreen> {
  late final OffersApi _api = widget.api ?? LiveOffersApi();
  List<BusinessOffer>? _offers;

  @override
  void initState() {
    super.initState();
    // After the first frame: _run reaches the snackbar host through context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(_api.list);
    });
  }

  Future<void> _run(Future<List<BusinessOffer>> Function() f) async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    try {
      final List<BusinessOffer> offers = await f();
      if (mounted) setState(() => _offers = offers);
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted && _offers == null) setState(() => _offers = const []);
    }
  }

  Future<void> _add() async {
    final (String, String?, int)? d =
        await showModalBottomSheet<(String, String?, int)>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          backgroundColor: AppColors.surface,
          barrierColor: AppColors.backdrop,
          builder: (_) => const _OfferSheet(),
        );
    if (d == null) return;
    HapticFeedback.mediumImpact();
    await _run(() => _api.add(d.$1, d.$2, d.$3));
  }

  @override
  Widget build(BuildContext context) {
    final List<BusinessOffer>? offers = _offers;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Offers'),
      body: offers == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: <Widget>[
                Text(
                  'Offers show on your page and on Home until they end. '
                  'You honour them at your place.',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                for (int i = 0; i < offers.length; i++)
                  SettingsRow(
                    icon: BotaIcons.sparkleFill,
                    title: offers[i].title,
                    value: <String>[
                      if (offers[i].details != null) offers[i].details!,
                      offerUntil(offers[i].endsAt),
                    ].join(' · '),
                    divider: i < offers.length - 1,
                    trailing: IconButton(
                      tooltip: 'Remove ${offers[i].title}',
                      onPressed: () => _run(() => _api.remove(offers[i].id)),
                      icon: const Icon(
                        BotaIcons.trashFill,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                if (offers.length < 3)
                  BotaButton(
                    label: offers.isEmpty ? 'Add an offer' : 'Add another',
                    icon: BotaIcons.plus,
                    style: BotaButtonStyle.ghost,
                    onPressed: _add,
                  )
                else
                  Text(
                    'Up to three offers at a time.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _OfferSheet extends StatefulWidget {
  const _OfferSheet();

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _details = TextEditingController();
  int _days = 7;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'New offer',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          GroupedFields(
            fields: <GroupedField>[
              GroupedField(
                label: 'Offer',
                controller: _title,
                hint: '20% off fades',
                textInputAction: TextInputAction.next,
              ),
              GroupedField(
                label: 'Details (optional)',
                controller: _details,
                hint: 'Weekdays before noon',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Runs for',
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final int d in const <int>[3, 7, 14, 30])
                GrowthPill(
                  label: d == 7 ? '1 week' : (d == 14 ? '2 weeks' : '$d days'),
                  selected: _days == d,
                  onTap: () => setState(() => _days = d),
                ),
            ],
          ),
          const SizedBox(height: 18),
          BotaButton(
            label: 'Post offer',
            onPressed: _title.text.trim().length < 3
                ? null
                : () => Navigator.pop(context, (
                    _title.text.trim(),
                    _details.text.trim().isEmpty ? null : _details.text.trim(),
                    _days,
                  )),
          ),
        ],
      ),
    ),
  );
}

/// An ink choice pill (choices are ink; violet is for the main button).
class GrowthPill extends StatelessWidget {
  const GrowthPill({
    super.key,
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
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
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
