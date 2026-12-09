import 'package:ethio_booking/models/review_model.dart';
import 'package:ethio_booking/screens/provider_reviews_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ReviewModel _review(String id, {String? reply}) => ReviewModel(
  id: id,
  authorName: 'Selam T.',
  rating: 4,
  comment: 'Comment $id',
  createdAt: DateTime(2026, 12, 8),
  isVerifiedCustomer: true,
  reply: reply,
);

void main() {
  testWidgets('Reply shows only where the business has not replied', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProviderReviewsScreen(
          loadReviews: () async => [
            _review('a'),
            _review('b', reply: 'Thanks'),
          ],
          onReply: (_, _) async => _review('x'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Comment a'), findsOneWidget);
    expect(find.text('Comment b'), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
  });

  testWidgets('a reply is sent and shown', (tester) async {
    String? sentFor;
    String? sentText;
    await tester.pumpWidget(
      MaterialApp(
        home: ProviderReviewsScreen(
          loadReviews: () async => [_review('a')],
          onReply: (id, text) async {
            sentFor = id;
            sentText = text;
            return _review(id, reply: text);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  See you soon  ');
    await tester.pump();
    await tester.tap(find.text('Post reply'));
    await tester.pumpAndSettle();
    expect(sentFor, 'a');
    expect(sentText, 'See you soon');
    expect(find.text('See you soon'), findsOneWidget);
    expect(find.text('Reply'), findsNothing);
  });

  testWidgets('no reviews yet says so', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProviderReviewsScreen(
          loadReviews: () async => const <ReviewModel>[],
          onReply: (_, _) async => _review('x'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No reviews yet'), findsOneWidget);
  });
}
