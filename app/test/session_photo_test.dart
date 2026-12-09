import 'package:ethio_booking/models/auth_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const session = AuthSession(
    userId: 'u1',
    phoneNumber: '+251911223344',
    accountType: AccountType.customer,
    photoPath: 'http://x/uploads/a.webp',
  );

  test('a new photo replaces the old one', () {
    expect(
      session.copyWith(photoPath: 'http://x/uploads/b.webp').photoPath,
      'http://x/uploads/b.webp',
    );
  });

  test('removing the photo clears it', () {
    expect(session.copyWith(clearPhoto: true).photoPath, isNull);
  });
}
