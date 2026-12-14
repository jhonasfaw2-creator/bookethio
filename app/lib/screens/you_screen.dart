import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../models/customer_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/area_preference.dart';
import '../services/customer_api.dart';
import '../services/effects_preference.dart';
import '../services/favorite_storage.dart';
import '../services/links.dart';
import '../widgets/app_page_route.dart';
import '../widgets/bota_tab_bar.dart' show kBotaTabBarClearance;
import '../widgets/business_card.dart';
import '../widgets/location_selector_bar.dart' show DeliveryArea;
import '../widgets/settings_parts.dart';
import '../widgets/sign_in_prompt.dart';
import 'gift_screens.dart';
import 'help_screen.dart';

/// The You tab, in the settings language of the approved Business tab: the
/// big title, who you are, the business switch (Airbnb's "Switch to
/// hosting" card), what you saved, then plain rows for your account,
/// settings and support. A guest sees the sign-in card where the name
/// would be, and only what works without an account.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.customer,
    this.savedProviders,
    this.upcomingBookingCount = 0,
    this.onEditProfile,
    this.onOpenProvider,
    this.onOpenNotificationSettings,
    this.onOpenBookingHistory,
    this.onOpenBusinessDashboard,
    this.isProvider = false,
    this.onLocaleChanged,
    this.onLogout,
    this.onDeleteAccount,
    this.onChangePhoto,
    this.onSignIn,
  });

  /// Signed-in customer; null when browsing without an account.
  final CustomerModel? customer;

  /// Saved businesses; loaded from the phone's saved list when null.
  final List<ServiceProviderModel>? savedProviders;

  /// Upcoming bookings, said on the bookings row.
  final int upcomingBookingCount;

  final VoidCallback? onEditProfile;
  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final VoidCallback? onOpenNotificationSettings;
  final VoidCallback? onOpenBookingHistory;

  /// Lists a business, or switches to it when [isProvider].
  final VoidCallback? onOpenBusinessDashboard;

  /// Whether this account already runs a business (labels the switch).
  final bool isProvider;
  final ValueChanged<Locale>? onLocaleChanged;
  final VoidCallback? onLogout;

  /// Starts account deletion (Apple App Review 5.1.1(v)).
  final VoidCallback? onDeleteAccount;

  /// Picks and uploads a new profile photo.
  final VoidCallback? onChangePhoto;

  /// Shown to a guest (no [customer]) in place of the name.
  final VoidCallback? onSignIn;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<ServiceProviderModel> _saved = const <ServiceProviderModel>[];
  bool _savedLoading = true;
  String? _savedError;
  DeliveryArea _area = DeliveryArea.all;
  bool _reduceEffects = EffectsPreference.instance.reduced;

  bool get _amharic => Localizations.localeOf(context).languageCode == 'am';

  /// English, or Amharic once it is chosen, so the way back to English is
  /// always readable on this tab.
  String _t(String en, String am) => _amharic ? am : en;

  @override
  void initState() {
    super.initState();
    final List<ServiceProviderModel>? given = widget.savedProviders;
    if (given != null) {
      _saved = given;
      _savedLoading = false;
    } else {
      _loadSaved();
    }
    AreaPreference.instance.load().then((DeliveryArea area) {
      if (mounted) setState(() => _area = area);
    });
  }

  Future<void> _loadSaved() async {
    setState(() {
      _savedLoading = true;
      _savedError = null;
    });
    try {
      final Set<String> ids = await FavoriteStorage.instance.load();
      if (ids.isEmpty) {
        if (mounted) {
          setState(() {
            _saved = const <ServiceProviderModel>[];
            _savedLoading = false;
          });
        }
        return;
      }
      final page = await CustomerApi.instance.listProviders(limit: 50);
      if (!mounted) return;
      setState(() {
        _saved = page.providers.where((p) => ids.contains(p.id)).toList();
        _savedLoading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _savedError = error.message;
          _savedLoading = false;
        });
      }
    }
  }

  /// Un-saving from here takes the card off the rail, with Undo.
  Future<void> _unsave(ServiceProviderModel p) async {
    HapticFeedback.lightImpact();
    final int at = _saved.indexOf(p);
    await FavoriteStorage.instance.toggle(p.id);
    if (!mounted) return;
    setState(() => _saved = List<ServiceProviderModel>.of(_saved)..remove(p));
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: const Text('Removed from saved'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await FavoriteStorage.instance.toggle(p.id);
            if (!mounted) return;
            setState(
              () =>
                  _saved = List<ServiceProviderModel>.of(_saved)
                    ..insert(at.clamp(0, _saved.length), p),
            );
          },
        ),
      ),
    );
  }

  Future<void> _pickLanguage() async {
    final String current = Localizations.localeOf(context).languageCode;
    final String? code = await showChoiceSheet<String>(
      context,
      title: _t('Language', 'ቋንቋ'),
      current: current,
      choices: const <Choice<String>>[
        Choice<String>('en', 'English'),
        Choice<String>('am', 'አማርኛ', subtitle: 'Amharic'),
      ],
    );
    if (code != null && code != current && mounted) {
      widget.onLocaleChanged?.call(Locale(code));
    }
  }

  Future<void> _pickArea() async {
    final DeliveryArea? area = await showChoiceSheet<DeliveryArea>(
      context,
      title: 'Where Home starts',
      current: DeliveryArea.known.firstWhere(
        (DeliveryArea a) => a.id == _area.id,
        orElse: () => _area,
      ),
      choices: <Choice<DeliveryArea>>[
        for (final DeliveryArea a in DeliveryArea.known)
          Choice<DeliveryArea>(a, a.name),
      ],
    );
    if (area == null || !mounted) return;
    await AreaPreference.instance.save(area);
    if (!mounted) return;
    setState(() => _area = area);
  }

  Future<void> _setReduceEffects(bool on) async {
    HapticFeedback.selectionClick();
    setState(() => _reduceEffects = on);
    await EffectsPreference.instance.save(on);
  }

  Future<void> _confirmSignOut() async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(_t('Sign out?', 'ይውጡ?')),
        content: Text(
          _t(
            'Sign back in any time with your phone number.',
            'በስልክ ቁጥርዎ በማንኛውም ጊዜ መልሰው መግባት ይችላሉ።',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('Stay', 'ቆይ')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('Sign out', 'ውጣ')),
          ),
        ],
      ),
    );
    if ((yes ?? false) && mounted) widget.onLogout?.call();
  }

  String get _bookingsValue {
    final int n = widget.upcomingBookingCount;
    if (n == 0) return 'Upcoming and past';
    return '$n coming up';
  }

  String get _areaValue {
    final String city = widget.customer?.city ?? 'Addis Ababa';
    return _area.id == DeliveryArea.all.id
        ? 'All of $city'
        : '${_area.name}, $city';
  }

  @override
  Widget build(BuildContext context) {
    final CustomerModel? user = widget.customer;
    final bool guest = user == null;
    final double bottom =
        MediaQuery.paddingOf(context).bottom + kBotaTabBarClearance;

    final List<Widget> children = <Widget>[
      SettingsTitle(_t('You', 'እርስዎ')),
      const SizedBox(height: 20),
      if (user == null)
        SignInPrompt(
          compact: true,
          title: 'Sign in to book',
          message:
              'Keep every booking in one place. Just your phone number, '
              'no password.',
          onSignIn: widget.onSignIn ?? () {},
        )
      else
        _Identity(
          customer: user,
          onEdit: widget.onEditProfile,
          onChangePhoto: widget.onChangePhoto,
        ),
      const SizedBox(height: 16),
      _BusinessCard(
        isProvider: widget.isProvider,
        amharic: _amharic,
        onTap: widget.onOpenBusinessDashboard,
      ),
      SettingsLabel(_t('Saved', 'የተቀመጡ')),
      const SizedBox(height: 6),
      _SavedRail(
        loading: _savedLoading,
        error: _savedError,
        saved: _saved,
        onRetry: _loadSaved,
        onOpen: widget.onOpenProvider,
        onUnsave: _unsave,
      ),
      if (!guest) ...<Widget>[
        SettingsLabel(_t('Account', 'መለያ')),
        SettingsRow(
          icon: BotaIcons.calendarDotsFill,
          title: _t('Your bookings', 'ቦታ ማስያዣዎች'),
          value: _bookingsValue,
          onTap: widget.onOpenBookingHistory,
        ),
        SettingsRow(
          icon: BotaIcons.giftFill,
          title: 'Gifts',
          value: 'Gifts you sent and got',
          onTap: () => Navigator.of(
            context,
          ).push(AppPageRoute<void>(builder: (_) => const MyGiftsScreen())),
        ),
        SettingsRow(
          icon: BotaIcons.bellFill,
          title: _t('Notifications', 'ማሳወቂያዎች'),
          value: 'Booking updates and reminders',
          onTap: widget.onOpenNotificationSettings,
          divider: false,
        ),
      ],
      SettingsLabel(_t('Settings', 'ቅንብሮች')),
      SettingsRow(
        icon: BotaIcons.translateFill,
        title: _t('Language', 'ቋንቋ'),
        value: _amharic ? 'አማርኛ' : 'English',
        onTap: _pickLanguage,
      ),
      SettingsRow(
        icon: BotaIcons.mapPinFill,
        title: _t('Area', 'አካባቢ'),
        value: _areaValue,
        onTap: _pickArea,
      ),
      SettingsRow(
        icon: BotaIcons.sparkleFill,
        title: _t('Reduce effects', 'ውጤቶችን ቀንስ'),
        value: 'Plain bars instead of glass. Smoother on older phones.',
        onTap: () => _setReduceEffects(!_reduceEffects),
        divider: false,
        trailing: Switch(value: _reduceEffects, onChanged: _setReduceEffects),
      ),
      SettingsLabel(_t('Support', 'ድጋፍ')),
      SettingsRow(
        icon: BotaIcons.questionFill,
        title: _t('Help', 'እገዛ'),
        value: 'Answers and how to reach us',
        onTap: () => Navigator.of(
          context,
        ).push(AppPageRoute<void>(builder: (_) => const HelpScreen())),
      ),
      SettingsRow(
        icon: BotaIcons.shieldCheckFill,
        title: _t('Privacy policy', 'የግላዊነት መመሪያ'),
        onTap: () => openLink(context, legalUri('privacy')),
      ),
      SettingsRow(
        icon: BotaIcons.fileTextFill,
        title: _t('Terms of service', 'የአገልግሎት ውሎች'),
        onTap: () => openLink(context, legalUri('terms')),
        divider: false,
      ),
      if (!guest) ...<Widget>[
        const SizedBox(height: 18),
        SettingsRow(
          icon: BotaIcons.signOutFill,
          title: _t('Sign out', 'ውጣ'),
          onTap: _confirmSignOut,
          divider: widget.onDeleteAccount != null,
        ),
        if (widget.onDeleteAccount != null)
          SettingsRow(
            icon: BotaIcons.trashFill,
            title: _t('Delete account', 'መለያ ሰርዝ'),
            destructive: true,
            onTap: widget.onDeleteAccount,
            divider: false,
          ),
      ],
      const SizedBox(height: 24),
      Center(
        child: Text(
          'BOTA 1.0',
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.textPlaceholder,
          ),
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 16),
          children: <Widget>[
            for (int i = 0; i < children.length; i++)
              i > 10 ? children[i] : RiseIn(index: i, child: children[i]),
          ],
        ),
      ),
    );
  }
}

/// "+251911223344" as "+251 911 223 344".
String formatEthiopianPhone(String phone) {
  final String digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length != 12 || !digits.startsWith('251')) return phone;
  return '+251 ${digits.substring(3, 6)} ${digits.substring(6, 9)} '
      '${digits.substring(9)}';
}

/// The photo, name and number. Tapping the row edits the name; the photo
/// has its own camera badge.
class _Identity extends StatelessWidget {
  const _Identity({required this.customer, this.onEdit, this.onChangePhoto});

  final CustomerModel customer;
  final VoidCallback? onEdit;
  final VoidCallback? onChangePhoto;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      _Avatar(customer: customer, onTap: onChangePhoto),
      const SizedBox(width: 16),
      Expanded(
        child: Semantics(
          button: onEdit != null,
          label: 'Edit your name',
          child: InkWell(
            onTap: onEdit,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          customer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleLarge.copyWith(
                            fontSize: 22,
                            height: 28 / 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatEthiopianPhone(customer.phone),
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onEdit != null)
                    Text(
                      'Edit',
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// 72 px photo, or the first letter on soft violet; a small ink camera
/// badge when it can be changed.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.customer, this.onTap});

  final CustomerModel customer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? url = customer.photoUrl;
    final bool hasPhoto = url != null && url.isNotEmpty;
    final Widget circle = CircleAvatar(
      radius: 36,
      backgroundColor: AppColors.primarySoft,
      backgroundImage: hasPhoto ? NetworkImage(url) : null,
      child: hasPhoto
          ? null
          : Text(
              customer.initial,
              style: AppTypography.titleLarge.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryHover,
              ),
            ),
    );
    if (onTap == null) return circle;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            circle,
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.textPrimary,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2.5),
                ),
                child: const Icon(
                  BotaIcons.camera,
                  size: 13,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one card on the tab: list a business, or switch to yours. Airbnb
/// keeps "Switch to hosting" as a standing card on its profile tab, so the
/// other side of the app is always one tap away.
class _BusinessCard extends StatelessWidget {
  const _BusinessCard({
    required this.isProvider,
    required this.amharic,
    this.onTap,
  });

  final bool isProvider;
  final bool amharic;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String title = isProvider
        ? (amharic ? 'ወደ ቢዝነስዎ ይቀይሩ' : 'Switch to your business')
        : (amharic ? 'ቢዝነስዎን ያስመዝግቡ' : 'List your business');
    final String line = isProvider
        ? 'Today, earnings and your page'
        : 'Take bookings with this same account';
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
            child: Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isProvider
                        ? BotaIcons.arrowsLeftRight
                        : BotaIcons.storefrontFill,
                    size: 24,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: AppTypography.titleMedium.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        line,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  BotaIcons.caretRight,
                  size: 16,
                  color: AppColors.textPlaceholder,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Saved businesses as the same cards Home uses; a quiet line when none.
class _SavedRail extends StatelessWidget {
  const _SavedRail({
    required this.loading,
    required this.error,
    required this.saved,
    required this.onRetry,
    required this.onUnsave,
    this.onOpen,
  });

  final bool loading;
  final String? error;
  final List<ServiceProviderModel> saved;
  final VoidCallback onRetry;
  final ValueChanged<ServiceProviderModel>? onOpen;
  final ValueChanged<ServiceProviderModel> onUnsave;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const SizedBox(
        height: 64,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (error != null) {
      return SettingsRow(
        icon: BotaIcons.warningCircle,
        title: "Couldn't load your saved places",
        value: 'Tap to try again',
        onTap: onRetry,
        divider: false,
      );
    }
    if (saved.isEmpty) {
      return const SettingsRow(
        icon: BotaIcons.heartFill,
        title: 'Nothing saved yet',
        value: 'Tap the heart on a business to keep it here.',
        divider: false,
      );
    }
    return SizedBox(
      height: 140 + 64 * MediaQuery.textScalerOf(context).scale(1),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: saved.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (BuildContext context, int i) => BusinessCard(
          provider: saved[i],
          saved: true,
          onToggleSave: () => onUnsave(saved[i]),
          onTap: () => onOpen?.call(saved[i]),
        ),
      ),
    );
  }
}
