import '../services/media_url.dart';
import 'json_utils.dart';

import 'package:flutter/material.dart';

import 'category_model.dart';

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
    this.nextSlot,
    required this.startingPriceETB,
    required this.category,
    this.distanceKm,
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

  /// Next open slot as a formatted, already-localized string (e.g.
  /// "Today 14:30"). Kept as a string here; a typed slot model comes with the
  /// availability feature.
  final String? nextSlot;

  /// Cheapest service price in Ethiopian Birr (ETB). Rendered with the "ETB"
  /// prefix per §10.2 — never "Birr" in UI strings.
  final double startingPriceETB;

  /// The provider's primary category.
  final CategoryModel category;

  /// Optional distance in kilometers for "nearby" sections.
  final double? distanceKm;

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
  bool get isOpen => nextSlot != null || isOpenNow;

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
      nextSlot: null,
      startingPriceETB: parseDouble(json['startingPriceETB']),
      category: CategoryModel(
        id: (json['categoryId'] as String?) ?? 'other',
        titleEn: (json['categoryName'] as String?) ?? 'Business',
        titleAm: (json['categoryName'] as String?) ?? '',
        icon: Icons.storefront_outlined,
      ),
      distanceKm: null,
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
      nextSlot: null,
      startingPriceETB: parseDouble(json['startingPriceETB']),
      category: CategoryModel(
        id: (json['categoryId'] as String?) ?? 'other',
        titleEn: (json['categoryName'] as String?) ?? 'Business',
        titleAm: (json['categoryName'] as String?) ?? '',
        icon: Icons.storefront_outlined,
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
    String? nextSlot,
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
      nextSlot: nextSlot ?? this.nextSlot,
      startingPriceETB: startingPriceETB ?? this.startingPriceETB,
      category: category ?? this.category,
      distanceKm: distanceKm ?? this.distanceKm,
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
          other.nextSlot == nextSlot &&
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
    nextSlot,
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
}
