import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hms_app/features/landing/android_app.dart';

Future<void> _pump(WidgetTester t, String address) async {
  t.view.physicalSize = const Size(360, 740);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: AndroidAppDialog(serverAddress: address))));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('shows the address a phone can use', (t) async {
    await _pump(t, 'http://192.168.1.20:8080');
    expect(find.text('http://192.168.1.20:8080'), findsOneWidget);
    expect(find.byTooltip('Copy address'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a hosted website asks for no Wi-Fi', (t) async {
    await _pump(t, 'https://hms.example.com');
    expect(find.textContaining('Wi-Fi'), findsNothing);
    expect(find.textContaining('Only if it cannot reach'), findsOneWidget);
    expect(find.text('https://hms.example.com'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('never tells a phone to use localhost', (t) async {
    await _pump(t, 'http://localhost:8080');
    expect(find.textContaining('localhost'), findsNothing);
    expect(find.textContaining('Ask the hospital for it'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
