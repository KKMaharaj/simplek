// C11 and C12 (13 Dec 2026): the item's invoices, and the Home greeting.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/date_presets.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';
import 'package:simplek/money.dart';

void main() {
  greetingTests();
  group('C11 view invoices for this item', () {
    test('the summary line', () {
      expect(
        itemDocumentsSummary(
          kind: 'invoice',
          count: 12,
          quantity: 340,
          units: const ['NOS'],
          amount: Paise.parse('61200'),
        ),
        '12 invoices · 340 NOS sold · ₹61,200.00 from this item',
      );
      expect(
        itemDocumentsSummary(
          kind: 'invoice',
          count: 1,
          quantity: 2.5,
          units: const ['KGS', 'NOS'],
          amount: Paise.parse('100'),
        ),
        '1 invoice · 2.5 sold · ₹100.00 from this item',
      );
      expect(
        itemDocumentsSummary(
          kind: 'quotation',
          count: 3,
          quantity: 30,
          units: const ['NOS'],
          amount: Paise.parse('110000'),
        ),
        '3 quotations · 30 NOS quoted · ₹1,10,000.00 quoted for this item',
      );
    });

    test('"Last month" is a date filter', () {
      final period = DatePeriod.of(
        DatePreset.lastMonth,
        now: DateTime(2026, 1, 15),
      );
      expect(period.from, DateTime(2025, 12, 1));
      expect(period.to, DateTime(2025, 12, 31));
      final march = DatePeriod.of(
        DatePreset.lastMonth,
        now: DateTime(2026, 3, 31),
      );
      expect(march.from, DateTime(2026, 2, 1));
      expect(march.to, DateTime(2026, 2, 28));
    });

    for (final width in [360.0, 1280.0]) {
      testWidgets('the page lays out at $width px', (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: simplekTheme(Brightness.light),
            home: const ItemDocumentsPage(
              product: {'id': 'p1', 'name': 'Catering, per plate'},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Catering, per plate'), findsOneWidget);
        expect(find.text('Invoices'), findsOneWidget);
        expect(find.text('Quotations'), findsOneWidget);
        expect(find.text('All customers'), findsOneWidget);
        expect(find.text('Unpaid'), findsOneWidget);
        // No server in tests: the load error with Try again.
        expect(find.text('Try again'), findsOneWidget);
        await tester.tap(find.text('Quotations'));
        await tester.pumpAndSettle();
        expect(find.text('Unpaid'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

void greetingTests() {
  test('C12 greeting boundaries', () {
    String at(int hour, int minute) =>
        greetingFor(DateTime(2026, 12, 13, hour, minute));
    expect(at(4, 59), 'Welcome back');
    expect(at(5, 0), 'Good morning');
    expect(at(11, 59), 'Good morning');
    expect(at(12, 0), 'Good afternoon');
    expect(at(16, 59), 'Good afternoon');
    expect(at(17, 0), 'Good evening');
    expect(at(18, 59), 'Good evening');
    expect(at(19, 0), 'Welcome back');
    expect(at(0, 6), 'Welcome back');
  });

  testWidgets('C12 the greeting changes while the screen is open', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 13, 11, 59, 30);
    await tester.pumpWidget(MaterialApp(home: TimeGreeting(clock: () => now)));
    expect(find.text('Good morning'), findsOneWidget);
    now = DateTime(2026, 12, 13, 12, 0, 30);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Good afternoon'), findsOneWidget);
  });
}
