import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/provider_api.dart';
import 'settings_parts.dart';

/// "Pin my business here": saves the spot from the owner's phone GPS, so
/// customers nearby find the business and see how far it is. Owners are
/// usually at the shop when they set it up, and phone GPS is good to a few
/// metres outdoors, so no map is needed to place it.
class PinSpotButton extends StatefulWidget {
  const PinSpotButton({
    super.key,
    required this.pinned,
    required this.onPinned,
  });

  final bool pinned;

  /// Called with the new spot; may save it to the server.
  final Future<void> Function(Spot spot) onPinned;

  @override
  State<PinSpotButton> createState() => _PinSpotButtonState();
}

class _PinSpotButtonState extends State<PinSpotButton> {
  bool _busy = false;

  Future<void> _pin() async {
    setState(() => _busy = true);
    try {
      final Spot? spot = await chooseSpot(context);
      if (!mounted || spot == null) return;
      await widget.onPinned(spot);
      HapticFeedback.mediumImpact();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool on = widget.pinned;
    return Semantics(
      button: true,
      child: Material(
        color: on ? AppColors.primarySoft : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _busy ? null : _pin,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? AppColors.surface : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          on ? BotaIcons.checkCircleFill : BotaIcons.mapPinFill,
                          size: 20,
                          color: AppColors.primary,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        on ? 'Your spot is pinned' : 'Pin my business here',
                        style: AppTypography.bodyLarge.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        on
                            ? 'Directions take customers right to it. Tap to change.'
                            : 'Use your phone at the shop, or a Google Maps link.',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where is the business? Two ways, so an owner away from the shop can still
/// set it: the phone's GPS (at the shop), or a Google Maps share link.
/// Returns the spot, or null if they stop.
Future<Spot?> chooseSpot(BuildContext context, {ProviderApi? api}) async {
  final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
  final String? how = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext sheet) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Where is your business?',
              style: AppTypography.titleLarge.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Customers tap Directions and their maps app takes them here.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            SettingsRow(
              icon: BotaIcons.navigationArrowFill,
              title: "I'm at my business now",
              value: 'Use this phone\'s location',
              onTap: () => Navigator.pop(sheet, 'gps'),
            ),
            SettingsRow(
              icon: BotaIcons.mapPinFill,
              title: 'Paste a Google Maps link',
              value: 'Find your shop in Google Maps, tap Share, copy the link',
              divider: false,
              onTap: () => Navigator.pop(sheet, 'link'),
            ),
          ],
        ),
      ),
    ),
  );
  if (how == null || !context.mounted) return null;
  if (how == 'gps') {
    final (Spot? spot, SpotProblem? problem) = await LocationService.instance
        .current(
          context,
          why:
              'Stand at your business and BOTA saves its spot, so customers '
              'get directions right to your door.',
        );
    if (spot == null && problem != null) {
      m.showSnackBar(SnackBar(content: Text(problem.message)));
    }
    return spot;
  }
  return showModalBottomSheet<Spot>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    builder: (_) => _MapsLinkSheet(api: api ?? ProviderApi.instance),
  );
}

class _MapsLinkSheet extends StatefulWidget {
  const _MapsLinkSheet({required this.api});

  final ProviderApi api;

  @override
  State<_MapsLinkSheet> createState() => _MapsLinkSheetState();
}

class _MapsLinkSheetState extends State<_MapsLinkSheet> {
  final TextEditingController _link = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _link.addListener(() {
      if (_error != null) setState(() => _error = null);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    final String text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) _link.text = text;
  }

  Future<void> _use() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ({double lat, double lng}) s = await widget.api.spotFromMapsLink(
        _link.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(Spot(s.lat, s.lng));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Paste your Google Maps link',
          style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'In Google Maps: find your shop, tap Share, then Copy link.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        GroupedFields(
          errorText: _error,
          fields: <GroupedField>[
            GroupedField(
              label: 'Google Maps link',
              controller: _link,
              hint: 'https://maps.app.goo.gl/…',
              keyboardType: TextInputType.url,
              onSubmitted: (_) => _use(),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _paste,
            style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary),
            icon: const Icon(BotaIcons.fileTextFill, size: 16),
            label: const Text('Paste from clipboard'),
          ),
        ),
        const SizedBox(height: 8),
        BotaButton(
          label: 'Use this spot',
          loading: _busy,
          semanticsLabel: 'Checking the link',
          onPressed: _link.text.trim().length < 3 ? null : _use,
        ),
      ],
    ),
  );
}
