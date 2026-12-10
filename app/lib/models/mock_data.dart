import 'package:flutter/material.dart';

import 'availability_models.dart';
import 'booking_models.dart';
import 'category_model.dart';
import 'review_model.dart';
import 'service_model.dart';
import 'service_provider_model.dart';

/// Deterministic mock catalog for previews, demos, and golden tests.
///
/// Zero backend logic — swap these generators for repository calls when the
/// API lands; the widget contracts stay unchanged.
@immutable
final class MockData {
  const MockData._();

  /// Launch categories (Prompt 3): the seven requested verticals plus moving.
  static const List<CategoryModel> categories = <CategoryModel>[
    CategoryModel(
      id: 'beauty',
      titleEn: 'Beauty',
      titleAm: 'ውበት',
      icon: Icons.face_retouching_natural,
    ),
    CategoryModel(
      id: 'barber',
      titleEn: 'Barber',
      titleAm: 'የወንድ ፀጉር',
      icon: Icons.content_cut,
    ),
    CategoryModel(
      id: 'fitness',
      titleEn: 'Fitness',
      titleAm: 'አካል ብቃት',
      icon: Icons.fitness_center,
    ),
    CategoryModel(
      id: 'medical',
      titleEn: 'Medical',
      titleAm: 'ሕክምና',
      icon: Icons.medical_services_outlined,
    ),
    CategoryModel(
      id: 'auto',
      titleEn: 'Auto',
      titleAm: 'ተሽከርካሪ',
      icon: Icons.directions_car_outlined,
    ),
    CategoryModel(
      id: 'photography',
      titleEn: 'Photography',
      titleAm: 'ፎቶግራፍ',
      icon: Icons.camera_alt_outlined,
    ),
    CategoryModel(
      id: 'cleaning',
      titleEn: 'Cleaning',
      titleAm: 'ጽዳት',
      icon: Icons.cleaning_services,
    ),
    CategoryModel(
      id: 'moving',
      titleEn: 'Moving',
      titleAm: 'ማሸጋገር',
      icon: Icons.local_shipping_outlined,
    ),
  ];

  CategoryModel categoryById(String id) => categories.firstWhere(
    (CategoryModel c) => c.id == id,
    orElse: () => categories.first,
  );

  /// Deterministic "Saved" businesses for the You tab (§19.5): a stable
  /// subset of the generated catalog so favorites survive hot reloads and
  /// tests. Swap for a repository call when auth lands (§24).
  static List<ServiceProviderModel> savedProviders() {
    final List<ServiceProviderModel> all = generateProviders(count: 12);
    return <ServiceProviderModel>[
      for (final int i in <int>[0, 2, 5]) all[i],
    ];
  }

  /// Formats a 24h "14:30" pair into 12-hour UI copy ("2:30 PM").
  static String formatSlot12h(int hour, int minute) {
    final int displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final String period = hour < 12 ? 'AM' : 'PM';
    final String minutes = minute.toString().padLeft(2, '0');
    return '$displayHour:$minutes $period';
  }

  /// Generates [count] deterministic mock providers cycling the categories.
  static List<ServiceProviderModel> generateProviders({int count = 10}) {
    const List<String> names = <String>[
      'Lucy Beauty Salon',
      'Bole Barber Studio',
      'Sarbet Fit Club',
      'Bole Family Clinic',
      'Megenagna Auto Garage',
      'Piassa Photo Studio',
      'Sarbet Sparkle Cleaning',
      'Gerji Home Tutors',
      'Kazanchis Electric Works',
      'Bole Chrome Detailing',
      'Sarbet Barber Lounge',
      'Piassa Fix-It Electrical',
    ];

    const List<String> areas = <String>[
      'Bole',
      'Kazanchis',
      'Piassa',
      'Megenagna',
      'Sarbet',
      'Gerji',
    ];

    return List<ServiceProviderModel>.generate(count, (int i) {
      final CategoryModel category = categories[i % categories.length];
      final bool verified = i % 3 != 2; // 2 of every 3 verified
      final double rating = 4.0 + (i % 10) / 10.0; // 4.0–4.9
      final int priceBucket = 150 + (i * 110) % 1400; // ETB 150–1550
      final double distance = 0.5 + (i * 7) % 60 / 10.0; // 0.5–6.4 km
      final bool hasSlot = i % 4 != 3; // 3 of every 4 have slots

      // 12-hour copy for slots ("Today at 2:30 PM").
      final String? nextSlot = hasSlot
          ? <String>[
              'Today at ${formatSlot12h(14, 30)}',
              'Today at ${formatSlot12h(16, 0)}',
              'Tomorrow at ${formatSlot12h(9, 0)}',
            ][i % 3]
          : null;

      return ServiceProviderModel(
        id: 'provider_$i',
        name: names[i % names.length],
        imageUrl: null, // placeholders keep demo/golden tests deterministic
        isVerified: verified,
        rating: double.parse(rating.toStringAsFixed(1)),
        reviewCount: 12 + (i * 37) % 240,
        location: '${areas[i % areas.length]}, Addis Ababa',
        nextSlot: nextSlot,
        startingPriceETB: priceBucket.toDouble(),
        category: category,
        distanceKm: distance,
      );
    });
  }

  /// Providers with a bookable slot today — the "Available Today" section.
  static List<ServiceProviderModel> availableToday({int limit = 5}) =>
      generateProviders(count: 12)
          .where(
            (ServiceProviderModel p) =>
                p.nextSlot != null && p.nextSlot!.contains('Today'),
          )
          .take(limit)
          .toList();

  /// Detail-profile variant of a provider: same identity as the catalog
  /// cards, enriched with description, contact, and opening hours.
  static ServiceProviderModel providerDetail(String id) {
    final ServiceProviderModel base = generateProviders(count: 12).firstWhere(
      (ServiceProviderModel p) => p.id == id,
      orElse: () => generateProviders(count: 1).first,
    );

    const List<String> blurbs = <String>[
      'Friendly stylists, clean stations, and honest pricing in the heart of Bole. Walk-ins welcome before 4 PM.',
      'Family-run shop serving the neighborhood since 2015. Every booking includes a free consultation.',
      'Certified team with modern equipment. Open early on Saturdays for weekend appointments.',
    ];

    return base.copyWith(
      description: blurbs[base.name.length % blurbs.length],
      phone:
          '+251 911 ${100 + (base.name.length * 7) % 900} ${200 + (base.name.length * 13) % 800}',
      fullAddress: 'Bole Road, behind Getu Commercial Center, ${base.location}',
      openTime: 8,
      closeTime: 20,
    );
  }

  /// Deterministic service menu for a provider's profile screen. Prices
  /// start at the provider's [ServiceProviderModel.startingPriceETB] so the
  /// "From ETB …" copy on cards stays truthful.
  static List<ServiceModel> servicesFor(String providerId) {
    final ServiceProviderModel base = generateProviders(count: 12).firstWhere(
      (ServiceProviderModel p) => p.id == providerId,
      orElse: () => generateProviders(count: 1).first,
    );
    final int seed = int.tryParse(base.id.split('_').last) ?? 0;

    const List<List<String>> menus = <List<String>>[
      // Beauty / salon menu — name, minutes, blurb.
      <String>[
        'Kadameesa (Braid Style)',
        '45',
        'Classic three-strand braids with attachment.',
        'Wash & Deep Conditioning',
        '30',
        'Clarifying wash with a 10-minute moisture treatment.',
        'Shurububa (Facial)',
        '60',
        'Deep-cleansing facial with steam and natural products.',
        'Full Makeup Session',
        '90',
        'Event makeup including lashes, by appointment only.',
      ],
      // Barber menu.
      <String>[
        'Skin Fade',
        '30',
        'Clipper fade with a straight-razor edge-up.',
        'Beard Trim & Line',
        '20',
        'Sculpted beard with hot-towel finish.',
        'Kids Cut (Under 10)',
        '25',
        'Patient, kid-friendly cut with a styling finish.',
        'Cut + Beard Combo',
        '45',
        'Full package — haircut, beard, and wash.',
      ],
      // Generic professional menu (fitness, medical, auto, etc.).
      <String>[
        'Standard Consultation',
        '30',
        'One-on-one assessment with a certified specialist.',
        'Full Service Package',
        '60',
        'The complete starter package, materials included.',
        'Express Visit',
        '20',
        'Quick fix for simple jobs — no appointment needed.',
        'Weekend Home Visit',
        '90',
        'On-site service at your home, weekends only.',
      ],
    ];

    final List<String> menu = menus[seed % menus.length];
    final List<ServiceModel> services = <ServiceModel>[];
    for (int i = 0; i < menu.length; i += 3) {
      services.add(
        ServiceModel(
          id: '${base.id}_service_${i ~/ 3}',
          name: menu[i],
          durationMinutes: int.parse(menu[i + 1]),
          description: menu[i + 2],
          // Ascending from the card's "From ETB" base so catalog copy stays
          // truthful; real pricing replaces this when the API lands.
          priceETB: base.startingPriceETB + (i ~/ 3) * 120.0,
        ),
      );
    }
    return services;
  }

  /// Highest-rated providers — the "Popular Near You" rail.
  static List<ServiceProviderModel> popular({int limit = 8}) {
    final List<ServiceProviderModel> sorted =
        generateProviders(
          count: 12,
        ).where((ServiceProviderModel p) => p.rating >= 4.5).toList()..sort(
          (ServiceProviderModel a, ServiceProviderModel b) =>
              b.rating.compareTo(a.rating),
        );
    return sorted.take(limit).toList();
  }

  /// Deterministic week-ahead availability for a provider's profile screen
  /// (§19.3.3). Day 0 anchors to local "today" so the Available-today pill
  /// stays truthful. Includes one closed day (index 4) and one fully-booked
  /// day (index 5) so every UI state is reachable in demos.
  static ProviderAvailabilityModel availabilityFor(
    String providerId, {
    int days = 7,
  }) {
    final int seed = int.tryParse(providerId.split('_').last) ?? 0;
    final DateTime today = DateTime.now();
    final DateTime day0 = DateTime(today.year, today.month, today.day);

    // Fixed wall-clock times: 9:00, 11:00, 2:30 PM, 4:00, 6:00 PM.
    const List<int> slotHours = <int>[9, 11, 14, 16, 18];
    const List<int> slotMinutes = <int>[0, 0, 30, 0, 0];

    return ProviderAvailabilityModel(
      days: List<DayAvailabilityModel>.generate(days, (int i) {
        final DateTime date = day0.add(Duration(days: i));

        // Mid-week closed day; guarded for short ranges.
        if (i == 4 && days > 4) {
          return DayAvailabilityModel(
            date: date,
            slots: const <TimeSlotModel>[],
          );
        }

        return DayAvailabilityModel(
          date: date,
          slots: List<TimeSlotModel>.generate(slotHours.length, (int j) {
            // Fully-booked day exercises the open-but-unavailable state.
            if (i == 5 && days > 5) {
              return TimeSlotModel(
                id: '${providerId}_day${i}_slot$j',
                hour: slotHours[j],
                minute: slotMinutes[j],
                isAvailable: false,
              );
            }
            // Deterministic ~1-in-3 taken slots.
            final bool available = (seed + i + j) % 3 != 0;
            return TimeSlotModel(
              id: '${providerId}_day${i}_slot$j',
              hour: slotHours[j],
              minute: slotMinutes[j],
              isAvailable: available,
            );
          }),
        );
      }),
    );
  }

  /// Deterministic verified-customer reviews (§19.3.6) for a provider.
  /// Dates anchor to local midnight minus fixed offsets, so two calls in
  /// one session produce equal models and stable relative-date copy.
  static List<ReviewModel> reviewsFor(String providerId, {int limit = 6}) {
    const List<String> authors = <String>[
      'Selam T.',
      'Dawit G.',
      'Hanna M.',
      'Yonas A.',
      'Marta L.',
      'Abel K.',
    ];

    const List<String> comments = <String>[
      'Booked through the app and got exactly the slot I picked. Great service.',
      'Clean shop, friendly staff, and honest pricing. Will come back.',
      'They took me on time — no waiting. Quality was better than expected.',
      'Good work overall. The place is easy to find on Bole Road.',
      'Quick and professional. The price matched what the app showed.',
      'Solid experience from booking to finish. Recommended.',
    ];

    const List<double> ratings = <double>[5, 4.5, 4, 5, 4, 4.5];

    final DateTime today = DateTime.now();
    final DateTime midnight = DateTime(today.year, today.month, today.day);
    const List<int> dayOffsets = <int>[3, 10, 24, 45, 120, 400];

    return List<ReviewModel>.generate(
      limit < authors.length ? limit : authors.length,
      (int i) => ReviewModel(
        id: '${providerId}_review_$i',
        authorName: authors[i % authors.length],
        rating: ratings[i % ratings.length],
        comment: comments[i % comments.length],
        createdAt: midnight.subtract(
          Duration(days: dayOffsets[i % dayOffsets.length]),
        ),
        isVerifiedCustomer: i % 3 != 2,
      ),
    );
  }

  // ── Provider-side demo data (§26 dashboard) ────────────────────────────

  /// The demo provider whose perspective the business dashboard shows.
  static ServiceProviderModel providerBusiness() =>
      providerDetail('provider_0'); // Lucy Beauty Salon, Bole

  /// Deterministic list of today's appointments for [providerId], ordered
  /// by time. Anchored to local midnight so "today" stays truthful across
  /// sessions; every third record is a completed past slot, mirroring a
  /// real business day in progress.
  static List<CustomerBookingModel> providerBookingsToday(String providerId) {
    final ServiceProviderModel provider = providerDetail(providerId);
    final List<ServiceModel> services = servicesFor(providerId);
    final DateTime today = DateTime.now();
    final DateTime day0 = DateTime(today.year, today.month, today.day);

    const List<String> customers = <String>[
      'Selam T.',
      'Dawit G.',
      'Hanna M.',
      'Yonas A.',
      'Marta L.',
      'Abel K.',
    ];
    // Appointment hours through the business day (matches the slot grid).
    const List<(int, int)> times = <(int, int)>[
      (9, 0),
      (11, 0),
      (14, 30),
      (16, 0),
      (18, 0),
    ];

    return List<CustomerBookingModel>.generate(times.length, (int i) {
      final (int hour, int minute) = times[i];
      // Slots before "now" are completed; the rest are still upcoming.
      final bool past = today.isAfter(
        day0.add(Duration(hours: hour, minutes: minute)),
      );
      return CustomerBookingModel(
        id: '${providerId}_today_$i',
        provider: provider,
        service: services[i % services.length],
        date: day0,
        slot: TimeSlotModel(
          id: '${providerId}_today_slot_$i',
          hour: hour,
          minute: minute,
          isAvailable: false, // booked slots are, by definition, taken
        ),
        status: past ? BookingStatus.completed : BookingStatus.upcoming,
        customerName: customers[i % customers.length],
      );
    });
  }

  /// Deterministic upcoming (future-day) bookings for the provider,
  /// ordered by date then time.
  static List<CustomerBookingModel> providerUpcomingBookings(
    String providerId,
  ) {
    final ServiceProviderModel provider = providerDetail(providerId);
    final List<ServiceModel> services = servicesFor(providerId);
    final DateTime today = DateTime.now();
    final DateTime day0 = DateTime(today.year, today.month, today.day);

    const List<String> customers = <String>[
      'Liya B.',
      'Nahom S.',
      'Rahel D.',
      'Kalkidan F.',
    ];
    const List<int> dayOffsets = <int>[1, 2, 3, 6];
    const List<(int, int)> times = <(int, int)>[
      (9, 0),
      (10, 30),
      (14, 0),
      (16, 30),
    ];

    return List<CustomerBookingModel>.generate(dayOffsets.length, (int i) {
      final (int hour, int minute) = times[i];
      return CustomerBookingModel(
        id: '${providerId}_upcoming_$i',
        provider: provider,
        service: services[(i + 1) % services.length],
        date: day0.add(Duration(days: dayOffsets[i])),
        slot: TimeSlotModel(
          id: '${providerId}_upcoming_slot_$i',
          hour: hour,
          minute: minute,
          isAvailable: false,
        ),
        status: BookingStatus.upcoming,
        customerName: customers[i % customers.length],
      );
    });
  }
}
