import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hms_mobile/core/auth/role.dart';
import 'package:hms_mobile/core/router/back_history.dart';
import 'package:hms_mobile/core/router/navigation.dart';
import 'package:hms_mobile/core/server_settings.dart';
import 'package:hms_mobile/features/payments/checkout_page.dart';
import 'package:hms_mobile/widgets/app_shell.dart';
import 'package:hms_mobile/widgets/common.dart';
import 'package:hms_mobile/widgets/feedback.dart';
import 'package:hms_mobile/widgets/form_fields.dart';

void main() {
  group('server address', () {
    test('short addresses are completed', () {
      expect(ServerSettings.normalise(' 192.168.1.20:8080 '), 'http://192.168.1.20:8080');
      expect(ServerSettings.normalise('http://10.0.2.2:8080/'), 'http://10.0.2.2:8080');
      expect(ServerSettings.normalise('https://hms.example.com/app'), 'https://hms.example.com');
      expect(ServerSettings.normalise('hms.example.com'), 'https://hms.example.com');
    });

    test('plain http is refused outside the local network', () {
      for (final bad in ['http://hms.example.com', 'http://8.8.8.8:8080', 'http://172.32.0.1', 'ftp://10.0.0.1', '', 'http://a@10.0.0.1']) {
        expect(() => ServerSettings.normalise(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('back button', () {
    BackHistory history() => BackHistory(home: '/app/dashboard', tabs: {'/app/dashboard', '/app/patients', '/app/lab'});

    test('returns through the visited pages and leaves only from home', () {
      final h = history()..visit(Uri.parse('/app/dashboard'));
      expect(h.atHome, isTrue);
      h
        ..visit(Uri.parse('/app/lab?status=REQUESTED'))
        ..visit(Uri.parse('/app/patients/5'));
      expect(h.previous, '/app/lab?status=REQUESTED');
      h.visit(Uri.parse(h.previous));
      expect(h.previous, '/app/dashboard');
      h.visit(Uri.parse(h.previous));
      expect(h.atHome, isTrue);
    });

    test('coming back does not open a form again', () {
      final h = history()
        ..visit(Uri.parse('/app/patients?new=1&q=a'))
        ..visit(Uri.parse('/app/patients/5'));
      expect(h.previous, '/app/patients?q=a');
    });

    test('a page opened directly still leads home', () {
      final h = history()..visit(Uri.parse('/app/patients/5'));
      expect(h.atHome, isFalse);
      expect(h.previous, '/app/dashboard');
    });

    test('a changed filter is not a new step', () {
      final h = history()
        ..visit(Uri.parse('/app/dashboard'))
        ..visit(Uri.parse('/app/audit'))
        ..visit(Uri.parse('/app/audit?user=1'));
      expect(h.previous, '/app/dashboard');
    });
  });

  test('every bottom tab is a page the role may open', () {
    for (final role in Role.staff) {
      final tabs = AppShell.tabsFor(role);
      expect(tabs, hasLength(4));
      for (final t in tabs) {
        expect(canAccess(role, t), isTrue, reason: '$role $t');
      }
    }
  });

  test('PayHere checkout ends only on the return pages of the hospital server', () {
    CheckoutEnd? end(String u) => CheckoutPage.endOf(Uri.parse(u));
    expect(end('http://localhost:8080/pay/return?order_id=A'), CheckoutEnd.returned);
    expect(end('http://10.0.2.2:8080/pay/cancel?order_id=A'), CheckoutEnd.cancelled);
    expect(end('http://localhost:8080/#/donate/thanks/x?cancelled=1'), CheckoutEnd.cancelled);
    expect(end('https://sandbox.payhere.lk/pay/checkout'), isNull);
    expect(end('https://sandbox.payhere.lk/pay/return'), isNull);
    expect(end('http://10.0.2.2:8080/pay/TOKEN'), isNull);
  });

  testWidgets('unsaved work is asked about before leaving', (t) async {
    var allow = false;
    LeaveGuard.ask = () async => allow;
    addTearDown(() => LeaveGuard.ask = null);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (c, _) => TextButton(onPressed: () => LeaveGuard.go(c, '/next'), child: const Text('leave'))),
      GoRoute(path: '/next', builder: (_, _) => const Text('next page')),
    ]);
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    await t.tap(find.text('leave'));
    await t.pumpAndSettle();
    expect(find.text('next page'), findsNothing);
    allow = true;
    await t.tap(find.text('leave'));
    await t.pumpAndSettle();
    expect(find.text('next page'), findsOneWidget);
  });

  testWidgets('a date set by the page shows in the field without a build error', (t) async {
    DateTime? value;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Form(
          child: LayoutBuilder(
            builder: (_, _) => StatefulBuilder(builder: (_, s) {
              set = s;
              return DateField(label: 'Date', value: value, onChanged: (_) {});
            }),
          ),
        ),
      ),
    ));
    set(() => value = DateTime(2026, 12, 28));
    await t.pump();
    await t.pump();
    expect(find.text('28/12/2026'), findsOneWidget);
  });

  testWidgets('a failed page shows its own message', (t) async {
    await t.pumpWidget(const MaterialApp(home: ErrorState(error: UserMessage('The payment page could not be opened.'))));
    expect(find.text('The payment page could not be opened.'), findsOneWidget);
  });
}
