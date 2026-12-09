import 'package:ethio_booking/models/review_model.dart';
import 'package:ethio_booking/widgets/reviews_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ReviewModel _review({String comment = '', String? reply}) => ReviewModel(
  id: 'r1',
  authorName: 'Selam T.',
  rating: 5,
  comment: comment,
  createdAt: DateTime(2026, 12, 8),
  isVerifiedCustomer: true,
  reply: reply,
);

Future<void> _show(WidgetTester tester, ReviewModel review) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReviewsSection(rating: 5, reviewCount: 1, reviews: [review]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("shows the business's reply under the review", (tester) async {
    await _show(tester, _review(comment: 'Great', reply: 'Thank you!'));
    expect(find.text('Great'), findsOneWidget);
    expect(find.text('Thank you!'), findsOneWidget);
    expect(find.text('Reply from the business'), findsOneWidget);
  });

  testWidgets('stars only: no empty comment line, no reply block', (
    tester,
  ) async {
    await _show(tester, _review());
    expect(find.text('Reply from the business'), findsNothing);
    expect(find.text('Selam T.'), findsOneWidget);
  });
}
