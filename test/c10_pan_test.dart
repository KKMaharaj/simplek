// C10 (13 Dec 2026): one PAN = one account. The app's rules; the server's
// are in supabase/tests/20261215_pan_one_account_regressions.sql.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

void main() {
  test('PAN rules', () {
    expect(panFromGstin('29ABCDE1234F1Z5'), 'ABCDE1234F');
    expect(panFromGstin('29abcde1234f1z5'), 'ABCDE1234F');
    expect(panFromGstin('29ABCDE'), isNull);
    expect(panError(''), 'Enter your PAN');
    expect(panError('ABCDE1234'), 'Enter a valid PAN, e.g. ABCDE1234F');
    expect(panError('abcde1234f'), isNull);
    expect(
      panTakenMessage,
      'This PAN is already used in a Simplek account. To get back into that '
      'account, use Forgot password or contact us at '
      'support.simplek@gmail.com. Or enter a different PAN.',
    );
  });

  group('a business without a PAN adds it before a new invoice', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    tearDown(() => BusinessSettings.profile.value = {});

    testWidgets('asked, and Not now leaves New invoice', (tester) async {
      BusinessSettings.profile.value = {'name': 'Malnad Kitchen'};
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const InvoiceBuilderPage(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Add your PAN'), findsOneWidget);
      await tester.tap(find.text('Save PAN'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your PAN'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a GST business: the PAN from its GSTIN, locked', (
      tester,
    ) async {
      BusinessSettings.profile.value = {
        'name': 'Malnad Kitchen',
        'gstin': '29EMLPS9051L1Z1',
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: const InvoiceBuilderPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add your PAN'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('business-pan')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.controller!.text, 'EMLPS9051L');
      expect(field.readOnly, isTrue);
      expect(find.text('Taken from your GSTIN.'), findsOneWidget);
    });

    testWidgets('a business with a PAN is not asked', (tester) async {
      BusinessSettings.profile.value = {
        'name': 'Malnad Kitchen',
        'pan': 'EMLPS9051L',
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: const InvoiceBuilderPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add your PAN'), findsNothing);
    });
  });
}
