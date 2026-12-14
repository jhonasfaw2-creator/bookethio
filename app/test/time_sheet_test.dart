import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/models/availability_models.dart';
import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/screens/time_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ServiceProviderModel _salon = ServiceProviderModel(
  id: 'p1',
  name: 'Lulit Beauty Salon',
  imageUrl: null,
  isVerified: false,
  rating: 4.9,
  reviewCount: 10,
  location: 'Kazanchis',
  startingPriceETB: 300,
  category: CategoryModel(
    id: 'beauty',
    titleEn: 'Beauty',
    titleAm: 'ውበት',
    icon: Icons.face,
  ),
);

const List<ServiceModel> _services = <ServiceModel>[
  ServiceModel(
    id: 's1',
    name: 'Hair styling',
    durationMinutes: 60,
    priceETB: 400,
  ),
  ServiceModel(id: 's2', name: 'Braids', durationMinutes: 120, priceETB: 900),
];

/// Day 0 is fully booked, day 1 is closed, day 2 has 9:00 and 14:00.
ProviderAvailabilityModel _days(DateTime d0) => ProviderAvailabilityModel(
  days: <DayAvailabilityModel>[
    DayAvailabilityModel(
      date: d0,
      openForBusiness: true,
      slots: <TimeSlotModel>[
        TimeSlotModel(
          id: d0.add(const Duration(hours: 10)).toIso8601String(),
          hour: 10,
          minute: 0,
          isAvailable: false,
        ),
      ],
    ),
    DayAvailabilityModel(
      date: d0.add(const Duration(days: 1)),
      openForBusiness: false,
      slots: const <TimeSlotModel>[],
    ),
    DayAvailabilityModel(
      date: d0.add(const Duration(days: 2)),
      slots: <TimeSlotModel>[
        for (final int h in <int>[9, 14])
          TimeSlotModel(
            id: d0.add(Duration(days: 2, hours: h)).toIso8601String(),
            hour: h,
            minute: 0,
          ),
      ],
    ),
  ],
);

void main() {
  testWidgets('pick a time, change the service, and Continue returns them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final DateTime now = DateTime.now();
    final DateTime d0 = DateTime(now.year, now.month, now.day);
    final List<String> loaded = <String>[];
    BookingDraftModel? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              result = await showTimeSheet(
                context,
                provider: _salon,
                services: _services,
                service: _services.first,
                load: (String id, int party) async {
                  loaded.add(id);
                  return _days(d0);
                },
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // It opens on the first day with a free time, day 2.
    expect(find.text('Choose a time'), findsOneWidget);
    expect(find.text('Pick a time'), findsOneWidget);
    expect(find.text('9:00 AM'), findsOneWidget);
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Afternoon'), findsOneWidget);

    // Today is fully booked and offers the next free time.
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Fully booked on this day.'), findsOneWidget);
    await tester.tap(find.textContaining('Next free:'));
    await tester.pumpAndSettle();
    expect(find.textContaining(', 9:00 AM'), findsOneWidget);

    // Another service reloads its times and clears the pick.
    await tester.tap(find.text('Braids'));
    await tester.pumpAndSettle();
    expect(loaded, <String>['s1', 's2']);
    expect(find.text('Pick a time'), findsOneWidget);

    await tester.tap(find.text('2:00 PM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.service.id, 's2');
    expect(result!.slot.hour, 14);
    expect(result!.date, d0.add(const Duration(days: 2)));
  });
}
