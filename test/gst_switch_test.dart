// Part G (29 Nov 2026): switching to GST later. The server's rules are in
// supabase/tests/20261216_gst_switch_regressions.sql; the Tally side in
// supabase/functions/tally-export/tally_test.ts.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

const _gstin = '29EMLPS9051L1Z1';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => BusinessSettings.isGstRegistered.value = false);

  test('the test GSTIN is valid', () => expect(isValidGstin(_gstin), isTrue));

  test('the lookup must say Active', () {
    expect(gstinStatusIsActive('Active'), isTrue);
    expect(gstinStatusIsActive(' active '), isTrue);
    expect(gstinStatusIsActive('Cancelled'), isFalse);
    expect(gstinStatusIsActive('Suspended'), isFalse);
    expect(gstinStatusIsActive(null), isFalse);
  });

  test('the date of registration from the lookup', () {
    expect(
      gstRegistrationDateFrom({'registration_date': '12/04/2021'}),
      DateTime(2021, 4, 12),
    );
    expect(
      gstRegistrationDateFrom({'rgdt': '2021-04-12'}),
      DateTime(2021, 4, 12),
    );
    expect(
      gstRegistrationDateFrom({'registration_date': '31/02/2021'}),
      isNull,
    );
    expect(gstRegistrationDateFrom({}), isNull);
  });

  group('each invoice keeps its own kind', () {
    test('the saved flag wins over the business setting', () {
      BusinessSettings.isGstRegistered.value = true;
      expect(savedDocumentIsGst({'is_tax_invoice': false}), isFalse);
      BusinessSettings.isGstRegistered.value = false;
      expect(savedDocumentIsGst({'is_tax_invoice': true}), isTrue);
      expect(
        savedDocumentIsGst({
          'is_gst_quotation': false,
        }, flag: 'is_gst_quotation'),
        isFalse,
      );
    });

    test('without the flag, the old rule', () {
      BusinessSettings.isGstRegistered.value = false;
      expect(
        savedDocumentIsGst({'tax_type': 'none', 'tax_amount': 0}),
        isFalse,
      );
      expect(
        savedDocumentIsGst({'tax_type': 'igst', 'tax_amount': 18}),
        isTrue,
      );
      BusinessSettings.isGstRegistered.value = true;
      expect(savedDocumentIsGst({}), isTrue);
    });

    test('editing an old plain invoice gives no GST warning', () {
      BusinessSettings.isGstRegistered.value = true;
      final today = DateTime(2026, 12, 20);
      expect(
        editNeedsGstWarning({
          'invoice_date': '2026-11-01',
          'is_tax_invoice': false,
        }, today: today),
        isFalse,
      );
      expect(
        editNeedsGstWarning({
          'invoice_date': '2026-11-01',
          'is_tax_invoice': true,
        }, today: today),
        isTrue,
      );
    });
  });

  group('the switch', () {
    Future<void> open(
      WidgetTester tester, {
      required Map<String, dynamic> lookup,
      required List<Map<String, dynamic>> calls,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: GstSwitchPage(
            lookup: (_) async => lookup,
            switcher: (params) async => calls.add(params),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    FilledButton button(WidgetTester tester, String label) =>
        tester.widget<FilledButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          ),
        );

    testWidgets('needs the tick, then an Active GSTIN and a date', (
      tester,
    ) async {
      final calls = <Map<String, dynamic>>[];
      await open(
        tester,
        lookup: {
          'gstin': _gstin,
          'legal_name': 'MALNAD KITCHEN',
          'status': 'Active',
          'registration_date': '01/12/2026',
        },
        calls: calls,
      );
      expect(
        find.text('From now on, your invoices will be tax invoices'),
        findsOneWidget,
      );
      expect(
        find.textContaining("You're responsible for collecting this GST"),
        findsOneWidget,
      );
      expect(button(tester, 'Continue').onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('gst-switch-understood')));
      await tester.pumpAndSettle();
      expect(button(tester, 'Continue').onPressed, isNotNull);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Not verified yet: can't continue.
      await tester.enterText(
        find.byKey(const ValueKey('gst-switch-gstin')),
        _gstin,
      );
      await tester.pumpAndSettle();
      expect(button(tester, 'Continue').onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('gst-switch-verify')));
      await tester.pumpAndSettle();
      expect(find.text('MALNAD KITCHEN'), findsOneWidget);
      expect(find.text('Karnataka'), findsWidgets);
      expect(find.textContaining('(from the GST portal)'), findsOneWidget);
      expect(button(tester, 'Continue').onPressed, isNotNull);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('gst-switch-confirm')));
      await tester.pumpAndSettle();
      expect(calls, [
        {
          'p_gstin': _gstin,
          'p_registration_type': 'Regular',
          'p_registered_on': '2026-12-01',
          'p_business_state': 'Karnataka',
        },
      ]);
      expect(
        find.text('Done. Your next invoice will be a tax invoice.'),
        findsOneWidget,
      );
    });

    testWidgets('a GSTIN that is not Active stops the switch', (tester) async {
      final calls = <Map<String, dynamic>>[];
      await open(
        tester,
        lookup: {'gstin': _gstin, 'status': 'Cancelled'},
        calls: calls,
      );
      await tester.tap(find.byKey(const ValueKey('gst-switch-understood')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('gst-switch-gstin')),
        _gstin,
      );
      await tester.tap(find.byKey(const ValueKey('gst-switch-verify')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This GSTIN is "Cancelled". Only an Active GSTIN can be used.',
        ),
        findsOneWidget,
      );
      expect(button(tester, 'Continue').onPressed, isNull);
      expect(calls, isEmpty);
    });

    testWidgets('a wrong check digit is shown as you type', (tester) async {
      await open(tester, lookup: const {}, calls: []);
      await tester.tap(find.byKey(const ValueKey('gst-switch-understood')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('gst-switch-gstin')),
        '29EMLPS9051L1Z2',
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This GSTIN fails its check digit. Check for a typing mistake.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('Settings: the card for a plain business, the support line for '
      'a GST one', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: Scaffold(
          body: Column(
            children: [
              GstSwitchCard(onSwitched: () {}),
              const GstRegisteredNote(),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Registered under GST now?'), findsOneWidget);
    expect(find.text('Switch to GST invoices'), findsOneWidget);
    expect(find.text('Need to turn GST off? Email '), findsOneWidget);
    expect(find.text('support.simplek@gmail.com'), findsOneWidget);
  });
}
