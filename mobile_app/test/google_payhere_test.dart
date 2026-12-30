import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:hms_mobile/core/auth/google_sign_in_service.dart';
import 'package:hms_mobile/features/payments/checkout_page.dart';

void main() {
  test('closing the Google account chooser is not an error, a missing setup is', () {
    expect(GoogleSignInService.messageFor(GoogleSignInExceptionCode.canceled), isNull);
    expect(GoogleSignInService.messageFor(GoogleSignInExceptionCode.canceled, '[16] Account reauth failed.'),
        contains('not set up'));
    expect(GoogleSignInService.messageFor(GoogleSignInExceptionCode.clientConfigurationError), contains('not set up'));
    expect(GoogleSignInService.messageFor(GoogleSignInExceptionCode.unknownError), contains('did not finish'));
  });

  test('a PayHere outage is named as one, other pages are shown as they are', () {
    final payHere = Uri.parse('https://sandbox.payhere.lk/pay/checkout');
    expect(CheckoutPage.outageMessage(payHere, 522), contains('PayHere is not available'));
    expect(CheckoutPage.outageMessage(payHere, 404), isNull);
    expect(CheckoutPage.outageMessage(Uri.parse('http://10.0.2.2:8080/pay/x'), 500), contains('hospital server'));
    expect(CheckoutPage.outageMessage(Uri.parse('http://10.0.2.2:8080/pay/x'), 410), isNull);
  });
}
