import 'package:ethio_booking/widgets/report_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a review can be reported with a reason', (tester) async {
    final List<(String, String)> sent = <(String, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportReviewButton(
            reviewId: 'r1',
            send: (id, reason) async => sent.add((id, reason)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    expect(find.text("What's wrong with this review?"), findsOneWidget);
    await tester.tap(find.text('Spam or fake'));
    await tester.pumpAndSettle();
    expect(sent, <(String, String)>[('r1', 'Spam or fake')]);
    expect(find.textContaining("We'll look at it"), findsOneWidget);
  });
}
