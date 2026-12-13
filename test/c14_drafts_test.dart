// C14 (13 Dec 2026): never lose a half-made invoice. Drafts: no number
// until saved as an invoice, "Draft" in lists with a reminder after 30
// days, and a "Save as draft" button on a new invoice.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    documentNumberLookup = (kind, prefix, date) async => null;
  });

  group('draft labels', () {
    final today = DateTime(2026, 12, 13);
    test('a number wins', () {
      expect(
        invoiceNumberOrDraft({'invoice_number': 'INV/2026-27/10'}),
        'INV/2026-27/10',
      );
      // An older draft that already has a number keeps showing it.
      expect(
        invoiceNumberOrDraft({
          'invoice_number': 'INV/2026-27/09',
          'status': 'draft',
        }),
        'INV/2026-27/09',
      );
    });
    test('a draft without a number', () {
      expect(
        invoiceNumberOrDraft({
          'status': 'draft',
          'created_at': '2026-12-01T10:00:00Z',
        }, today: today),
        'Draft',
      );
      expect(invoiceNumberOrDraft({'status': 'draft'}), 'Draft');
    });
    test('a reminder after 30 days, never deleted', () {
      expect(
        invoiceNumberOrDraft({
          'status': 'draft',
          'created_at': '2026-11-01T10:00:00Z',
        }, today: today),
        'Draft, 42 days old: finish or delete it',
      );
    });
  });

  group('Save as draft button', () {
    for (final width in [320.0, 360.0, 390.0, 1280.0]) {
      testWidgets('fits at $width px', (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var drafts = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: simplekTheme(Brightness.light),
            home: Scaffold(
              bottomNavigationBar: DocumentSaveBar(
                saving: false,
                onClose: () {},
                onNext: () {},
                onDraft: () => drafts++,
              ),
            ),
          ),
        );
        await tester.tap(find.text('Save as draft'));
        expect(drafts, 1);
        expect(find.text('Save'), findsOneWidget);
        expect(find.text('Save and preview'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('hidden when not given (editing an issued invoice)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: DocumentSaveBar(
              saving: false,
              onClose: () {},
              onNext: () {},
            ),
          ),
        ),
      );
      expect(find.text('Save as draft'), findsNothing);
    });

    testWidgets('shown on a new invoice', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: const InvoiceBuilderPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Save as draft'), findsOneWidget);
    });
  });
}
