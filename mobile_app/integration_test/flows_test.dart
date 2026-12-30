import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hms_mobile/core/auth/auth_state.dart';
import 'package:hms_mobile/core/network/api_client.dart';
import 'package:hms_mobile/features/payments/checkout_page.dart';
import 'package:hms_mobile/main.dart' as app;
import 'package:hms_mobile/services/api_services.dart';
import 'package:hms_mobile/widgets/pdf_viewer.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

/// Phone-specific flows on a running HMS server (see pages_test.dart for how to run): booking and paying at reception,
/// the back button, the PayHere page, the PDF viewer and restoring a session.
const _password = 'Hospital@123';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  BuildContext root() => rootNavigatorKey.currentContext!;
  AuthState auth() => root().read<AuthState>();
  String location() => GoRouter.of(root()).state.uri.toString();

  Future<void> until(WidgetTester t, bool Function() ready, String what) async {
    for (var i = 0; i < 200; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (ready()) return;
    }
    fail('Timed out: $what (at ${location()})');
  }

  Future<void> see(WidgetTester t, Finder f) async {
    await until(t, () => f.evaluate().isNotEmpty, '$f');
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await see(t, f);
    await t.ensureVisible(f.first);
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(f.first);
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 900));
  }

  testWidgets('patient books, pays at reception, reads a PDF and comes back later', (t) async {
    app.main();
    await until(t, () => rootNavigatorKey.currentContext != null && auth().status != AuthStatus.unknown, 'start');
    if (auth().isAuthenticated) await auth().logout();

    final id = '${DateTime.now().millisecondsSinceEpoch}';
    final services = Services(root().read<ApiClient>());
    await services.registration.registerPatient({
      'firstName': 'Flow', 'lastName': 'Tester', 'dateOfBirth': '1990-01-20', 'gender': 'MALE',
      'phone': '07${id.substring(id.length - 8)}', 'email': 'f$id@example.com', 'username': 'f$id',
      'password': _password, 'confirmPassword': _password,
    });

    // Home page -> sign in -> booking form.
    await tap(t, find.text('Book appointment'));
    await see(t, find.text('Welcome back'));
    await t.enterText(find.byType(TextFormField).at(0), 'f$id');
    await t.enterText(find.byType(TextFormField).at(1), _password);
    await tap(t, find.widgetWithText(FilledButton, 'Sign in'));
    await see(t, find.text('Book an appointment'));
    await tap(t, find.byType(DropdownButtonFormField<Map<String, dynamic>>));
    await tap(t, find.textContaining('Dr. ').last);
    await until(t, () => find.byWidgetPredicate((w) => w is ChoiceChip && w.onSelected != null).evaluate().isNotEmpty, 'free time');
    await tap(t, find.byWidgetPredicate((w) => w is ChoiceChip && w.onSelected != null));
    await tap(t, find.widgetWithText(FilledButton, 'Continue'));
    await see(t, find.text('Pay to book your time'));
    await tap(t, find.text('Pay at reception'));
    await tap(t, find.widgetWithText(FilledButton, 'Continue'));
    await see(t, find.text('Show this code at reception'));
    debugPrint('PAGE flow cash-code');
    await t.pump(const Duration(seconds: 1));
    final payment = (await services.portal.payments()).single;
    expect(payment.method, 'CASH');

    // Back: payment -> appointments -> home.
    expect(location(), startsWith('/portal/payments/'));
    await back(t);
    expect(location(), '/portal/appointments');
    expect(find.text('Book an appointment'), findsNothing);
    await back(t);
    expect(location(), '/portal');

    // More menu.
    await tap(t, find.text('More'));
    await see(t, find.text('Prescriptions'));
    debugPrint('PAGE flow more-menu');
    await t.pump(const Duration(seconds: 1));
    await tap(t, find.text('Documents'));
    expect(location(), '/portal/documents');
    await back(t);
    expect(location(), '/portal');

    // Saving the server address restores the session, as a later start of the app does.
    GoRouter.of(root()).go('/server');
    await tap(t, find.text('Test and save'));
    await until(t, () => auth().isAuthenticated && location() == '/portal', 'session restored');
    await t.pump(const Duration(seconds: 1));

    // PayHere sends the person back to the hospital server: the page closes by itself.
    final server = root().read<ApiClient>().server;
    for (final (path, end) in [('cancel', CheckoutEnd.cancelled), ('return', CheckoutEnd.returned)]) {
      CheckoutEnd? result;
      Navigator.of(root()).push(MaterialPageRoute<CheckoutEnd>(
          builder: (_) => CheckoutPage(url: Uri.parse('$server/pay/$path?order_id=${payment.orderId}')))).then((r) => result = r);
      await until(t, () => result != null, 'checkout closes after $path');
      expect(result, end);
    }

    // Signing out closes an open PDF.
    showPdf('test', (f) async {
      final doc = pw.Document()..addPage(pw.Page(pageFormat: f, build: (_) => pw.Text('Lab report')));
      return doc.save();
    });
    await see(t, find.byType(PdfPreview));
    await t.pump(const Duration(seconds: 3));
    debugPrint('PAGE flow pdf');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('This PDF cannot be shown.'), findsNothing);
    await auth().logout(reason: 'Test');
    await until(t, () => find.byType(PdfPreview).evaluate().isEmpty, 'PDF closed');
    await see(t, find.text('Welcome back'));

    // Donation through PayHere, left before paying.
    GoRouter.of(root()).go('/donate');
    await tap(t, find.textContaining('Donate LKR'));
    await see(t, find.byType(CheckoutPage));
    await t.pump(const Duration(seconds: 4));
    debugPrint('PAGE flow payhere');
    await t.pump(const Duration(seconds: 1));
    await back(t);
    await tap(t, find.widgetWithText(FilledButton, 'Leave'));
    await until(t, () => location().startsWith('/donate/thanks/'), 'donation status');
    await tap(t, find.text('Simulate sandbox payment'));
    await see(t, find.textContaining('Thank you'));
    debugPrint('PAGE flow donation-thanks');
    await t.pump(const Duration(seconds: 1));
    await back(t);
    expect(location(), '/');
    expect(t.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 6)));
}
