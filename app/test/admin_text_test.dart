import 'package:ethio_booking/models/admin_text.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/design_system/bota_icons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 9, 12);

  group('admin activity reads as a sentence', () {
    String say(String action, DateTime at) => describeActivity({
      'adminName': 'Hanna',
      'action': action,
      'entityType': 'X',
      'createdAt': at.toIso8601String(),
    }, now: now);

    test('each action the server records', () {
      final at = now.subtract(const Duration(minutes: 5));
      expect(
        say('USER_SUSPENDED', at),
        'Hanna suspended an account · 5 min ago',
      );
      expect(
        say('USER_REACTIVATED', at),
        'Hanna restored an account · 5 min ago',
      );
      expect(
        say('BUSINESS_STATUS_CHANGED', at),
        "Hanna changed a business's status · 5 min ago",
      );
      expect(say('CATEGORY_CREATED', at), 'Hanna added a category · 5 min ago');
      expect(
        say('CATEGORY_UPDATED', at),
        'Hanna edited a category · 5 min ago',
      );
    });

    test('an action this app version does not know still reads', () {
      expect(say('SOMETHING_NEW', now), 'Hanna: something new · just now');
    });

    test('times', () {
      expect(
        say('USER_SUSPENDED', now.subtract(const Duration(hours: 3))),
        endsWith('3 h ago'),
      );
      expect(
        say('USER_SUSPENDED', now.subtract(const Duration(days: 2))),
        endsWith('2 d ago'),
      );
    });

    test('an admin without a name', () {
      expect(
        describeActivity({
          'adminName': '',
          'action': 'CATEGORY_CREATED',
          'createdAt': now.toIso8601String(),
        }, now: now),
        'An admin added a category · just now',
      );
    });
  });

  test('weekdays are numbered from Sunday, as on the server', () {
    expect(weekdayName(0), 'Sun');
    expect(weekdayName(1), 'Mon');
    expect(weekdayName(6), 'Sat');
    expect(weekdayName(9), 'Day 9');
  });

  test('admins pick from the icons customers actually see', () {
    expect(CategoryModel.iconKeys, contains('barber'));
    expect(CategoryModel.iconFor('barber'), BotaIcons.scissors);
    expect(CategoryModel.iconFor('🏷️'), BotaIcons.storefrontFill);
  });
}
