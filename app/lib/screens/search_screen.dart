import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
import '../models/category_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/location_service.dart';
import '../widgets/bota_tab_bar.dart' show kBotaTabBarClearance;

/// Search, from the approved Home prototype (`#srch`): a back button and
/// one field with a violet ring at the top. Before typing it offers recent
/// searches, quick filters and a Browse grid of the glass category icons;
/// once there is a word or a category, the places that match, one row each
/// with what decides a tap: kind, area, rating and the next free time.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    this.onOpenProvider,
    this.initialCategoryId,
    this.onClose,
    this.api,
  });

  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final String? initialCategoryId;

  /// Goes back to where search was opened (Home).
  final VoidCallback? onClose;

  /// For tests; the real API otherwise.
  final SearchApi? api;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

/// What search needs from the server.
abstract interface class SearchApi {
  Future<List<CategoryModel>> categories();
  Future<List<ServiceProviderModel>> search({
    String? query,
    String? categoryId,
    required String sort,
    String? near,
    bool atHome = false,
  });
}

class _CustomerSearchApi implements SearchApi {
  const _CustomerSearchApi();

  @override
  Future<List<CategoryModel>> categories() =>
      CustomerApi.instance.listCategories();

  @override
  Future<List<ServiceProviderModel>> search({
    String? query,
    String? categoryId,
    required String sort,
    String? near,
    bool atHome = false,
  }) async => (await CustomerApi.instance.listProviders(
    query: query,
    categoryId: categoryId,
    sort: sort,
    near: near,
    atHome: atHome,
    limit: 40,
  )).providers;
}

/// The quick filters: each narrows what the server sent.
enum _Filter {
  nearMe('Near me'),
  comesToYou('Comes to you'),
  freeToday('Free today'),
  topRated('Top rated'),
  under500('Under ETB 500');

  const _Filter(this.label);
  final String label;
}

/// Recent searches, newest first, kept on the phone.
class RecentSearches {
  RecentSearches._();
  static final RecentSearches instance = RecentSearches._();

  static const String _key = 'prefs.recent_searches';
  static const int _max = 5;

  Future<List<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key) ??
      const <String>[];

  Future<List<String>> add(String query) async {
    final String q = query.trim();
    final List<String> list = List<String>.of(await load());
    if (q.length < 2) return list;
    list
      ..removeWhere((String s) => s.toLowerCase() == q.toLowerCase())
      ..insert(0, q);
    final List<String> kept = list.take(_max).toList();
    await (await SharedPreferences.getInstance()).setStringList(_key, kept);
    return kept;
  }

  Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_key);
}

class _SearchScreenState extends State<SearchScreen> {
  late final SearchApi _api = widget.api ?? const _CustomerSearchApi();
  final TextEditingController _field = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _debounce;

  List<CategoryModel> _categories = const <CategoryModel>[];
  List<String> _recent = const <String>[];
  CategoryModel? _category;
  _Filter? _filter;
  Spot? _spot = LocationService.instance.last;

  List<ServiceProviderModel>? _results;
  bool _loading = false;
  String? _error;
  int _request = 0;

  bool get _browsing =>
      _field.text.trim().isEmpty && _category == null && _filter == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final List<String> recent = await RecentSearches.instance.load();
    if (mounted) setState(() => _recent = recent);
    try {
      final List<CategoryModel> cats = await _api.categories();
      if (!mounted) return;
      setState(() => _categories = cats);
      final String? start = widget.initialCategoryId;
      if (start != null) {
        final CategoryModel? c = cats
            .where((CategoryModel c) => c.id == start)
            .firstOrNull;
        if (c != null) _pickCategory(c);
      }
    } on ApiException {
      // Typing still works without the Browse grid.
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onType(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _run);
  }

  Future<void> _run() async {
    if (_browsing) {
      setState(() {
        _results = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    final int id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final String q = _field.text.trim();
      final List<ServiceProviderModel> found = await _api.search(
        query: q.isEmpty ? null : q,
        categoryId: _category?.id,
        sort: switch (_filter) {
          _Filter.topRated => 'rating',
          _Filter.nearMe => 'near',
          _ => 'popular',
        },
        near: _filter == _Filter.nearMe ? _spot?.query : null,
        atHome: _filter == _Filter.comesToYou,
      );
      if (!mounted || id != _request) return;
      setState(() {
        _results = _apply(found);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _request) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  List<ServiceProviderModel> _apply(List<ServiceProviderModel> list) {
    final DateTime now = DateTime.now();
    return switch (_filter) {
      _Filter.freeToday => list.where((p) {
        final DateTime? at = p.nextFreeAt?.toLocal();
        return at != null &&
            at.year == now.year &&
            at.month == now.month &&
            at.day == now.day;
      }).toList(),
      _Filter.under500 => list.where((p) => p.startingPriceETB < 500).toList(),
      _ => list,
    };
  }

  void _pickCategory(CategoryModel c) {
    HapticFeedback.selectionClick();
    _focus.unfocus();
    setState(() => _category = c);
    _run();
  }

  Future<void> _toggleFilter(_Filter f) async {
    HapticFeedback.selectionClick();
    if (f == _Filter.nearMe && _filter != f) {
      final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
      final (Spot? spot, SpotProblem? problem) = await LocationService.instance
          .current(
            context,
            why:
                'BOTA shows the places closest to you first, with how far '
                'each one is. Your location stays on your phone; we only '
                'use it to sort.',
          );
      if (!mounted) return;
      if (spot == null) {
        if (problem != null) {
          m.showSnackBar(SnackBar(content: Text(problem.message)));
        }
        return;
      }
      _spot = spot;
    }
    setState(() => _filter = _filter == f ? null : f);
    _run();
  }

  void _useRecent(String q) {
    _field.text = q;
    _field.selection = TextSelection.collapsed(offset: q.length);
    _focus.unfocus();
    _run();
  }

  void _clear() {
    _field.clear();
    setState(() {
      _category = null;
      _filter = null;
    });
    _run();
    _focus.requestFocus();
  }

  Future<void> _open(ServiceProviderModel p) async {
    final String q = _field.text.trim();
    if (q.isNotEmpty) {
      final List<String> r = await RecentSearches.instance.add(q);
      if (mounted) setState(() => _recent = r);
    }
    widget.onOpenProvider?.call(p);
  }

  Future<void> _remember(String q) async {
    final List<String> r = await RecentSearches.instance.add(q);
    if (mounted) setState(() => _recent = r);
  }

  @override
  Widget build(BuildContext context) {
    final double bottom =
        MediaQuery.paddingOf(context).bottom + kBotaTabBarClearance;
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 6),
              child: Row(
                children: <Widget>[
                  if (widget.onClose != null)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: widget.onClose,
                      icon: const Icon(
                        BotaIcons.caretLeft,
                        size: 22,
                        color: AppColors.textPrimary,
                      ),
                    )
                  else
                    const SizedBox(width: 12),
                  Expanded(
                    child: _Field(
                      controller: _field,
                      focusNode: _focus,
                      onChanged: _onType,
                      onSubmitted: _remember,
                      onClear: _clear,
                      showClear: !_browsing,
                    ),
                  ),
                ],
              ),
            ),
            if (_category != null || _filter != null)
              _ActiveChips(
                category: _category,
                filter: _filter,
                onClearCategory: () {
                  setState(() => _category = null);
                  _run();
                },
                onClearFilter: () {
                  setState(() => _filter = null);
                  _run();
                },
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppMotion.durationOf(
                  context,
                  const Duration(milliseconds: 200),
                ),
                child: _browsing
                    ? _Browse(
                        key: const ValueKey<String>('browse'),
                        recent: _recent,
                        categories: _categories,
                        bottom: bottom,
                        onRecent: _useRecent,
                        onClearRecent: () async {
                          await RecentSearches.instance.clear();
                          if (mounted) setState(() => _recent = const []);
                        },
                        onFilter: _toggleFilter,
                        onCategory: _pickCategory,
                      )
                    : _Results(
                        key: const ValueKey<String>('results'),
                        loading: _loading,
                        error: _error,
                        results: _results,
                        query: _field.text.trim(),
                        bottom: bottom,
                        onRetry: _run,
                        onOpen: _open,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.showClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final bool showClear;

  @override
  Widget build(BuildContext context) {
    final OutlineInputBorder ring = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColors.primary, width: 2),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: AppTypography.bodyLarge,
      decoration: InputDecoration(
        hintText: 'Search services, places or areas',
        hintStyle: AppTypography.bodyLarge.copyWith(
          color: AppColors.textPlaceholder,
        ),
        filled: true,
        fillColor: AppColors.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: const Icon(
          BotaIcons.magnifyingGlass,
          size: 20,
          color: AppColors.textPrimary,
        ),
        suffixIcon: showClear
            ? IconButton(
                tooltip: 'Clear',
                onPressed: onClear,
                icon: const Icon(
                  BotaIcons.x,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              )
            : null,
        border: ring,
        enabledBorder: ring,
        focusedBorder: ring,
      ),
    );
  }
}

/// The category or filter in use, each with an × to drop it.
class _ActiveChips extends StatelessWidget {
  const _ActiveChips({
    required this.category,
    required this.filter,
    required this.onClearCategory,
    required this.onClearFilter,
  });

  final CategoryModel? category;
  final _Filter? filter;
  final VoidCallback onClearCategory;
  final VoidCallback onClearFilter;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        if (category != null)
          _Chip(
            label: category!.titleEn,
            selected: true,
            onTap: onClearCategory,
            removable: true,
          ),
        if (filter != null)
          _Chip(
            label: filter!.label,
            selected: true,
            onTap: onClearFilter,
            removable: true,
          ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.removable = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool removable;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: removable ? 'Remove $label' : label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: EdgeInsets.only(left: 14, right: removable ? 8 : 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: AppTypography.labelLarge.copyWith(
                color: selected ? AppColors.onPrimary : AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (removable) ...<Widget>[
              const SizedBox(width: 4),
              const Icon(BotaIcons.x, size: 14, color: AppColors.onPrimary),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text,
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Browse extends StatelessWidget {
  const _Browse({
    super.key,
    required this.recent,
    required this.categories,
    required this.bottom,
    required this.onRecent,
    required this.onClearRecent,
    required this.onFilter,
    required this.onCategory,
  });

  final List<String> recent;
  final List<CategoryModel> categories;
  final double bottom;
  final ValueChanged<String> onRecent;
  final VoidCallback onClearRecent;
  final ValueChanged<_Filter> onFilter;
  final ValueChanged<CategoryModel> onCategory;

  @override
  Widget build(BuildContext context) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 16),
    children: <Widget>[
      if (recent.isNotEmpty) ...<Widget>[
        _Heading('Recent', action: 'Clear', onAction: onClearRecent),
        for (final String q in recent)
          Semantics(
            button: true,
            child: InkWell(
              onTap: () => onRecent(q),
              child: SizedBox(
                height: 52,
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        BotaIcons.clock,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        q,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      const _Heading('Quick filters'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final _Filter f in _Filter.values)
            _Chip(label: f.label, selected: false, onTap: () => onFilter(f)),
        ],
      ),
      if (categories.isNotEmpty) ...<Widget>[
        const _Heading('Browse'),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final double w = (c.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final CategoryModel cat in categories)
                  SizedBox(
                    width: w,
                    child: _BrowseTile(
                      category: cat,
                      onTap: () => onCategory(cat),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ],
  );
}

class _BrowseTile extends StatelessWidget {
  const _BrowseTile({required this.category, required this.onTap});

  final CategoryModel category;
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
        child: Container(
          constraints: const BoxConstraints(minHeight: 74),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              BotaGlassIcon(glassKindFor(category.titleEn), size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category.titleEn,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Results extends StatelessWidget {
  const _Results({
    super.key,
    required this.loading,
    required this.error,
    required this.results,
    required this.query,
    required this.bottom,
    required this.onRetry,
    required this.onOpen,
  });

  final bool loading;
  final String? error;
  final List<ServiceProviderModel>? results;
  final String query;
  final double bottom;
  final VoidCallback onRetry;
  final ValueChanged<ServiceProviderModel> onOpen;

  @override
  Widget build(BuildContext context) {
    final List<ServiceProviderModel>? list = results;
    if (error != null) {
      return _Message(
        title: "Couldn't search right now",
        body: error!,
        action: 'Try again',
        onAction: onRetry,
      );
    }
    if (list == null) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (list.isEmpty && !loading) {
      final String shown = query.isEmpty ? 'this' : '"$query"';
      return _Message(
        title: 'Nothing matches $shown yet',
        body:
            'Try a service, like "haircut" or "car wash", or an area, like '
            '"Bole".',
      );
    }
    return AnimatedOpacity(
      opacity: loading ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, 4, 20, bottom + 16),
        itemCount: list.length + 1,
        itemBuilder: (BuildContext context, int i) => i == 0
            ? _Heading('${list.length} place${list.length == 1 ? '' : 's'}')
            : _ResultRow(
                provider: list[i - 1],
                onTap: () => onOpen(list[i - 1]),
              ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.provider, required this.onTap});

  final ServiceProviderModel provider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ServiceProviderModel p = provider;
    final List<String> parts = <String>[
      if (p.distanceKm != null) distanceLabel(p.distanceKm!),
      p.category.titleEn,
      if (p.location.isNotEmpty) p.location,
      if (p.reviewCount > 0) '★ ${p.rating.toStringAsFixed(1)}',
    ];
    final String? next = p.nextFreeAt == null ? null : p.nextSlotShort;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: <Widget>[
              _Thumb(provider: p),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      parts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (next != null)
                      Text(
                        'Next free $next',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.primaryHover,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                BotaIcons.caretRight,
                size: 16,
                color: AppColors.textPlaceholder,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.provider});

  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final Widget icon = ColoredBox(
      color: AppColors.surfaceAlt,
      child: Center(
        child: BotaGlassIcon(glassKindFor(provider.category.titleEn), size: 34),
      ),
    );
    final String? url = provider.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 56,
        height: 56,
        child: url == null || url.isEmpty
            ? icon
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => icon,
              ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.body,
    this.action,
    this.onAction,
  });

  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: AppTypography.titleMedium.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
            height: 21 / 14,
          ),
        ),
        if (action != null) ...<Widget>[
          const SizedBox(height: 14),
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: AppTypography.labelLarge.copyWith(
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
