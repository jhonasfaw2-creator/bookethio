import 'package:ethio_booking/models/auth_models.dart';
import 'package:ethio_booking/models/customer_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the profile shows the signed-in person, not the sample customer', () {
    final customer = CustomerModel.fromSession(
      const AuthSession(
        userId: 'u1',
        phoneNumber: '+251911000010',
        accountType: AccountType.customer,
        displayName: 'Selam',
      ),
    );
    expect(customer.name, 'Selam');
    expect(customer.phone, '+251911000010');
  });

  test('a session without a name falls back to the phone number', () {
    final customer = CustomerModel.fromSession(
      const AuthSession(
        userId: 'u1',
        phoneNumber: '+251911000010',
        accountType: AccountType.customer,
      ),
    );
    expect(customer.name, '+251911000010');
  });
}
