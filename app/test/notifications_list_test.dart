import 'package:ethio_booking/models/notification_model.dart';
import 'package:ethio_booking/screens/notifications_screen.dart';
import 'package:ethio_booking/services/notification_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime(2026, 12, 13, 15);

class _FakeApi implements NotificationApi {
  _FakeApi(this.items);

  final List<AppNotification> items;
  final List<String> marked = <String>[];
  bool allMarked = false;

  @override
  Future<NotificationList> listMine() async =>
      NotificationList(items: items, unreadCount: 0);

  @override
  Future<void> markRead(String id) async => marked.add(id);

  @override
  Future<void> markAllRead() async => allMarked = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppNotification _n(String id, DateTime at, {bool read = false}) =>
    AppNotification(
      id: id,
      type: 'BOOKING_CONFIRMED',
      title: 'Booking $id confirmed',
      body: 'See you soon.',
      createdAt: at,
      readAt: read ? at : null,
    );

void main() {
  test('times and groups read the way people say them', () {
    expect(noticeGroup(DateTime(2026, 12, 13, 9), _now), 'Today');
    expect(noticeGroup(DateTime(2026, 12, 12, 9), _now), 'Yesterday');
    expect(noticeGroup(DateTime(2026, 12, 2, 9), _now), 'Earlier');
    expect(noticeTime(DateTime(2026, 12, 13, 14, 48), _now), '12 min');
    expect(noticeTime(DateTime(2026, 12, 13, 11), _now), '4 h');
    expect(noticeTime(DateTime(2026, 12, 12, 14, 30), _now), '14:30');
    expect(noticeTime(DateTime(2026, 12, 2, 9), _now), '2 Dec');
  });

  testWidgets('notices are grouped by day and open as read', (tester) async {
    final _FakeApi api = _FakeApi(<AppNotification>[
      _n('a', DateTime(2026, 12, 13, 14)),
      _n('b', DateTime(2026, 12, 12, 10), read: true),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(api: api, now: () => _now),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);

    await tester.tap(find.text('Booking a confirmed'));
    await tester.pumpAndSettle();
    expect(api.marked, <String>['a']);
    // Nothing unread is left, so "Mark all read" goes.
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('an empty list says what will appear', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          api: _FakeApi(<AppNotification>[]),
          now: () => _now,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Nothing yet'), findsOneWidget);
  });
}
