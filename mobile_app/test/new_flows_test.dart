import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hms_mobile/core/auth/role.dart';
import 'package:hms_mobile/core/router/navigation.dart';
import 'package:hms_mobile/core/utils/csv.dart';
import 'package:hms_mobile/core/utils/formatters.dart';
import 'package:hms_mobile/models/models.dart';
import 'package:hms_mobile/widgets/assistant.dart';
import 'package:hms_mobile/widgets/light_markdown.dart';

AssistantChat _chat({bool available = true, Future<String> Function(String, List<Map<String, dynamic>>)? ask}) => AssistantChat(
      owner: 'x',
      intro: 'Hello',
      status: () async => AssistantStatus({
        'available': available,
        'examples': ['Show unpaid invoices'],
        'message': available ? null : 'AI assistant is not configured.',
      }),
      ask: ask ?? (q, h) async => 'You have **2** unpaid invoices',
    );

Future<void> _pump(WidgetTester t, AssistantChat c, {double width = 360}) async {
  t.view.physicalSize = Size(width, 740);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: AssistantPanel(chat: c))));
  await t.pumpAndSettle();
}

void main() {
  test('statuses read like plain sentences', () {
    expect(Fmt.enumLabel('PENDING_DOCTOR_APPROVAL'), 'Waiting for doctor');
    expect(Fmt.enumLabel('PENDING_VERIFICATION'), 'Waiting for approval');
    expect(Fmt.enumLabel('SCHEDULED'), 'Confirmed');
  });

  test('money pages are only in the menus of the people who need them', () {
    Set<Role> roles(String path) => navItems.firstWhere((n) => n.path == path).roles;
    expect(roles('/app/donations'), {Role.admin, Role.accountant});
    expect(roles('/app/payments'), {Role.admin, Role.accountant, Role.receptionist});
  });

  test('exported text cannot run as a spreadsheet formula', () {
    expect(toCsv([['=HYPERLINK("x")', '-25.50', 'a "b"']]), '"\'=HYPERLINK(""x"")","-25.50","a ""b"""');
  });

  testWidgets('assistant: example question, answer and follow-up history', (t) async {
    final asked = <(String, int)>[];
    final chat = _chat(ask: (q, h) async {
      asked.add((q, h.length));
      return 'You have **2** unpaid invoices';
    });
    await _pump(t, chat);
    await t.tap(find.text('Show unpaid invoices'));
    await t.pumpAndSettle();
    expect(find.textContaining('unpaid invoices', findRichText: true), findsWidgets);
    expect(find.text('Copy'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'and last month?');
    await t.tap(find.byTooltip('Send'));
    await t.pumpAndSettle();
    expect(asked, [('Show unpaid invoices', 0), ('and last month?', 2)]);
    await t.tap(find.text('Clear'));
    await t.pumpAndSettle();
    expect(chat.messages, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('assistant: says when it is not configured and hides the question box', (t) async {
    await _pump(t, _chat(available: false));
    expect(find.text('AI assistant is not configured.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('assistant: a failed answer is shown and not sent back as history', (t) async {
    final chat = _chat(ask: (q, h) async => throw Exception('x'));
    await _pump(t, chat);
    await t.enterText(find.byType(TextField), 'hi');
    await t.tap(find.byTooltip('Send'));
    await t.pumpAndSettle();
    expect(find.textContaining('Something went wrong', findRichText: true), findsOneWidget);
    expect(chat.history, hasLength(1));
  });

  testWidgets('markdown: wide tables scroll instead of overflowing', (t) async {
    t.view.physicalSize = const Size(320, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: LightMarkdown('### Invoices\n| Invoice number | Patient name | Amount owed | Date of invoice |\n|---|---|---|---|\n'
                '| INV-1 | A very long patient name here | 2,500.00 | 2026-12-12 |\n\n- **One**\n1. Two\nprice ** odd'))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.textContaining('price ** odd', findRichText: true), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
