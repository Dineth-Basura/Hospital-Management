import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hms_mobile/core/utils/validators.dart';
import 'package:hms_mobile/widgets/form_fields.dart';

void main() {
  test('password policy matches backend rules', () {
    expect(Validators.password('weak'), isNotNull);
    expect(Validators.password('Hospital@123'), isNull);
  });

  test('phone validation', () {
    expect(Validators.phone('+94 77 123 4567'), isNull);
    expect(Validators.phone('abc'), isNotNull);
  });

  test('typed dates accept DD/MM/YYYY and YYYY-MM-DD only', () {
    expect(DateField.parse('25/12/1990'), DateTime(1990, 12, 25));
    expect(DateField.parse('5-1-2001'), DateTime(2001, 1, 5));
    expect(DateField.parse('1990-12-25'), DateTime(1990, 12, 25));
    expect(DateField.parse('31/02/1990'), isNull); // no 31 February
    expect(DateField.parse('12/1990'), isNull);
    expect(DateField.parse('abc'), isNull);
    expect(DateField.format(DateTime(1990, 12, 25)), '25/12/1990');
  });

  testWidgets('birth date field rejects future dates and reports the parsed value', (tester) async {
    DateTime? value;
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Form(
          key: form,
          child: DateField(label: 'Date of birth *', value: null, birthDate: true, onChanged: (d) => value = d),
        ),
      ),
    ));
    final next = DateTime.now().year + 1;
    await tester.enterText(find.byType(TextFormField), '01/01/$next');
    expect(form.currentState!.validate(), isFalse);
    expect(value, isNull);
    await tester.pump();
    expect(find.text('Date of birth cannot be in the future'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '25/12/1990');
    expect(form.currentState!.validate(), isTrue);
    expect(value, DateTime(1990, 12, 25));
  });
}
