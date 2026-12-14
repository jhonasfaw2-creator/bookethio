import '../services/media_url.dart';
import 'json_utils.dart';

import 'package:flutter/material.dart';

import 'category_model.dart';
import '../design_system/bota_icons.dart';

/// A local service provider shown on Home, Search results, and detail screens.
@immutable
final class ServiceProviderModel {
  const ServiceProviderModel({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.isVerified,
    required this.rating,
    required this.reviewCount,
    required this.location,
    this.nextFreeAt,
    required this.startingPriceETB,
    required this.category,
    this.distanceKm,
    this.lat,
    this.lng,
    this.loyaltyEvery,
    this.loyaltyReward,
    this.offers = const <ProviderOffer>[],
    this.homeFeeETB = 0,
    this.takesGifts = false,
    this.description,
    this.phone,
    this.fullAddress,
    this.cancellationPolicy,
    this.openTime,
    this.closeTime,
    this.gallery = const <String>[],
  });

  final String id;

  /// Business name — may be Amharic or Latin; rendered via font fallback.
  final String name;

  /// Cover photo URL. The UI must render a placeholder while loading and a
  /// `surfaceAlt` block when null or failed (§10.1).
  final String? imageUrl;

  /// Whether the business passed platform verification; drives [VerifiedBadge].
  final bool isVerified;

  /// Average rating 0–5 in 0.1 steps.
  final double rating;

  /// Total review count; rendered next to the rating.
  final int reviewCount;

  /// Whether nobody has reviewed it yet. Shown as "New" rather than a 0.0
  /// that reads like a bad score (Airbnb and Booking.com do the same).
  bool get isNew => reviewCount == 0;

  /// "4.8", or "New" before the first review.
  String get ratingText => isNew ? 'New' : rating.toStringAsFixed(1);

  /// "(128)", or nothing before the first review.
  String get reviewCountText => isNew ? '' : '($reviewCount)';

  /// The rating as one sentence for screen readers.
  String get ratingSemantics => isNew
      ? 'New, no reviews yet'
      : 'Rated ${rating.toStringAsFixed(1)} out of 5 from $reviewCount reviews';

  /// Human-readable area / neighborhood, e.g. "Bole, Addis Ababa".
  final String location;

  /// The first bookable start in the next week for the shortest service, as
  /// the server worked it out (hours, days off, bookings and chairs). Null when
  /// the business is full, closed all week or not taking bookings.
  final DateTime? nextFreeAt;

  /// "2:30 PM", "tomorrow 9:00 AM" or "Thu 9:00 AM": the card reads it after
  /// "Next free". Null when there is no free time.
  String? get nextSlot => nextSlotLabel(nextFreeAt, DateTime.now());

  /// The short form for the clock pill on a photo: "Today 2:30 PM",
  /// "Tomorrow 9:00 AM", "Thu 9:00 AM".
  String? get nextSlotShort =>
      nextSlotLabel(nextFreeAt, DateTime.now(), short: true);

  /// [nextSlot] (or with [short], [nextSlotShort]) against a given [now].
  static String? nextSlotLabel(
    DateTime? at,
    DateTime now, {
    bool short = false,
  }) {
    if (at == null) return null;
    final DateTime local = at.toLocal();
    final DateTime day = DateTime(local.year, local.month, local.day);
    final int ahead = day
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    final int h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final String time =
        '$h:${local.minute.toString().padLeft(2, '0')} '
        '${local.hour < 12 ? 'AM' : 'PM'}';
    if (ahead <= 0) return short ? 'Today $time' : time;
    if (ahead == 1) return '${short ? 'Tomorrow' : 'tomorrow'} $time';
    const List<String> days = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return '${days[local.weekday - 1]} $time';
  }

  /// Cheapest service price in Ethiopian Birr (ETB). Rendered with the "ETB"
  /// prefix per §10.2 — never "Birr" in UI strings.
  final double startingPriceETB;

  /// The provider's primary category.
  final CategoryModel category;

  /// Optional distance in kilometers for "nearby" sections.
  final double? distanceKm;

  /// Loyalty card: every [loyaltyEvery] visits earns [loyaltyReward].
  final int? loyaltyEvery;
  final String? loyaltyReward;

  /// Deals running now (business page only).
  final List<ProviderOffer> offers;

  /// Travel fee for a home visit (business page only).
  final double homeFeeETB;

  /// Gifts can be bought for this business (business page only).
  final bool takesGifts;

  /// Where the business pinned itself (for Directions); null until pinned.
  final double? lat;
  final double? lng;

  /// Short business description shown on the profile screen.
  final String? description;

  /// Contact phone in display form, e.g. "+251 911 234 567".
  final String? phone;

  /// Full street address beyond the short [location] area label.
  final String? fullAddress;

  /// The business's own rules on cancelling and lateness; null when unset.
  final String? cancellationPolicy;

  /// Weekday opening hour in 24h form (e.g. 8 for 8:00 AM). Null hides the
  /// status row entirely.
  final int? openTime;

  /// Weekday closing hour in 24h form (e.g. 20 for 8:00 PM).
  final int? closeTime;

  /// Business photos, as full addresses. Only the detail endpoint sends them.
  final List<String> gallery;

  /// True when the provider is currently operating (drives the open/closed
  /// dot on cards, §10.1). Derived rather than stored for this module.
  bool get isOpen => nextFreeAt != null || isOpenNow;

  /// True when both opening hours exist and "now" falls inside them. Used
  /// only on the profile screen status row; cards keep [isOpen].
  bool get isOpenNow {
    if (openTime == null || closeTime == null) return false;
    final int hour = DateTime.now().hour;
    return hour >= openTime! && hour < closeTime!;
  }

  /// "Open · Closes 8:00 PM" / "Closed · Opens 8:00 AM".
  String get formattedHours {
    if (openTime == null || closeTime == null) return '';
    final String opens = _formatHour(openTime!);
    final String closes = _formatHour(closeTime!);
    return isOpenNow ? 'Open · Closes $closes' : 'Closed · Opens $opens';
  }

  static String _formatHour(int hour) {
    final int display = hour % 12 == 0 ? 12 : hour % 12;
    return '$display:00 ${hour < 12 ? 'AM' : 'PM'}';
  }

  /// Formats the price per §10.2: "From ETB 350" / "ETB 1,250" grouping.
  String get formattedPrice {
    final int whole = startingPriceETB.round();
    final String grouped = _groupThousands(whole);
    return 'From ETB $grouped';
  }

  static String _groupThousands(int value) {
    final String digits = value.abs().toString();
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      out.write(digits[i]);
      final int remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) out.write(',');
    }
    return value < 0 ? '-$out' : out.toString();
  }

  /// Builds from the list endpoint (`GET /providers`).
  factory ServiceProviderModel.fromApi(Map<String, dynamic> json) {
    return ServiceProviderModel(
      id: json['id'] as String,
      name: json['name'] as String,
      imageUrl: mediaUrl(
        json['coverUrl'] as String? ?? json['logoUrl'] as String?,
      ),
      isVerified: (json['isVerified'] as bool?) ?? false,
      rating: parseDouble(json['rating']),
      reviewCount: parseInt(json['reviewCount']),
      location: json['location'] as String? ?? '',
      nextFreeAt: _parseTime(json['nextFreeAt']),
      startingPriceETB: parseDouble(json['startingPriceETB']),
      category: CategoryModel(
        id: (json['categoryId'] as String?) ?? 'other',
        titleEn: (json['categoryName'] as String?) ?? 'Business',
        titleAm: (json['categoryName'] as String?) ?? '',
        icon: BotaIcons.storefrontFill,
      ),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      loyaltyEvery:
          ((json['loyalty'] as Map<String, dynamic>?)?['every'] as num?)
              ?.toInt(),
      loyaltyReward:
          (json['loyalty'] as Map<String, dynamic>?)?['reward'] as String?,
      homeFeeETB: (json['homeFeeETB'] as num?)?.toDouble() ?? 0,
      takesGifts: json['takesGifts'] == true,
      offers: json['offers'] is List
          ? (json['offers'] as List)
                .cast<Map<String, dynamic>>()
                .map(ProviderOffer.fromApi)
                .toList()
          : const <ProviderOffer>[],
      lat: ((json['coords'] as Map<String, dynamic>?)?['lat'] as num?)
          ?.toDouble(),
      lng: ((json['coords'] as Map<String, dynamic>?)?['lng'] as num?)
          ?.toDouble(),
      openTime: parseInt(json['openTime']),
      closeTime: parseInt(json['closeTime']),
    );
  }

  /// Builds from the detail endpoint (`GET /providers/:id`). Includes
  /// description, contact, hours, and gallery.
  factory ServiceProviderModel.fromDetailApi(Map<String, dynamic> json) {
    return ServiceProviderModel(
      id: json['id'] as String,
      name: json['name'] as String,
      imageUrl: mediaUrl(
        json['coverUrl'] as String? ?? json['logoUrl'] as String?,
      ),
      isVerified: (json['isVerified'] as bool?) ?? false,
      rating: parseDouble(json['rating']),
      reviewCount: parseInt(json['reviewCount']),
      location: json['location'] as String? ?? '',
      nextFreeAt: _parseTime(json['nextFreeAt']),
      startingPriceETB: parseDouble(json['startingPriceETB']),
      category: CategoryModel(
        id: (json['categoryId'] as String?) ?? 'other',
        titleEn: (json['categoryName'] as String?) ?? 'Business',
        titleAm: (json['categoryName'] as String?) ?? '',
        icon: BotaIcons.storefrontFill,
      ),
      description: json['description'] as String?,
      phone: json['phone'] as String?,
      fullAddress: json['fullAddress'] as String?,
      cancellationPolicy: json['cancellationPolicy'] as String?,
      openTime: parseInt(json['openTime']),
      closeTime: parseInt(json['closeTime']),
      gallery: galleryFrom(json['gallery']),
    );
  }

  ServiceProviderModel copyWith({
    String? id,
    String? name,
    String? imageUrl,
    bool? isVerified,
    double? rating,
    int? reviewCount,
    String? location,
    DateTime? nextFreeAt,
    double? startingPriceETB,
    CategoryModel? category,
    double? distanceKm,
    String? description,
    String? phone,
    String? fullAddress,
    String? cancellationPolicy,
    int? openTime,
    int? closeTime,
  }) {
    return ServiceProviderModel(
      id: id ?? this.id,
      name: name ?? this.name,
      imageUrl: imageUrl ?? this.imageUrl,
      isVerified: isVerified ?? this.isVerified,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      location: location ?? this.location,
      nextFreeAt: nextFreeAt ?? this.nextFreeAt,
      startingPriceETB: startingPriceETB ?? this.startingPriceETB,
      category: category ?? this.category,
      distanceKm: distanceKm ?? this.distanceKm,
      lat: lat,
      lng: lng,
      loyaltyEvery: loyaltyEvery,
      loyaltyReward: loyaltyReward,
      offers: offers,
      homeFeeETB: homeFeeETB,
      takesGifts: takesGifts,
      description: description ?? this.description,
      phone: phone ?? this.phone,
      fullAddress: fullAddress ?? this.fullAddress,
      cancellationPolicy: cancellationPolicy ?? this.cancellationPolicy,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServiceProviderModel &&
          other.id == id &&
          other.name == name &&
          other.imageUrl == imageUrl &&
          other.isVerified == isVerified &&
          other.rating == rating &&
          other.reviewCount == reviewCount &&
          other.location == location &&
          other.nextFreeAt == nextFreeAt &&
          other.startingPriceETB == startingPriceETB &&
          other.category == category &&
          other.distanceKm == distanceKm &&
          other.description == description &&
          other.phone == phone &&
          other.fullAddress == fullAddress &&
          other.cancellationPolicy == cancellationPolicy &&
          other.openTime == openTime &&
          other.closeTime == closeTime;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    imageUrl,
    isVerified,
    rating,
    reviewCount,
    location,
    nextFreeAt,
    startingPriceETB,
    category,
    distanceKm,
    description,
    phone,
    fullAddress,
    cancellationPolicy,
    openTime,
    closeTime,
  );

  @override
  String toString() => 'ServiceProviderModel($id, $name)';

  static DateTime? _parseTime(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

/// "350 m" under a kilometre, "1.2 km" up to 10, then whole km.
String distanceLabel(double km) {
  if (km < 1) return '${(km * 1000 / 50).round() * 50} m';
  if (km < 10) return '${km.toStringAsFixed(1)} km';
  return '${km.round()} km';
}

/// A deal a business is running, honoured at the business.
@immutable
class ProviderOffer {
  const ProviderOffer({
    required this.id,
    required this.title,
    required this.endsAt,
    this.details,
    this.businessId,
    this.businessName,
  });

  final String id;
  final String title;
  final String? details;
  final DateTime endsAt;

  /// Set on Home, where offers come from many businesses.
  final String? businessId;
  final String? businessName;

  factory ProviderOffer.fromApi(Map<String, dynamic> j) => ProviderOffer(
    id: j['id'] as String,
    title: j['title'] as String,
    details: j['details'] as String?,
    endsAt: DateTime.parse(j['endsAt'] as String).toLocal(),
    businessId: j['businessId'] as String?,
    businessName: j['businessName'] as String?,
  );
}
