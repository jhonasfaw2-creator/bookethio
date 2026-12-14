import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/availability_models.dart';
import 'booking_picker_widgets.dart';
import 'shimmer_skeleton.dart';
import '../design_system/bota_icons.dart';

/// Availability section for the provider profile (§19.3.3).
///
/// A horizontal day strip (today first) over a slot-chip grid for the
/// selected day — the shared [BookingDayStrip]/[BookingSlotGrid] language
/// also used by the booking screen. Closed days render a friendly banner
/// instead of chips; fully-booked days explain themselves the same way.
/// Selection is lifted: the section reports picks via [onSlotSelected] and
/// renders its highlight from the parent's [selectedSlotId].
class AvailabilitySection extends StatefulWidget {
  const AvailabilitySection({
    super.key,
    required this.availability,
    required this.onSlotSelected,
    this.selectedSlotId,
  });

  /// Cross-day availability to render.
  final ProviderAvailabilityModel availability;

  /// Currently selected slot id (owned by the screen so the sticky CTA can
  /// name the pick). Null clears the highlight.
  final String? selectedSlotId;

  /// Invoked with the tapped available slot; unavailable slots are
  /// disabled and never report.
  final ValueChanged<TimeSlotModel> onSlotSelected;

  @override
  State<AvailabilitySection> createState() => _AvailabilitySectionState();
}

class _AvailabilitySectionState extends State<AvailabilitySection> {
  /// Index into [ProviderAvailabilityModel.days]; defaults to today when
  /// present, else the first day.
  late int _dayIndex = _initialDayIndex();

  int _initialDayIndex() {
    for (int i = 0; i < widget.availability.days.length; i++) {
      if (widget.availability.days[i].isToday) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final ProviderAvailabilityModel availability = widget.availability;
    if (availability.days.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          isAmharic
              ? 'በሚቀጥሉት ሁለት ሳምንታት ክፍት ሰዓት የለም።'
              : 'No open times in the next two weeks.',
          style: AppTypography.bodyMedium,
        ),
      );
    }
    final DayAvailabilityModel day =
        availability.days[_dayIndex.clamp(0, availability.days.length - 1)];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  isAmharic ? 'ክፍት ሰዓታት' : 'Availability',
                  style: AppTypography.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (availability.hasSlotsToday)
                _AvailableTodayPill(
                  label: isAmharic ? 'ዛሬ ክፍት ነው' : 'Available today',
                ),
            ],
          ),
          const SizedBox(height: 12),
          BookingDayStrip(
            days: availability.days,
            selectedIndex: _dayIndex,
            onSelected: (int index) => setState(() => _dayIndex = index),
          ),
          const SizedBox(height: 12),
          if (day.isClosed)
            AvailabilityNotice(
              icon: BotaIcons.calendarXFill,
              message: isAmharic
                  ? 'በዚህ ቀን አይከፍትም።'
                  : 'Closed on this day — try another date.',
            )
          else if (day.availableCount == 0)
            AvailabilityNotice(
              icon: BotaIcons.checkCircleFill,
              message: isAmharic
                  ? 'ሁሉም ሰዓቶች ተይዘዋል።'
                  : 'Fully booked — every slot is taken.',
            )
          else ...<Widget>[
            Text(
              isAmharic ? 'ሰዓት ይምረጡ' : 'Pick a time',
              style: AppTypography.labelMedium,
            ),
            const SizedBox(height: 8),
            BookingSlotGrid(
              slots: day.sortedSlots,
              selectedSlotId: widget.selectedSlotId,
              onSlotSelected: widget.onSlotSelected,
            ),
          ],
        ],
      ),
    );
  }
}

/// Small success-tinted pill next to the section title (§19.3.3).
class _AvailableTodayPill extends StatelessWidget {
  const _AvailableTodayPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.onSuccessSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton replica of [AvailabilitySection] for the loading state —
/// mirrors title pill, day strip, and two chip rows so layout doesn't jump.
class AvailabilitySectionSkeleton extends StatelessWidget {
  const AvailabilitySectionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              ShimmerSkeleton.line(width: 140, height: 20),
              ShimmerSkeleton.block(width: 110, height: 24),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, _) =>
                  ShimmerSkeleton.block(width: 48, height: 64),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ShimmerSkeleton.block(width: 90, height: 40),
              ShimmerSkeleton.block(width: 90, height: 40),
              ShimmerSkeleton.block(width: 90, height: 40),
              ShimmerSkeleton.block(width: 90, height: 40),
            ],
          ),
        ],
      ),
    );
  }
}
