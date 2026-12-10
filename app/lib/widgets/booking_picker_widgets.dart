import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/availability_models.dart';

/// Shared building blocks of the date/time picker language (§19.3.3),
/// extracted from the profile's AvailabilitySection so the booking screen
/// renders the exact same day chips, slot chips, and notices.
///
/// A [DayAvailabilityModel] is closed when it has no slots at all; a day
/// with only taken slots is fully booked. Both render as unavailable days,
/// with distinct friendly copy.

/// Single-select horizontal date strip. Today's chip is marked; selected
/// day renders in indigo; days with no bookable slots show a hollow dot.
class BookingDayStrip extends StatelessWidget {
  const BookingDayStrip({
    super.key,
    required this.days,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<DayAvailabilityModel> days;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Amharic weekday initials, Monday-first to match `DateTime.weekday`
  /// (ሰኞ, ማክሰኞ, ረቡዕ, ሐሙስ, ዓርብ, ቅዳሜ, እሑድ).
  static const List<String> _weekdayAm = <String>[
    'ሰ',
    'ማ',
    'ረ',
    'ሐ',
    'ዓ',
    'ቅ',
    'እ',
  ];

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          final DayAvailabilityModel day = days[index];
          final bool selected = index == selectedIndex;
          final String weekday = isAmharic
              ? _weekdayAm[day.date.weekday - 1]
              : <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'][day.date.weekday -
                    1];

          return _DayChip(
            weekday: weekday,
            dayNumber: day.date.day.toString(),
            isToday: day.isToday,
            hasAvailability: day.availableCount > 0,
            selected: selected,
            onTap: () => onSelected(index),
          );
        },
      ),
    );
  }
}

/// One selectable day cell (48px minimum touch target).
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.weekday,
    required this.dayNumber,
    required this.isToday,
    required this.hasAvailability,
    required this.selected,
    required this.onTap,
  });

  final String weekday;
  final String dayNumber;
  final bool isToday;
  final bool hasAvailability;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color containerColor = selected
        ? AppColors.primary
        : AppColors.surface;
    final Color textColor = selected
        ? AppColors.onPrimary
        : AppColors.textPrimary;

    return Material(
      color: containerColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                weekday,
                style: AppTypography.labelSmall.copyWith(color: textColor),
              ),
              const SizedBox(height: 2),
              Text(
                dayNumber,
                style: AppTypography.titleSmall.copyWith(color: textColor),
              ),
              const SizedBox(height: 2),
              // Availability dot: filled when slots remain, hollow otherwise.
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasAvailability
                      ? (selected ? AppColors.onPrimary : AppColors.success)
                      : Colors.transparent,
                  border: hasAvailability
                      ? null
                      : Border.all(
                          color: selected
                              ? AppColors.onPrimary
                              : AppColors.border,
                          width: 1,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Single-select time-slot chip grid. Only available slots are tappable;
/// unavailable ones render disabled with strikethrough copy so the day
/// still reads honestly (§18: emptiness is not an error).
class BookingSlotGrid extends StatelessWidget {
  const BookingSlotGrid({
    super.key,
    required this.slots,
    this.selectedSlotId,
    this.onSlotSelected,
  });

  /// Slots to render. Unavailable slots render disabled, never hidden.
  final List<TimeSlotModel> slots;

  /// Currently selected slot id; null clears the highlight. Omit for
  /// read-only grids (e.g. the provider calendar).
  final String? selectedSlotId;

  /// Invoked with the tapped available slot. Unavailable slots are
  /// disabled and never report. Omit for read-only grids.
  final ValueChanged<TimeSlotModel>? onSlotSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final TimeSlotModel slot in slots)
          _SlotChip(
            slot: slot,
            selected: selectedSlotId != null && selectedSlotId == slot.id,
            onTap: slot.isAvailable
                ? onSlotSelected == null
                      ? null
                      : () => onSlotSelected!(slot)
                : null,
          ),
      ],
    );
  }
}

/// One bookable time chip.
class _SlotChip extends StatelessWidget {
  const _SlotChip({
    required this.slot,
    required this.selected,
    required this.onTap,
  });

  final TimeSlotModel slot;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool enabled = slot.isAvailable;
    final Color background = selected
        ? AppColors.primary
        : enabled
        ? AppColors.surface
        : AppColors.surfaceAlt;
    final Color textColor = selected
        ? AppColors.onPrimary
        : enabled
        ? AppColors.textPrimary
        : AppColors.textPlaceholder;

    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            slot.formattedTime,
            style: AppTypography.labelLarge.copyWith(
              color: textColor,
              decoration: enabled ? null : TextDecoration.lineThrough,
            ),
          ),
        ),
      ),
    );
  }
}

/// Friendly closed / fully-booked banner (§18: fix-oriented, never red —
/// this is availability information, not a failure).
class AvailabilityNotice extends StatelessWidget {
  const AvailabilityNotice({
    super.key,
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
