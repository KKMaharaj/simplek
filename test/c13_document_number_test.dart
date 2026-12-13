// C13 (13 Dec 2026): a new invoice or quotation shows the number Simplek
// will use. It can be kept or edited; an edited number is never replaced;
// editing an existing document shows its own number.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

TextField _numberBox(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first);

void main() {
  final asked = <String>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    asked.clear();
    documentNumberLookup = (kind, prefix, date) async {
      asked.add('$kind $prefix ${date.year}');
      return kind == 'invoice' ? '$prefix/2026-27/10' : '$prefix/2026-27/04';
    };
  });

  test('the message when the number was taken first', () {
    expect(
      numberTakenMessage('INV/2026-27/10', 'INV/2026-27/11', 'invoice'),
      'INV/2026-27/10 was just used, so this invoice is INV/2026-27/11.',
    );
  });

  for (final quotation in [false, true]) {
    final noun = quotation ? 'quotation' : 'invoice';
    final next = quotation ? 'QTN/2026-27/04' : 'INV/2026-27/10';

    testWidgets('new $noun: the box shows $next, not an empty optional box', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: quotation
              ? const QuotationBuilderPage()
              : const InvoiceBuilderPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(_numberBox(tester).controller!.text, next);
      expect(
        asked.single,
        startsWith(quotation ? 'quotation QTN' : 'invoice INV'),
      );
      final label = quotation ? 'Quotation number' : 'Invoice number';
      expect(find.text(label), findsOneWidget); // no "(optional)"
    });

    testWidgets('new $noun: a typed number is never replaced', (tester) async {
      // The suggestion arrives late, after the user has typed.
      documentNumberLookup = (kind, prefix, date) =>
          Future<String?>.delayed(const Duration(milliseconds: 50), () => next);
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: quotation
              ? const QuotationBuilderPage()
              : const InvoiceBuilderPage(),
        ),
      );
      // The user types before the suggestion arrives.
      await tester.enterText(find.byType(TextField).first, 'MY-7');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(_numberBox(tester).controller!.text, 'MY-7');
    });
  }

  testWidgets('offline: an empty optional box, numbered on save as before', (
    tester,
  ) async {
    documentNumberLookup = (kind, prefix, date) async => null;
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: const InvoiceBuilderPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(_numberBox(tester).controller!.text, isEmpty);
    expect(find.text('Invoice number (optional)'), findsOneWidget);
  });
}
