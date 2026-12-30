import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hms_mobile/core/network/api_client.dart';
import 'package:hms_mobile/features/donations/donate_page.dart';
import 'package:hms_mobile/features/portal/portal_pages.dart';
import 'package:hms_mobile/features/portal/portal_payments.dart';
import 'package:hms_mobile/services/api_services.dart';
import 'package:provider/provider.dart';

const _settings = {
  'purposes': ['General fund'], 'minAmount': 100, 'currency': 'LKR', 'onlineAvailable': true, 'sandbox': true, //
  'bankDetails': 'Bank', 'configured': true, 'holdMinutes': 15, 'cashHoldHours': 24,
};
const _waiting = {
  'id': 9, 'orderId': 'CASH-ABC2345', 'purpose': 'INVOICE', 'description': 'Invoice INV-1', 'amount': 750, //
  'method': 'CASH', 'status': 'PENDING_VERIFICATION', 'invoiceId': 40, 'labTestIds': <int>[], 'checkoutOpened': false,
};

Map<String, dynamic> _invoice(int id, String status, double balance) => {
      'id': id, 'invoiceNo': 'INV-$id', 'patientId': 1, 'patientNo': 'P1', 'patientName': 'A B', 'status': status, //
      'total': 750, 'paidAmount': 750 - balance, 'balance': balance, 'createdAt': '2026-12-31T00:00:00Z',
    };

class _FakeApi extends ApiClient {
  final posts = <(String, Object?)>[];

  @override
  Future<T> get<T>(String path, {Map<String, dynamic>? query}) async => switch (path) {
        '/public/donations/settings' || '/portal/payments/settings' => _settings,
        '/portal/invoices' => {
            'content': [_invoice(40, 'UNPAID', 750), _invoice(41, 'PAID', 0), _invoice(42, 'CANCELLED', 750)],
            'page': 0, 'size': 100, 'totalElements': 3, 'totalPages': 1, //
          },
        _ => _donation,
      } as T;

  Map<String, dynamic> get _donation => {
        'token': 't', 'reference': 'CASH-ABC2345', 'purpose': 'General fund', 'amount': 1000, 'currency': 'LKR', //
        'method': 'CASH', 'status': 'PENDING_VERIFICATION', 'simulateAvailable': false,
      };

  @override
  Future<T> post<T>(String path, {Object? body, bool noAuth = false, Map<String, dynamic>? query, Duration? timeout}) async {
    posts.add((path, body));
    return (path.startsWith('/portal') ? _waiting : _donation) as T;
  }
}

Future<_FakeApi> _pump(WidgetTester t, String start) async {
  t.view.physicalSize = const Size(400, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi();
  final router = GoRouter(initialLocation: start, routes: [
    GoRoute(path: '/donate', builder: (_, _) => const DonatePage()),
    GoRoute(path: '/donate/thanks/:t', builder: (_, s) => DonationThanksPage(token: s.pathParameters['t']!)),
    GoRoute(path: '/portal/invoices', builder: (_, _) => const Scaffold(body: PortalInvoicesPage())),
    GoRoute(path: '/portal/payments/:id', builder: (_, s) => Text('payment ${s.pathParameters['id']}')),
  ]);
  await t.pumpWidget(MultiProvider(
    providers: [Provider<ApiClient>.value(value: api), Provider<Services>(create: (_) => Services(api))],
    child: MaterialApp.router(routerConfig: router),
  ));
  await t.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('a donation in cash gives a code and waits for approval', (t) async {
    final api = await _pump(t, '/donate');
    await t.tap(find.text('Pay at reception'));
    await t.pumpAndSettle();
    expect(find.textContaining('once reception has approved', findRichText: true), findsOneWidget);
    await t.tap(find.textContaining('Donate LKR'));
    await t.pumpAndSettle();
    expect(api.posts.single.$1, '/public/donations');
    expect((api.posts.single.$2 as Map)['method'], 'CASH');
    expect(find.text('Thank you! Please pay at reception'), findsOneWidget);
    expect(find.text('CASH-ABC2345'), findsWidgets);
    expect(find.text('Download receipt'), findsNothing);
  });

  testWidgets('only an invoice with money owed can be paid, and only in cash', (t) async {
    final api = await _pump(t, '/portal/invoices');
    expect(find.text('Pay in cash'), findsOneWidget);
    await t.tap(find.text('Pay in cash'));
    await t.pumpAndSettle();
    expect(find.text('Pay at reception'), findsOneWidget);
    expect(find.text('Pay online now'), findsNothing);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(api.posts.single.$1, '/portal/invoices/40/pay-cash');
    expect(find.text('payment 9'), findsOneWidget);
  });

  testWidgets('a waiting invoice payment shows the code', (t) async {
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(Provider<Services>(
        create: (_) => Services(_WaitingApi()), child: const MaterialApp(home: Scaffold(body: PortalPaymentPage(id: 9)))));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('CASH-ABC2345'), findsWidgets);
    expect(find.textContaining('invoice is marked as paid'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stops the refresh timer
  });
}

class _WaitingApi extends ApiClient {
  @override
  Future<T> get<T>(String path, {Map<String, dynamic>? query}) async => _waiting as T;
}
