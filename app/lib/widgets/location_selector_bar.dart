import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';

/// A selectable area/neighborhood, e.g. "Bole".
@immutable
class DeliveryArea {
  const DeliveryArea({required this.id, required this.name});

  final String id;
  final String name;

  /// The whole city: no location filter, so every business shows.
  static const DeliveryArea all = DeliveryArea(id: 'all', name: 'All areas');

  /// Every area the app offers, the whole city first.
  static const List<DeliveryArea> known = <DeliveryArea>[
    all,
    DeliveryArea(id: 'bole', name: 'Bole'),
    DeliveryArea(id: 'kazanchis', name: 'Kazanchis'),
    DeliveryArea(id: 'piassa', name: 'Piassa'),
    DeliveryArea(id: 'megenagna', name: 'Megenagna'),
    DeliveryArea(id: 'sarbet', name: 'Sarbet'),
    DeliveryArea(id: 'gerji', name: 'Gerji'),
  ];

  /// The known area with [id], or the whole city.
  static DeliveryArea byId(String? id) =>
      known.firstWhere((a) => a.id == id, orElse: () => all);

  /// The `location` filter to send, or null for the whole city.
  String? get queryValue => id == all.id ? null : name;
}

/// Horizontal bar showing the active search/delivery area with a pin icon —
/// "📍 Bole, Addis Ababa". Tapping opens a bottom sheet to switch areas
/// (§15: grabber, title + close, list rows, selected-row check).
class LocationSelectorBar extends StatelessWidget {
  const LocationSelectorBar({
    super.key,
    required this.areaName,
    this.cityName = 'Addis Ababa',
    required this.onAreaChanged,
    this.areas = DeliveryArea.known,
  });

  /// Currently selected area display name.
  final String areaName;

  /// City shown after the area: "Area, City".
  final String cityName;

  /// Called with the [DeliveryArea] the user picked in the sheet.
  final ValueChanged<DeliveryArea> onAreaChanged;

  /// Areas offered in the switching sheet. Static sample data here —
  /// replace with a repository feed without changing this widget's API.
  final List<DeliveryArea> areas;

  Future<void> _openAreaSheet(BuildContext context) async {
    final DeliveryArea? selected = await showAreaSheet(
      context,
      areaName: areaName,
      areas: areas,
    );
    if (selected != null) {
      onAreaChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openAreaSheet(context),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                BotaIcons.mapPinFill,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  cityName.isEmpty ? areaName : '$areaName, $cityName',
                  style: AppTypography.labelLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                BotaIcons.caretDown,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Choose area" sheet. Returns the picked area, or null if closed.
Future<DeliveryArea?> showAreaSheet(
  BuildContext context, {
  required String areaName,
  List<DeliveryArea> areas = DeliveryArea.known,
}) {
  return showModalBottomSheet<DeliveryArea>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext sheetContext) {
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Title row: title + close button (§15.2).
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Choose area',
                        style: AppTypography.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(BotaIcons.x, size: 24),
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: <Widget>[
                    for (final DeliveryArea area in areas)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        leading: const Icon(
                          BotaIcons.mapPinFill,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: Text(area.name, style: AppTypography.bodyLarge),
                        trailing: area.name == areaName
                            ? const Icon(
                                BotaIcons.check,
                                size: 20,
                                color: AppColors.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(sheetContext, area),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
