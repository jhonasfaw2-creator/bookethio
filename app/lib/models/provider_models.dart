import '../services/media_url.dart';
import 'json_utils.dart';

import 'package:flutter/material.dart';

import 'category_model.dart';
import '../design_system/bota_icons.dart';

/// Lifecycle of a customer appointment as seen by the business.
///
/// Deliberately richer than the customer-side `BookingStatus`: a provider has
/// to confirm, serve, and settle appointments, so "pending" and "no-show" are
/// first-class states rather than collapsed into a single bucket.
enum ProviderAppointmentStatus {
  /// Booked by a customer, awaiting the provider's confirmation.
  pending,

  /// Accepted and on the books.
  confirmed,

  /// Customer is being served right now.
  inProgress,

  /// Service delivered; revenue realised.
  completed,

  /// Cancelled by either side before the appointment.
  cancelled,

  /// Customer never arrived.
  noShow,

  /// The provider said no to the request.
  declined,

  /// Nobody answered the request in time.
  expired;

  /// Short label for pills, chips, and list rows.
  String get label => switch (this) {
    ProviderAppointmentStatus.pending => 'Pending',
    ProviderAppointmentStatus.confirmed => 'Confirmed',
    ProviderAppointmentStatus.inProgress => 'In progress',
    ProviderAppointmentStatus.completed => 'Completed',
    ProviderAppointmentStatus.cancelled => 'Cancelled',
    ProviderAppointmentStatus.noShow => 'No-show',
    ProviderAppointmentStatus.declined => 'Declined',
    ProviderAppointmentStatus.expired => 'Expired',
  };

  /// Whether the appointment still occupies a slot on the schedule.
  bool get isActive =>
      this == ProviderAppointmentStatus.pending ||
      this == ProviderAppointmentStatus.confirmed ||
      this == ProviderAppointmentStatus.inProgress;

  /// Whether the appointment's price counts toward estimated revenue.
  /// Cancellations and no-shows are excluded — money that never arrives.
  bool get countsTowardRevenue =>
      this != ProviderAppointmentStatus.cancelled &&
      this != ProviderAppointmentStatus.noShow &&
      this != ProviderAppointmentStatus.declined &&
      this != ProviderAppointmentStatus.expired;

  /// Whether the provider still has a decision to make (accept / decline).
  bool get needsAction => this == ProviderAppointmentStatus.pending;

  /// Wire-format value the API expects / returns.
  String get apiValue => switch (this) {
    ProviderAppointmentStatus.pending => 'PENDING',
    ProviderAppointmentStatus.confirmed => 'CONFIRMED',
    ProviderAppointmentStatus.inProgress => 'IN_PROGRESS',
    ProviderAppointmentStatus.completed => 'COMPLETED',
    ProviderAppointmentStatus.cancelled => 'CANCELLED',
    ProviderAppointmentStatus.noShow => 'NO_SHOW',
    ProviderAppointmentStatus.declined => 'DECLINED',
    ProviderAppointmentStatus.expired => 'EXPIRED',
  };

  /// Parse from the API. Unknown values fall back to `pending`.
  static ProviderAppointmentStatus fromApi(String value) => switch (value) {
    'CONFIRMED' => ProviderAppointmentStatus.confirmed,
    'IN_PROGRESS' => ProviderAppointmentStatus.inProgress,
    'COMPLETED' => ProviderAppointmentStatus.completed,
    'CANCELLED' => ProviderAppointmentStatus.cancelled,
    'NO_SHOW' => ProviderAppointmentStatus.noShow,
    'DECLINED' => ProviderAppointmentStatus.declined,
    'EXPIRED' => ProviderAppointmentStatus.expired,
    _ => ProviderAppointmentStatus.pending,
  };
}

/// The business identity the provider operates the dashboard under.
///
/// Intentionally separate from the customer-facing `ServiceProviderModel`:
/// the dashboard needs verification state, opening hours, and an availability
/// switch, but not ratings-on-a-card, distance, or a "next slot" teaser.
@immutable
final class ProviderBusinessModel {
  const ProviderBusinessModel({
    required this.id,
    required this.name,
    required this.category,
    required this.area,
    required this.isVerified,
    required this.rating,
    required this.reviewCount,
    required this.openTime,
    required this.closeTime,
    this.coverImageUrl,
    this.isAcceptingBookings = true,
    this.instantBooking = false,
    this.capacity = 1,
    this.phone,
    this.address,
    this.description,
    this.cancellationPolicy,
    this.gallery = const <String>[],
    this.deposit = const DepositSetting.percent(10),
    this.cancelWindowHours = 24,
    this.shareUrl,
    this.pinned = false,
    this.loyaltyEvery,
    this.loyaltyReward,
    this.comeBackWeeks,
    this.homeFeeETB = 0,
  });

  /// Travel fee added to a home visit.
  final double homeFeeETB;

  /// Loyalty card: every [loyaltyEvery] completed visits earns [loyaltyReward].
  final int? loyaltyEvery;
  final String? loyaltyReward;

  /// Come-back reminders after this many weeks; null when off.
  final int? comeBackWeeks;

  final String id;

  /// Whether the business has saved its spot (from the owner's phone), so
  /// it shows up in "Near me" with a distance.
  final bool pinned;

  /// Business name — may be Amharic or Latin; rendered via font fallback.
  final String name;

  /// Primary bookable category.
  final CategoryModel category;

  /// Short area label, e.g. "Bole".
  final String area;

  /// Whether the business passed platform verification.
  final bool isVerified;

  /// Average rating 0–5 in 0.1 steps.
  final double rating;

  /// Total review count.
  final int reviewCount;

  /// Weekday opening hour on the 24h clock (e.g. 8 for 8:00 AM).
  final int openTime;

  /// Weekday closing hour on the 24h clock (e.g. 20 for 8:00 PM).
  final int closeTime;

  /// Cover photo URL; null renders the branded initial avatar.
  final String? coverImageUrl;

  /// Master availability switch — when false the business is paused and takes
  /// no new bookings.
  final bool isAcceptingBookings;
  final bool instantBooking;

  /// How many customers the business serves at the same time (chairs).
  final int capacity;

  /// Contact phone in display form.
  final String? phone;

  /// Street address beyond the short [area] label.
  final String? address;

  /// Free-text business description shown to customers; null when unset.
  final String? description;

  /// The business's own rules on cancelling and lateness; null when unset.
  final String? cancellationPolicy;

  /// Gallery photos, as full addresses (up to 8).
  final List<String> gallery;

  /// What customers pay upfront to book (BOTA decision 24).
  final DepositSetting deposit;

  /// A customer who cancels later than this many hours before the start
  /// doesn't get the deposit back.
  final int cancelWindowHours;

  /// The link customers book from, also shown as a QR code. Null until the
  /// server has a public address.
  final String? shareUrl;

  /// Verification copy for the header chip.
  String get verificationLabel =>
      isVerified ? 'Verified business' : 'Verification pending';

  /// First grapheme of the business name for the initial-based avatar.
  String get initial => name.characters.first.toUpperCase();

  /// "4.8" style rating copy.
  String get formattedRating => rating.toStringAsFixed(1);

  /// Whether "now" falls inside the weekday opening hours.
  bool get isOpenNow {
    final int hour = DateTime.now().hour;
    return hour >= openTime && hour < closeTime;
  }

  /// "Open · Closes 8:00 PM" / "Closed · Opens 8:00 AM".
  String get formattedHours {
    final String opens = _formatHour(openTime);
    final String closes = _formatHour(closeTime);
    return isOpenNow ? 'Open · Closes $closes' : 'Closed · Opens $opens';
  }

  /// "8:00 AM – 8:00 PM" summary for detail rows.
  String get formattedHourRange =>
      '${_formatHour(openTime)} – ${_formatHour(closeTime)}';

  static String _formatHour(int hour) {
    final int display = hour % 12 == 0 ? 12 : hour % 12;
    return '$display:00 ${hour < 12 ? 'AM' : 'PM'}';
  }

  /// Builds from the API response.
  /// `openTime`/`closeTime` come as 24h ints. `ratingAvg`/`ratingCount`
  /// map to [rating]/[reviewCount]. Category is resolved from the DB's
  /// Category row — we wrap it in a UI-friendly [CategoryModel].
  factory ProviderBusinessModel.fromApi(Map<String, dynamic> json) {
    return ProviderBusinessModel(
      id: json['id'] as String,
      name: json['businessName'] as String,
      category: CategoryModel(
        id: json['categoryId'] as String,
        titleEn: json['categoryName'] as String? ?? 'Business',
        titleAm: json['categoryNameAm'] as String? ?? '',
        icon: BotaIcons.storefrontFill,
      ),
      area: json['location'] as String? ?? '',
      isVerified: (json['status'] as String? ?? 'PENDING') == 'APPROVED',
      rating: parseDouble(json['ratingAvg']),
      reviewCount: parseInt(json['ratingCount']),
      openTime: parseInt(json['openTime'], fallback: 8),
      closeTime: parseInt(json['closeTime'], fallback: 20),
      coverImageUrl: mediaUrl(json['coverUrl'] as String?),
      isAcceptingBookings: json['acceptingBookings'] as bool? ?? true,
      instantBooking: json['instantBooking'] as bool? ?? false,
      capacity: (json['capacity'] as num?)?.toInt() ?? 1,
      phone: json['phone'] as String?,
      address: json['location'] as String?,
      description: json['description'] as String?,
      cancellationPolicy: json['cancellationPolicy'] as String?,
      gallery: galleryFrom(json['gallery']),
      deposit: json['deposit'] is Map<String, dynamic>
          ? DepositSetting.fromApi(json['deposit'] as Map<String, dynamic>)
          : const DepositSetting.percent(10),
      cancelWindowHours: parseInt(json['cancelWindowHours'], fallback: 24),
      shareUrl: json['shareUrl'] as String?,
      pinned: json['coords'] is Map<String, dynamic>,
      loyaltyEvery:
          ((json['loyalty'] as Map<String, dynamic>?)?['every'] as num?)
              ?.toInt(),
      loyaltyReward:
          (json['loyalty'] as Map<String, dynamic>?)?['reward'] as String?,
      comeBackWeeks: (json['comeBackWeeks'] as num?)?.toInt(),
      homeFeeETB: (json['homeFeeETB'] as num?)?.toDouble() ?? 0,
    );
  }

  ProviderBusinessModel copyWith({
    String? id,
    String? name,
    CategoryModel? category,
    String? area,
    bool? isVerified,
    double? rating,
    int? reviewCount,
    int? openTime,
    int? closeTime,
    String? coverImageUrl,
    bool? isAcceptingBookings,
    bool? instantBooking,
    int? capacity,
    String? phone,
    String? address,
    String? description,
    String? cancellationPolicy,
    DepositSetting? deposit,
    int? cancelWindowHours,
    bool? pinned,
  }) {
    return ProviderBusinessModel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      area: area ?? this.area,
      isVerified: isVerified ?? this.isVerified,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      isAcceptingBookings: isAcceptingBookings ?? this.isAcceptingBookings,
      instantBooking: instantBooking ?? this.instantBooking,
      capacity: capacity ?? this.capacity,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      description: description ?? this.description,
      cancellationPolicy: cancellationPolicy ?? this.cancellationPolicy,
      gallery: gallery,
      deposit: deposit ?? this.deposit,
      cancelWindowHours: cancelWindowHours ?? this.cancelWindowHours,
      shareUrl: shareUrl,
      pinned: pinned ?? this.pinned,
      loyaltyEvery: loyaltyEvery,
      loyaltyReward: loyaltyReward,
      comeBackWeeks: comeBackWeeks,
      homeFeeETB: homeFeeETB,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderBusinessModel &&
          other.id == id &&
          other.name == name &&
          other.category == category &&
          other.area == area &&
          other.isVerified == isVerified &&
          other.rating == rating &&
          other.reviewCount == reviewCount &&
          other.openTime == openTime &&
          other.closeTime == closeTime &&
          other.coverImageUrl == coverImageUrl &&
          other.isAcceptingBookings == isAcceptingBookings &&
          other.instantBooking == instantBooking &&
          other.capacity == capacity &&
          other.phone == phone &&
          other.address == address &&
          other.description == description &&
          other.cancellationPolicy == cancellationPolicy &&
          other.deposit == deposit &&
          other.cancelWindowHours == cancelWindowHours;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    category,
    area,
    isVerified,
    rating,
    reviewCount,
    openTime,
    closeTime,
    coverImageUrl,
    isAcceptingBookings,
    phone,
    address,
    description,
    cancellationPolicy,
    instantBooking,
    capacity,
    deposit,
    cancelWindowHours,
  );

  @override
  String toString() => 'ProviderBusinessModel($id, $name)';
}

/// One customer appointment on the provider's schedule.
///
/// A flat, UI-ready record: the customer is denormalised into name/phone and
/// the service into a name — exactly what an operational list row needs without
/// a join. Contains no repository or payment behavior.
@immutable
final class ProviderAppointmentModel {
  const ProviderAppointmentModel({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.serviceName,
    required this.start,
    required this.durationMinutes,
    required this.priceETB,
    required this.status,
    this.notes,
    this.depositPaidETB = 0,
    this.reference,
    this.cancelledByCustomer,
    this.cancelReason,
    this.isWalkIn = false,
    this.partySize = 1,
    this.homeAddress,
    this.homeLat,
    this.homeLng,
  });

  /// People in the booking.
  final int partySize;

  /// A home visit: where to go. Null at the business.
  final String? homeAddress;
  final double? homeLat;
  final double? homeLng;

  final String id;

  /// The server's booking reference, e.g. "BE-7KQ2MX". Null for walk-ins
  /// added on the device.
  final String? reference;

  /// Customer display name.
  final String customerName;

  /// Customer contact number in display form.
  final String customerPhone;

  /// The booked service's display name.
  final String serviceName;

  /// Appointment start (wall-clock local time).
  final DateTime start;

  /// Appointment length in whole minutes.
  final int durationMinutes;

  /// Agreed price in Ethiopian Birr.
  final double priceETB;

  /// Current lifecycle state.
  final ProviderAppointmentStatus status;

  /// Optional note from the customer ("bring extra attachments").
  final String? notes;

  /// The deposit the customer paid upfront; 0 when none. Kept by the
  /// business on a late cancel or a no-show.
  final double depositPaidETB;

  /// For a cancelled or declined booking: true when the customer did it.
  final bool? cancelledByCustomer;

  /// Why it was cancelled or declined.
  final String? cancelReason;

  /// Added by the business for someone who walked in.
  final bool isWalkIn;

  /// The service, with "walk-in" after it for walk-ins.
  String get serviceLine => <String>[
    serviceName,
    if (partySize > 1) '$partySize people',
    if (homeAddress != null) 'home visit',
    if (isWalkIn) 'walk-in',
  ].join(' · ');

  /// Derived end time.
  DateTime get end => start.add(Duration(minutes: durationMinutes));

  /// "2:30 PM" start copy.
  String get formattedStart => _formatTime12h(start);

  /// "3:15 PM" end copy.
  String get formattedEnd => _formatTime12h(end);

  /// "2:30 PM – 3:15 PM" range for schedule rows.
  String get formattedTimeRange => '$formattedStart – $formattedEnd';

  /// "45 min" / "1 hr 15 min".
  String get formattedDuration {
    final int hours = durationMinutes ~/ 60;
    final int minutes = durationMinutes % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours hr';
    return '$hours hr $minutes min';
  }

  /// "ETB 1,250" with thousands grouping.
  String get formattedPrice => 'ETB ${_groupThousands(priceETB.round())}';

  /// First grapheme of the customer name for the initial avatar.
  String get customerInitial => customerName.trim().isEmpty
      ? '?'
      : customerName.trim().characters.first.toUpperCase();

  /// Whether the appointment falls on the local calendar day.
  bool get isToday {
    final DateTime now = DateTime.now();
    return start.year == now.year &&
        start.month == now.month &&
        start.day == now.day;
  }

  /// Builds from the API response.
  factory ProviderAppointmentModel.fromApi(Map<String, dynamic> json) {
    return ProviderAppointmentModel(
      id: json['id'] as String,
      customerName: json['customerName'] as String,
      customerPhone: json['customerPhone'] as String,
      serviceName: json['serviceName'] as String,
      start: DateTime.parse(json['start'] as String).toLocal(),
      durationMinutes: parseInt(json['durationMinutes']),
      priceETB: parseDouble(json['priceETB']),
      status: ProviderAppointmentStatus.fromApi(json['status'] as String),
      notes: json['notes'] as String?,
      depositPaidETB: parseDouble(json['depositPaidETB']),
      reference: json['reference'] as String?,
      cancelledByCustomer: switch (json['cancelledBy']) {
        'customer' => true,
        'business' => false,
        _ => null,
      },
      cancelReason: json['cancelReason'] as String?,
      isWalkIn: json['source'] == 'walk_in',
      partySize: (json['partySize'] as num?)?.toInt() ?? 1,
      homeAddress:
          (json['home'] as Map<String, dynamic>?)?['address'] as String?,
      homeLat: ((json['home'] as Map<String, dynamic>?)?['lat'] as num?)
          ?.toDouble(),
      homeLng: ((json['home'] as Map<String, dynamic>?)?['lng'] as num?)
          ?.toDouble(),
    );
  }

  ProviderAppointmentModel copyWith({
    String? id,
    String? customerName,
    String? customerPhone,
    String? serviceName,
    DateTime? start,
    int? durationMinutes,
    double? priceETB,
    ProviderAppointmentStatus? status,
    String? notes,
  }) {
    return ProviderAppointmentModel(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      serviceName: serviceName ?? this.serviceName,
      start: start ?? this.start,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      priceETB: priceETB ?? this.priceETB,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      depositPaidETB: depositPaidETB,
      reference: reference,
      cancelledByCustomer: cancelledByCustomer,
      cancelReason: cancelReason,
      isWalkIn: isWalkIn,
      partySize: partySize,
      homeAddress: homeAddress,
      homeLat: homeLat,
      homeLng: homeLng,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderAppointmentModel &&
          other.id == id &&
          other.customerName == customerName &&
          other.customerPhone == customerPhone &&
          other.serviceName == serviceName &&
          other.start == start &&
          other.durationMinutes == durationMinutes &&
          other.priceETB == priceETB &&
          other.status == status &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    customerName,
    customerPhone,
    serviceName,
    start,
    durationMinutes,
    priceETB,
    status,
    notes,
  );

  @override
  String toString() =>
      'ProviderAppointmentModel($id, $customerName, $formattedTimeRange)';
}

/// One calendar day's worth of appointments.
@immutable
final class ProviderDayScheduleModel {
  const ProviderDayScheduleModel({
    required this.date,
    required this.appointments,
  });

  /// Calendar day (date-only semantics — keep local midnight).
  final DateTime date;

  /// The day's appointments, unsorted; [sortedAppointments] guarantees order.
  final List<ProviderAppointmentModel> appointments;

  /// Total appointments on the day.
  int get count => appointments.length;

  /// Appointments that still occupy a slot (pending, confirmed, in progress).
  int get activeCount => appointments
      .where((ProviderAppointmentModel a) => a.status.isActive)
      .length;

  /// Revenue the day is expected to bring in.
  double get estimatedRevenueETB => appointments
      .where((ProviderAppointmentModel a) => a.status.countsTowardRevenue)
      .fold<double>(
        0,
        (double sum, ProviderAppointmentModel a) => sum + a.priceETB,
      );

  /// Chronological order for schedule rendering.
  List<ProviderAppointmentModel> get sortedAppointments =>
      List<ProviderAppointmentModel>.of(appointments)..sort(
        (ProviderAppointmentModel a, ProviderAppointmentModel b) =>
            a.start.compareTo(b.start),
      );

  /// Whether the day has no appointments — drives the calendar empty state.
  bool get isEmpty => appointments.isEmpty;

  /// True when [date] is the local calendar day.
  bool get isToday {
    final DateTime now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  /// "Tue" short weekday label.
  String get weekdayShort => _weekdaysShort[date.weekday - 1];

  /// "23" day-of-month label.
  String get dayNumber => date.day.toString();

  /// "Sep" short month label.
  String get monthShort => _monthsShort[date.month - 1];

  /// "Tuesday, Sep 23" long copy for the schedule header.
  String get longLabel =>
      '${_weekdaysLong[date.weekday - 1]}, $monthShort $dayNumber';

  ProviderDayScheduleModel copyWith({
    DateTime? date,
    List<ProviderAppointmentModel>? appointments,
  }) {
    return ProviderDayScheduleModel(
      date: date ?? this.date,
      appointments: appointments ?? this.appointments,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderDayScheduleModel &&
          other.date == date &&
          _listEquals(other.appointments, appointments);

  @override
  int get hashCode => Object.hash(date, Object.hashAll(appointments));

  @override
  String toString() =>
      'ProviderDayScheduleModel(${date.toIso8601String()}, $count appts)';
}

/// Roll-up numbers for the dashboard's headline cards.
@immutable
final class ProviderStatsModel {
  const ProviderStatsModel({
    required this.todayBookings,
    required this.upcomingBookings,
    required this.estimatedRevenueETB,
    required this.completedToday,
    required this.pendingToday,
  });

  /// Appointments scheduled for today.
  final int todayBookings;

  /// Active appointments after today.
  final int upcomingBookings;

  /// Today's expected revenue in Birr (excludes cancellations / no-shows).
  final double estimatedRevenueETB;

  /// Today's appointments already served.
  final int completedToday;

  /// Today's appointments still awaiting confirmation.
  final int pendingToday;

  /// "ETB 5,050" with thousands grouping.
  String get formattedRevenue =>
      'ETB ${_groupThousands(estimatedRevenueETB.round())}';

  /// "5 of 7 completed" progress copy.
  String get completionCopy => '$completedToday of $todayBookings completed';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderStatsModel &&
          other.todayBookings == todayBookings &&
          other.upcomingBookings == upcomingBookings &&
          other.estimatedRevenueETB == estimatedRevenueETB &&
          other.completedToday == completedToday &&
          other.pendingToday == pendingToday;

  @override
  int get hashCode => Object.hash(
    todayBookings,
    upcomingBookings,
    estimatedRevenueETB,
    completedToday,
    pendingToday,
  );

  @override
  String toString() =>
      'ProviderStatsModel(today: $todayBookings, upcoming: $upcomingBookings, '
      'revenue: $formattedRevenue)';
}

// ── Shared formatting helpers ─────────────────────────────────────────────

const List<String> _weekdaysShort = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _weekdaysLong = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _monthsShort = <String>[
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

/// "2:30 PM" 12-hour copy (§10.2).
String _formatTime12h(DateTime time) {
  final int display = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final String minutes = time.minute.toString().padLeft(2, '0');
  return '$display:$minutes ${time.hour < 12 ? 'AM' : 'PM'}';
}

/// Thousands grouping without an intl dependency ("1,250").
String _groupThousands(int value) {
  final String digits = value.abs().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    out.write(digits[i]);
    final int remaining = digits.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) out.write(',');
  }
  return value < 0 ? '-$out' : out.toString();
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A bookable service as managed by the provider (§ Business tab).
///
/// Mirrors the customer-facing `ServiceModel` numerically, but adds an
/// [isActive] switch so a provider can hide a service without deleting it.
@immutable
final class ProviderServiceModel {
  const ProviderServiceModel({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.priceETB,
    this.isActive = true,
    this.isPremium = false,
    this.atHome = false,
    this.included = const <String>[],
  });

  final String id;
  final String name;
  final int durationMinutes;
  final double priceETB;

  /// Whether the service is currently offered for booking.
  final bool isActive;

  /// Shown on its own dark card on the business page, with [included].
  final bool isPremium;

  /// Also done at the customer's place.
  final bool atHome;

  /// What a premium service includes ("Hot towel").
  final List<String> included;

  /// "45 min" / "1 hr 30 min".
  String get formattedDuration {
    final int hours = durationMinutes ~/ 60;
    final int minutes = durationMinutes % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours hr';
    return '$hours hr $minutes min';
  }

  /// "ETB 1,250" with thousands grouping.
  String get formattedPrice {
    final int whole = priceETB.round();
    final String digits = whole.abs().toString();
    final StringBuffer grouped = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      grouped.write(digits[i]);
      final int remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) grouped.write(',');
    }
    return whole < 0 ? '-ETB $grouped' : 'ETB $grouped';
  }

  /// Builds from the API response.
  factory ProviderServiceModel.fromApi(Map<String, dynamic> json) {
    return ProviderServiceModel(
      id: json['id'] as String,
      name: json['name'] as String,
      durationMinutes: parseInt(json['durationMins']),
      priceETB: parseDouble(json['priceETB']),
      isActive: (json['isActive'] as bool?) ?? true,
      isPremium: (json['isPremium'] as bool?) ?? false,
      atHome: json['atHome'] == true,
      included: (json['included'] as List?)?.cast<String>() ?? const <String>[],
    );
  }

  ProviderServiceModel copyWith({
    String? id,
    String? name,
    int? durationMinutes,
    double? priceETB,
    bool? isActive,
    bool? isPremium,
    bool? atHome,
    List<String>? included,
  }) {
    return ProviderServiceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      priceETB: priceETB ?? this.priceETB,
      isActive: isActive ?? this.isActive,
      isPremium: isPremium ?? this.isPremium,
      atHome: atHome ?? this.atHome,
      included: included ?? this.included,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderServiceModel &&
          other.id == id &&
          other.name == name &&
          other.durationMinutes == durationMinutes &&
          other.priceETB == priceETB &&
          other.isActive == isActive;

  @override
  int get hashCode =>
      Object.hash(id, name, durationMinutes, priceETB, isActive);

  @override
  String toString() => 'ProviderServiceModel($id, $name)';
}

/// How a business sets its deposit: a percent of the price, a fixed amount,
/// or the full price. BOTA's floor (10%, at least ETB 50) applies on top.
enum DepositKind { percent, fixed, full }

@immutable
final class DepositSetting {
  const DepositSetting.percent(int this.percent)
    : kind = DepositKind.percent,
      amountETB = null;
  const DepositSetting.fixed(int this.amountETB)
    : kind = DepositKind.fixed,
      percent = null;
  const DepositSetting.full()
    : kind = DepositKind.full,
      percent = null,
      amountETB = null;

  final DepositKind kind;
  final int? percent;
  final int? amountETB;

  /// The smallest deposit BOTA allows, in percent of the price.
  static const int minPercent = 10;

  /// ...and in birr.
  static const int minETB = 50;

  factory DepositSetting.fromApi(Map<String, dynamic> json) =>
      switch (json['type']) {
        'FIXED' => DepositSetting.fixed(parseInt(json['amountETB'])),
        'FULL' => const DepositSetting.full(),
        _ => DepositSetting.percent(
          parseInt(json['percent'], fallback: minPercent),
        ),
      };

  Map<String, dynamic> toApi() => switch (kind) {
    DepositKind.percent => <String, dynamic>{
      'type': 'PERCENT',
      'percent': percent,
    },
    DepositKind.fixed => <String, dynamic>{
      'type': 'FIXED',
      'amountETB': amountETB,
    },
    DepositKind.full => <String, dynamic>{'type': 'FULL'},
  };

  /// What a customer pays upfront for a service at [priceETB], following
  /// the server's rule: at least 10% and ETB 50, whole birr, never more than
  /// the price; nothing for a free service.
  double depositFor(double priceETB) {
    // In whole santim, like the server, so 10% of ETB 150 is exactly 15.
    final int price = (priceETB * 100).round();
    if (price <= 0) return 0;
    int ceilDiv(int a, int b) => (a + b - 1) ~/ b;
    final int asked = switch (kind) {
      DepositKind.percent => ceilDiv(price * (percent ?? minPercent), 100),
      DepositKind.fixed => (amountETB ?? 0) * 100,
      DepositKind.full => price,
    };
    final int tenth = ceilDiv(price * minPercent, 100);
    final int floor = tenth > minETB * 100 ? tenth : minETB * 100;
    final int wanted = asked > floor ? asked : floor;
    final int wholeBirr = ceilDiv(wanted, 100) * 100;
    return (wholeBirr > price ? price : wholeBirr) / 100;
  }

  /// "10% of the price", "ETB 100", "Full price".
  String get label => switch (kind) {
    DepositKind.percent => '${percent ?? minPercent}% of the price',
    DepositKind.fixed => 'ETB ${amountETB ?? 0}',
    DepositKind.full => 'Full price',
  };

  @override
  bool operator ==(Object other) =>
      other is DepositSetting &&
      other.kind == kind &&
      other.percent == percent &&
      other.amountETB == amountETB;

  @override
  int get hashCode => Object.hash(kind, percent, amountETB);
}

/// A bank or wallet the payment company pays businesses into.
@immutable
final class PayoutBank {
  const PayoutBank({
    required this.slug,
    required this.name,
    required this.type,
  });

  final String slug;
  final String name;

  /// "bank" or "mobile_money".
  final String type;

  factory PayoutBank.fromApi(Map<String, dynamic> json) => PayoutBank(
    slug: json['slug'] as String,
    name: json['name'] as String,
    type: json['type'] as String? ?? 'bank',
  );
}

/// Where a business is paid its share of deposits.
@immutable
final class PayoutInfo {
  const PayoutInfo({
    required this.available,
    required this.ready,
    this.bankSlug,
    this.bankName,
    this.accountName,
    this.accountNumberEnd,
  });

  /// False until the server has a payment company that pays businesses.
  final bool available;

  /// Deposits go straight to the account below.
  final bool ready;
  final String? bankSlug;
  final String? bankName;
  final String? accountName;

  /// Only the last digits are ever shown back.
  final String? accountNumberEnd;

  bool get hasAccount => accountNumberEnd != null;

  factory PayoutInfo.fromApi(Map<String, dynamic> json) {
    final account = json['account'] as Map<String, dynamic>?;
    return PayoutInfo(
      available: json['available'] == true,
      ready: json['ready'] == true,
      bankSlug: account?['bankSlug'] as String?,
      bankName: account?['bankName'] as String?,
      accountName: account?['accountName'] as String?,
      accountNumberEnd: account?['accountNumberEnd'] as String?,
    );
  }
}
