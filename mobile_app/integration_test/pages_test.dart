import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hms_mobile/core/auth/auth_state.dart';
import 'package:hms_mobile/core/auth/role.dart';
import 'package:hms_mobile/core/config.dart';
import 'package:hms_mobile/core/network/api_client.dart';
import 'package:hms_mobile/core/router/navigation.dart';
import 'package:hms_mobile/main.dart' as app;
import 'package:hms_mobile/services/api_services.dart';
import 'package:hms_mobile/widgets/common.dart';
import 'package:hms_mobile/widgets/pdf_viewer.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

/// Signs in as every role on a running HMS server with demo data and opens every page the role has. Fails on layout
/// errors and on pages that cannot load their data. It creates a patient account, so use a test database:
///
///   flutter test integration_test -d emulator-5554 --dart-define=HMS_SERVER=http://10.0.2.2:8090
const _password = 'Hospital@123';

const _users = {
  Role.admin: 'admin',
  Role.doctor: 'dr.perera',
  Role.nurse: 'nurse.dilani',
  Role.receptionist: 'reception',
  Role.labStaff: 'lab.tech',
  Role.pharmacist: 'pharmacist',
  Role.accountant: 'accountant',
};

const _portal = [
  '/portal', '/portal/appointments', '/portal/lab-results', '/portal/payments', '/portal/prescriptions',
  '/portal/documents', '/portal/invoices', '/portal/profile', '/donate',
];

Future<void> _wait(WidgetTester t, bool Function() ready, String what) async {
  for (var i = 0; i < 150; i++) {
    await t.pump(const Duration(milliseconds: 100));
    if (ready()) return;
  }
  fail('Timed out: $what');
}

void main() {
  // Draw every frame, as in normal use, so animations and pictures finish.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  BuildContext root() => rootNavigatorKey.currentContext!;
  AuthState auth() => root().read<AuthState>();

  Future<void> open(WidgetTester t, String who, String path) async {
    GoRouter.of(root()).go(path);
    await t.pump(const Duration(milliseconds: 400));
    await _wait(t, () => find.byType(Skeleton).evaluate().isEmpty && find.byType(LoadingView).evaluate().isEmpty,
        '$who $path keeps loading');
    await t.pump(const Duration(milliseconds: 900));
    debugPrint('PAGE $who $path');
    await t.pump(const Duration(milliseconds: 700));
    expect(t.takeException(), isNull, reason: '$who $path');
    expect(find.byType(ErrorState), findsNothing, reason: '$who $path shows an error');
  }

  testWidgets('every page opens for every role', (t) async {
    app.main();
    await _wait(t, () => rootNavigatorKey.currentContext != null, 'start');
    await _wait(t, () => auth().status != AuthStatus.unknown, 'server check');
    expect(auth().status, isNot(AuthStatus.offline), reason: 'No server at ${AppConfig.defaultServer}');
    if (auth().isAuthenticated) await auth().logout();

    for (final p in ['/', '/login', '/register', '/server', '/donate']) {
      await open(t, 'visitor', p);
    }

    for (final MapEntry(key: role, value: username) in _users.entries) {
      await auth().login(username, _password);
      for (final item in itemsFor(role)) {
        await open(t, username, item.path);
      }
      if (canAccess(role, '/app/patients/1')) await open(t, username, '/app/patients/1');
      if (role == Role.doctor) await open(t, username, '/app/consultation?patientId=1');
      if (canAccess(role, '/app/billing/new')) await open(t, username, '/app/billing/new?patientId=1');
      await auth().logout();
      await t.pump(const Duration(seconds: 1));
    }

    // A new patient, as registered from the phone.
    final id = '${DateTime.now().millisecondsSinceEpoch}';
    await Services(root().read<ApiClient>()).registration.registerPatient({
      'firstName': 'Mobile', 'lastName': 'Tester', 'dateOfBirth': '1995-04-12', 'gender': 'FEMALE',
      'phone': '07${id.substring(id.length - 8)}', 'email': 'm$id@example.com', 'username': 'm$id',
      'password': _password, 'confirmPassword': _password,
    });
    await auth().login('m$id', _password);
    for (final p in _portal) {
      await open(t, 'patient', p);
    }
    await auth().logout();
  }, timeout: const Timeout(Duration(minutes: 15)));
}
