import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/review_model.dart';
import 'package:flutter_test/flutter_test.dart';

// Shapes copied from the backend (reviews/schemas.ts, bookings/schemas.ts).
Map<String, dynamic> _booking({
  required bool canReview,
  Map<String, dynamic>? review,
}) => {
  'id': 'b1',
  'reference': 'BE-7KQ2MX',
  'status': 'completed',
  'scheduledAt': '2026-12-07T07:30:00.000Z',
  'priceETB': 250,
  'notes': null,
  'provider': {'id': 'p1', 'name': 'Abebe Barber', 'location': 'Bole'},
  'service': {'id': 's1', 'name': 'Haircut', 'durationMinutes': 30},
  'guestName': null,
  'guestPhone': null,
  'canReview': canReview,
  'review': review,
};

void main() {
  test('a review from the server', () {
    final review = ReviewModel.fromApi({
      'id': 'r1',
      'authorName': 'Selam T.',
      'rating': 4,
      'comment': 'Clean and fast',
      'reply': 'Thank you!',
      'createdAt': '2026-12-08T09:00:00.000Z',
    });
    expect(review.authorName, 'Selam T.');
    expect(review.rating, 4);
    expect(review.comment, 'Clean and fast');
    expect(review.reply, 'Thank you!');
    // The server only accepts reviews from completed visits.
    expect(review.isVerifiedCustomer, isTrue);
  });

  test('stars only: no comment, no reply', () {
    final review = ReviewModel.fromApi({
      'id': 'r1',
      'authorName': 'Customer',
      'rating': 5,
      'comment': null,
      'reply': null,
      'createdAt': '2026-12-08T09:00:00.000Z',
    });
    expect(review.comment, '');
    expect(review.reply, isNull);
  });

  test('a completed booking that can still be rated', () {
    final booking = CustomerBookingModel.fromApi(_booking(canReview: true));
    expect(booking.canReview, isTrue);
    expect(booking.myRating, isNull);
  });

  test('a booking already rated shows its stars', () {
    final booking = CustomerBookingModel.fromApi(
      _booking(canReview: false, review: {'rating': 4, 'comment': 'Good'}),
    );
    expect(booking.canReview, isFalse);
    expect(booking.myRating, 4);
  });
}
