import 'package:ethio_booking/models/availability_models.dart';
import 'package:ethio_booking/widgets/availability_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a business with no open times says so instead of crashing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AvailabilitySection(
            availability: const ProviderAvailabilityModel(days: []),
            onSlotSelected: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('No open times in the next two weeks.'), findsOneWidget);
  });
}
