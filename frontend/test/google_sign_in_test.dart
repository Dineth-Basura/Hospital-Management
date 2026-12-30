import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hms_app/core/auth/auth_state.dart';
import 'package:hms_app/core/auth/auth_user.dart';
import 'package:hms_app/core/network/api_client.dart';
import 'package:hms_app/features/auth/register_page.dart';
import 'package:hms_app/services/api_services.dart';
import 'package:provider/provider.dart';

void main() {
  test('accounts have a password unless the server says otherwise', () {
    final user = {'id': 1, 'username': 'a', 'fullName': 'A B', 'role': 'PATIENT'};
    expect(AuthUser.fromJson(user).hasPassword, isTrue);
    expect(AuthUser.fromJson({...user, 'hasPassword': false}).hasPassword, isFalse);
  });

  testWidgets('registration after Google keeps the email fixed and asks for no password', (t) async {
    t.view.physicalSize = const Size(700, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = ApiClient();
    final auth = AuthState(api);
    await t.pumpWidget(MultiProvider(
      providers: [
        Provider<Services>.value(value: Services(api)),
        ChangeNotifierProvider<AuthState>.value(value: auth),
      ],
      child: const MaterialApp(home: RegisterPage()),
    ));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Username *'), findsOneWidget);

    auth.setPendingGoogle(
        const PendingGoogle(credential: 'token', email: 'someone@gmail.com', firstName: 'Some', lastName: 'One'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Username *'), findsNothing);
    expect(find.text('Password *'), findsNothing);
    expect(find.text('Some'), findsOneWidget);
    expect(t.widget<TextFormField>(find.widgetWithText(TextFormField, 'Email (from Google)')).enabled, isFalse);

    await t.pumpWidget(const SizedBox());
    expect(auth.pendingGoogle, isNull);
    expect(t.takeException(), isNull);
  });
}
