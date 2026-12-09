import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';
import '../widgets/provider_widgets.dart';
import '../widgets/section_empty_widget.dart';

/// The business's calendar: a strip of the next days and the real bookings
/// on the chosen one. Everything shown comes from [days], which the shell
/// builds from the server's booking list — nothing here is invented.
class ProviderCalendarScreen extends StatelessWidget {
  const ProviderCalendarScreen({
    super.key,
    required this.days,
    required this.selectedIndex,
    required this.onSelectDay,
    required this.onOpenAppointment,
    required this.onManageHours,
  });

  final List<ProviderDayScheduleModel> days;
  final int selectedIndex;
  final ValueChanged<int> onSelectDay;
  final ValueChanged<ProviderAppointmentModel> onOpenAppointment;

  /// Opens the opening-hours editor (the same one as on the Business tab).
  final VoidCallback onManageHours;

  @override
  Widget build(BuildContext context) {
    final int index = days.isEmpty
        ? 0
        : selectedIndex.clamp(0, days.length - 1);
    final ProviderDayScheduleModel? day = days.isEmpty ? null : days[index];
    final List<ProviderAppointmentModel> appointments =
        day?.sortedAppointments ?? const <ProviderAppointmentModel>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Calendar', style: AppTypography.titleLarge),
        actions: <Widget>[
          TextButton.icon(
            onPressed: onManageHours,
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: const Text('Opening hours'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _DayStrip(days: days, selected: index, onSelect: onSelectDay),
          if (day != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      day.longLabel,
                      style: AppTypography.titleMedium,
                    ),
                  ),
                  Text(
                    '${appointments.length} '
                    '${appointments.length == 1 ? 'booking' : 'bookings'}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: appointments.isEmpty
                ? const Center(
                    child: SectionEmptyWidget(
                      icon: Icons.event_available_outlined,
                      title: 'No bookings this day',
                      message: 'New bookings show up here as customers book.',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: appointments.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int i) =>
                        ProviderAppointmentTile(
                          appointment: appointments[i],
                          onTap: () => onOpenAppointment(appointments[i]),
                        ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.days,
    required this.selected,
    required this.onSelect,
  });

  final List<ProviderDayScheduleModel> days;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final ProviderDayScheduleModel day = days[i];
          final bool isSelected = i == selected;
          final Color fg = isSelected ? Colors.white : AppColors.textPrimary;
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(i),
            child: Container(
              width: 52,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    day.weekdayShort,
                    style: AppTypography.labelSmall.copyWith(color: fg),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    day.dayNumber,
                    style: AppTypography.titleMedium.copyWith(color: fg),
                  ),
                  const SizedBox(height: 2),
                  // A dot under days that have bookings.
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: day.count == 0
                          ? Colors.transparent
                          : (isSelected ? Colors.white : AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
