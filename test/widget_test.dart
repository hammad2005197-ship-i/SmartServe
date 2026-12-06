import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_serve/utils/formatters.dart';
import 'package:smart_serve/utils/validators.dart';
import 'package:smart_serve/widgets/loading_button.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email('a@b.com'), isNull);
      expect(Validators.email('wrong'), isNotNull);
    });
    test('Pakistani phone', () {
      expect(Validators.phone('03001234567'), isNull);
      expect(Validators.phone('+923001234567'), isNull);
      expect(Validators.phone('12345'), isNotNull);
    });
    test('CNIC', () {
      expect(Validators.cnic('12345-1234567-1'), isNull);
      expect(Validators.cnic('1234512345671'), isNotNull);
    });
    test('password', () {
      expect(Validators.password('abc12345'), isNull);
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('onlyletters'), isNotNull);
    });
  });

  test('humanize + pkr', () {
    expect(humanize('InProgress'), 'In Progress');
    expect(pkr(10000), 'PKR 10,000');
  });

  testWidgets('LoadingButton shows a spinner and blocks double taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LoadingButton(
          label: 'Submit',
          onPressed: () async {
            calls++;
            await Future<void>.delayed(const Duration(milliseconds: 300));
          },
        ),
      ),
    ));
    await tester.tap(find.text('Submit'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Submit'), findsOneWidget);
  });
}
