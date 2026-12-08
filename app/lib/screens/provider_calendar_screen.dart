import 'package:flutter/material.dart';
import 'package:ethio_booking/design_system/app_colors.dart';

// -----------------------------------------------------------------------------
// STATUS COLOR PALETTE
// -----------------------------------------------------------------------------
class CalendarStatusColors {
  static const Color availableBg = Color(0xFFF0FDF4);
  static const Color availableBorder = Color(0xFF86EFAC);
  static const Color availableText = Color(0xFF166534);

  static const Color bookedBg = Color(0xFFEEF2FF);
  static const Color bookedBorder = Color(0xFF818CF8);
  static const Color bookedText = Color(0xFF3730A3);

  static const Color breakBg = Color(0xFFFFFBEB);
  static const Color breakBorder = Color(0xFFFDE68A);
  static const Color breakText = Color(0xFF92400E);

  static const Color blockedBg = Color(0xFFFEF2F2);
  static const Color blockedBorder = Color(0xFFFECACA);
  static const Color blockedText = Color(0xFF991B1B);
}

// -----------------------------------------------------------------------------
// DATA MODELS
// -----------------------------------------------------------------------------
enum CalendarViewMode { day, week }

enum SlotType { available, booked, breakTime, blocked }

class CalendarAppointment {
  final String id;
  final String customerName;
  final String customerPhone;
  final String serviceName;
  final int startHour;
  final int startMinute;
  final int durationMinutes;
  final String priceETB;
  final SlotType type;
  final String? note;

  CalendarAppointment({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.serviceName,
    required this.startHour,
    required this.startMinute,
    required this.durationMinutes,
    required this.priceETB,
    this.type = SlotType.booked,
    this.note,
  });

  String get timeFormatted {
    final startStr = _formatTime(startHour, startMinute);
    final endMinuteTotal = startHour * 60 + startMinute + durationMinutes;
    final endHour = endMinuteTotal ~/ 60;
    final endMin = endMinuteTotal % 60;
    final endStr = _formatTime(endHour, endMin);
    return "$startStr - $endStr";
  }

  static String _formatTime(int hour, int minute) {
    final period = hour >= 12 ? "PM" : "AM";
    final h = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    final m = minute.toString().padLeft(2, '0');
    return "$h:$m $period";
  }
}

// -----------------------------------------------------------------------------
// PROVIDER CALENDAR SCREEN
// -----------------------------------------------------------------------------
class ProviderCalendarScreen extends StatefulWidget {
  final List<dynamic>? days;
  final int? selectedIndex;
  final ValueChanged<int>? onSelectDay;
  final Function? onOpenAppointment;
  final VoidCallback? onNewBooking;

  const ProviderCalendarScreen({
    super.key,
    this.days,
    this.selectedIndex,
    this.onSelectDay,
    this.onOpenAppointment,
    this.onNewBooking,
  });

  @override
  State<ProviderCalendarScreen> createState() => _ProviderCalendarScreenState();
}

class _ProviderCalendarScreenState extends State<ProviderCalendarScreen> {
  DateTime _selectedDate = DateTime.now();
  CalendarViewMode _viewMode = CalendarViewMode.day;
  bool _isDayOff = false;

  final int _workStartHour = 8;
  final int _workEndHour = 20;

  final List<CalendarAppointment> _appointments = [
    CalendarAppointment(
      id: "BK-201",
      customerName: "Abebech Tadesse",
      customerPhone: "+251 91 100 2233",
      serviceName: "Full Hair Spa & Braids",
      startHour: 9,
      startMinute: 0,
      durationMinutes: 90,
      priceETB: "1,400 ETB",
      type: SlotType.booked,
    ),
    CalendarAppointment(
      id: "BRK-01",
      customerName: "Scheduled Break",
      customerPhone: "-",
      serviceName: "Lunch & Staff Break",
      startHour: 13,
      startMinute: 0,
      durationMinutes: 60,
      priceETB: "-",
      type: SlotType.breakTime,
    ),
    CalendarAppointment(
      id: "BK-202",
      customerName: "Yohannes Bekele",
      customerPhone: "+251 92 444 5566",
      serviceName: "Executive Beard & Haircut",
      startHour: 15,
      startMinute: 30,
      durationMinutes: 45,
      priceETB: "550 ETB",
      type: SlotType.booked,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildDateSelectorStrip(),
          _buildScheduleSummaryBar(),
          Expanded(
            child: _isDayOff
                ? _buildDayOffState()
                : (_viewMode == CalendarViewMode.day
                    ? _buildDayTimelineView()
                    : _buildWeekOverviewGrid()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.onNewBooking ?? () => _showManualBookingModal(context),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text(
          "New Booking",
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Schedule & Availability",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF111827),
            ),
          ),
          Text(
            "${_getMonthName(_selectedDate.month)} ${_selectedDate.year}",
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              _buildViewModeTab("Day", CalendarViewMode.day),
              _buildViewModeTab("Week", CalendarViewMode.week),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.tune_rounded, color: Color(0xFF111827)),
          tooltip: "Manage Working Hours",
          onPressed: () => _showManageHoursSheet(context),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildViewModeTab(String label, CalendarViewMode mode) {
    final isSelected = _viewMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _viewMode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF6B7280),
          ),
        ),
      ),
    );
  }

  Widget _buildDateSelectorStrip() {
    final startOfWeek = _selectedDate.subtract(Duration(days: _selectedDate.weekday - 1));

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Previous day',
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _selectedDate = _selectedDate.subtract(const Duration(days: 1));
                  });
                },
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() => _selectedDate = DateTime.now());
                },
                icon: const Icon(Icons.today_rounded, size: 16, color: AppColors.primary),
                label: const Text(
                  "Jump to Today",
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _selectedDate = _selectedDate.add(const Duration(days: 1));
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (index) {
              final date = startOfWeek.add(Duration(days: index));
              final isSelected = widget.selectedIndex != null
                  ? widget.selectedIndex == index
                  : (date.year == _selectedDate.year &&
                      date.month == _selectedDate.month &&
                      date.day == _selectedDate.day);

              return InkWell(
                onTap: () {
                  setState(() => _selectedDate = date);
                  if (widget.onSelectDay != null) {
                    widget.onSelectDay!(index);
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 44,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _getShortDayName(date.weekday),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : const Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${date.day}",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : const Color(0xFF111827),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleSummaryBar() {
    final bookedCount = _appointments.where((a) => a.type == SlotType.booked).length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFFF8FAFC),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF6B7280)),
              const SizedBox(width: 6),
              Text(
                "Hours: ${_formatHour(_workStartHour)} - ${_formatHour(_workEndHour)}",
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF111827),
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              "$bookedCount Booked Slots",
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayTimelineView() {
    final totalHours = _workEndHour - _workStartHour;

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: totalHours,
      itemBuilder: (context, index) {
        final currentHour = _workStartHour + index;
        final matches = _appointments.where((app) => app.startHour == currentHour).toList();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 60,
                child: Text(
                  _formatHour(currentHour),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              Expanded(
                child: matches.isNotEmpty
                    ? Column(
                        children: matches.map((item) => _buildAppointmentTimelineCard(item)).toList(),
                      )
                    : _buildAvailableSlotTile(currentHour),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAppointmentTimelineCard(CalendarAppointment item) {
    Color bg;
    Color border;
    Color text;
    IconData icon;

    switch (item.type) {
      case SlotType.booked:
        bg = CalendarStatusColors.bookedBg;
        border = CalendarStatusColors.bookedBorder;
        text = CalendarStatusColors.bookedText;
        icon = Icons.person_rounded;
        break;
      case SlotType.breakTime:
        bg = CalendarStatusColors.breakBg;
        border = CalendarStatusColors.breakBorder;
        text = CalendarStatusColors.breakText;
        icon = Icons.free_breakfast_rounded;
        break;
      case SlotType.blocked:
        bg = CalendarStatusColors.blockedBg;
        border = CalendarStatusColors.blockedBorder;
        text = CalendarStatusColors.blockedText;
        icon = Icons.block_rounded;
        break;
      default:
        bg = CalendarStatusColors.availableBg;
        border = CalendarStatusColors.availableBorder;
        text = CalendarStatusColors.availableText;
        icon = Icons.event_available_rounded;
    }

    return InkWell(
      onTap: () {
        if (widget.onOpenAppointment != null) {
          (widget.onOpenAppointment!)(item);
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: text),
                    const SizedBox(width: 6),
                    Text(
                      item.customerName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: text,
                      ),
                    ),
                  ],
                ),
                Text(
                  item.priceETB,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item.serviceName,
                  style: TextStyle(fontSize: 12, color: text.withValues(alpha: 0.8)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.timeFormatted,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: text),
                  ),
                )
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvailableSlotTile(int hour) {
    return InkWell(
      onTap: widget.onNewBooking ?? () => _showManualBookingModal(context, prefilledHour: hour),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: CalendarStatusColors.availableBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CalendarStatusColors.availableBorder),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.add_circle_outline_rounded, size: 16, color: CalendarStatusColors.availableText),
                SizedBox(width: 6),
                Text(
                  "Available Time Slot",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CalendarStatusColors.availableText,
                  ),
                ),
              ],
            ),
            Text(
              "Tap to book",
              style: TextStyle(fontSize: 11, color: CalendarStatusColors.availableText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekOverviewGrid() {
    final dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: List.generate(7, (index) {
        final isToday = index == 2;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: isToday ? AppColors.primary : const Color(0xFFE2E8F0)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dayNames[index],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isToday ? AppColors.primary : const Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    index == 6 ? "Day Off" : "08:00 AM - 08:00 PM",
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: index == 6 ? CalendarStatusColors.blockedBg : AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  index == 6 ? "Closed" : "${(index * 2) + 1} Bookings",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: index == 6 ? CalendarStatusColors.blockedText : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildDayOffState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: CalendarStatusColors.blockedBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.event_busy_rounded, size: 48, color: CalendarStatusColors.blockedText),
          ),
          const SizedBox(height: 16),
          const Text(
            "Marked as Day Off",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
          ),
          const SizedBox(height: 6),
          const Text(
            "Customers cannot make online bookings for this date.",
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => setState(() => _isDayOff = false),
            child: const Text("Re-open Availability"),
          ),
        ],
      ),
    );
  }

  void _showManualBookingModal(BuildContext context, {int? prefilledHour}) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final serviceController = TextEditingController(text: "Haircut & Styling");

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Add Walk-in / Manual Booking",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: "Customer Name",
                  hintText: "e.g., Almaz Tesfaye",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: "Customer Phone",
                  hintText: "+251 9...",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: serviceController,
                decoration: const InputDecoration(
                  labelText: "Service Selected",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    if (nameController.text.isNotEmpty) {
                      setState(() {
                        _appointments.add(
                          CalendarAppointment(
                            id: "MAN-${DateTime.now().millisecondsSinceEpoch}",
                            customerName: nameController.text,
                            customerPhone: phoneController.text,
                            serviceName: serviceController.text,
                            startHour: prefilledHour ?? 11,
                            startMinute: 0,
                            durationMinutes: 45,
                            priceETB: "400 ETB",
                            type: SlotType.booked,
                          ),
                        );
                      });
                      Navigator.pop(context);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text("Save Booking", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        );
      },
    );
  }

  void _showManageHoursSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Manage Availability & Hours",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    title: const Text("Mark Selected Date as Day Off"),
                    subtitle: const Text("Block all bookings for this day"),
                    value: _isDayOff,
                    activeThumbColor: AppColors.primary,
                    onChanged: (val) {
                      setModalState(() => _isDayOff = val);
                      setState(() => _isDayOff = val);
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded, color: AppColors.primary),
                    title: const Text("Working Hours"),
                    subtitle: Text("${_formatHour(_workStartHour)} - ${_formatHour(_workEndHour)}"),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {},
                  ),
                  ListTile(
                    leading: const Icon(Icons.free_breakfast_rounded, color: CalendarStatusColors.breakText),
                    title: const Text("Daily Lunch / Break Slot"),
                    subtitle: const Text("01:00 PM - 02:00 PM"),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {},
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatHour(int hour) {
    final period = hour >= 12 ? "PM" : "AM";
    final h = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    return "${h.toString().padLeft(2, '0')}:00 $period";
  }

  String _getMonthName(int month) {
    const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    return months[month - 1];
  }

  String _getShortDayName(int weekday) {
    const days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
    return days[weekday - 1];
  }
}