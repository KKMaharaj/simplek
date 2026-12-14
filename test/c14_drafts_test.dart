// C14 (13 Dec 2026): never lose a half-made invoice. Drafts: no number
// until saved as an invoice, "Draft" in lists with a reminder after 30
// days, and a "Save as draft" button on a new invoice.
import 'package:flutter/foundation.dart';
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

  group('leave without saving', leaveTests);
  group('unfinished invoice on the device', unfinishedTests);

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

/// Opens [page] from a plain first screen, so it can be left.
Future<void> _openFrom(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: simplekTheme(Brightness.light),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  final dynamic state = tester.state(find.byType(Navigator).last);
  await (state as NavigatorState).maybePop();
  await tester.pumpAndSettle();
}

void leaveTests() {
  // The item form loads its units from the server, so it is in the hand
  // test; it uses the same guard.
  final pages = <String, (Widget Function(), bool)>{
    'new invoice': (() => const InvoiceBuilderPage(), true),
    'new quotation': (() => const QuotationBuilderPage(), true),
  };
  for (final entry in pages.entries) {
    final (build, offersDraft) = entry.value;
    testWidgets('${entry.key}: nothing entered, leaves without asking', (
      tester,
    ) async {
      await _openFrom(tester, build());
      await _back(tester);
      expect(find.text('Leave without saving?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('${entry.key}: something entered, asks first', (tester) async {
      await _openFrom(tester, build());
      await tester.enterText(find.byType(TextField).first, 'Something typed');
      await tester.pump();
      await _back(tester);
      expect(find.text('Leave without saving?'), findsOneWidget);
      expect(
        find.text('Save as draft'),
        offersDraft ? findsWidgets : findsNothing,
      );
      expect(find.text('Discard'), findsOneWidget);
      // Keep editing is the default: the form stays.
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsNothing);
      // Discard leaves.
      await _back(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });
  }

  // Owner's answer of 14 Dec 2026: on iPhone the back swipe from the left
  // edge works, through the same question.
  Future<void> swipeFromEdge(WidgetTester tester) async {
    await tester.dragFrom(const Offset(5, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
  }

  for (final entry in pages.entries) {
    final (build, _) = entry.value;
    testWidgets('${entry.key}: iPhone swipe back, nothing entered, leaves', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await _openFrom(tester, build());
      expect(find.byKey(const ValueKey('edge-swipe-back')), findsOneWidget);
      await swipeFromEdge(tester);
      expect(find.text('Leave without saving?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
      '${entry.key}: iPhone swipe back asks when something was typed',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await _openFrom(tester, build());
        await tester.enterText(find.byType(TextField).first, 'Something typed');
        await tester.pump();
        await swipeFromEdge(tester);
        expect(find.text('Leave without saving?'), findsOneWidget);
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.text('open'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('Android has no edge strip (its own back gesture asks)', (
    tester,
  ) async {
    await _openFrom(tester, const InvoiceBuilderPage());
    expect(find.byKey(const ValueKey('edge-swipe-back')), findsNothing);
  });

  testWidgets('customer form: Cancel asks when something was typed', (
    tester,
  ) async {
    await _openFrom(tester, const Scaffold(body: CustomerFormDialog()));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.text('open'), findsOneWidget);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Kiran Stores');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    expect(find.text('Save as draft'), findsNothing);
  });
}

void unfinishedTests() {
  test('how an unfinished invoice is described', () {
    expect(
      UnfinishedInvoice.sentence({
        'customer': 'Kiran Stores',
        'items': [
          {'name': 'Husli'},
          {'name': 'Lunch'},
          {'name': ''},
        ],
      }),
      'You have an unfinished invoice for Kiran Stores (2 items).',
    );
    expect(
      UnfinishedInvoice.sentence({
        'items': [
          {'name': 'Husli'},
        ],
      }),
      'You have an unfinished invoice (1 item).',
    );
    expect(UnfinishedInvoice.sentence({}), 'You have an unfinished invoice.');
  });

  testWidgets('kept every few seconds, offered back, Continue restores', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: const InvoiceBuilderPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'MY-12');
    await tester.pump(const Duration(seconds: 6));
    final saved = await UnfinishedInvoice.load();
    expect(saved?['number'], 'MY-12');

    // The app closed; a new invoice is opened later.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: const InvoiceBuilderPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unfinished invoice'), findsOneWidget);
    expect(find.text('You have an unfinished invoice.'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'MY-12',
    );
  });

  testWidgets('Discard forgets it', (tester) async {
    await UnfinishedInvoice.save({
      'customer': 'Kiran Stores',
      'items': [
        {'name': 'Husli'},
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: const InvoiceBuilderPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('You have an unfinished invoice for Kiran Stores (1 item).'),
      findsOneWidget,
    );
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(await UnfinishedInvoice.load(), isNull);
  });
}
