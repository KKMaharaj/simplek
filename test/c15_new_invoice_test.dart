// C15 (13 Dec 2026): the New invoice and New quotation screens, tidied.
// No helper lines, dates in full, WhatsApp and Email on their own lines,
// numbered item cards with the full name, a small trash icon instead of
// the big Change and ✕, one Qty | Rate | GST % row, and a Rate that always
// shows 2 decimals.
//
// SIMPLEK_SCREENSHOTS=1 also writes the item cards at 360 px to
// docs/screenshots/2026-12-13/ for a look.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

final _screenshots = Platform.environment['SIMPLEK_SCREENSHOTS'] == '1';
final _boundary = GlobalKey();

Future<void> _loadFonts() async {
  for (final name in ['Inter', 'Fraunces']) {
    final loader = FontLoader(name)
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/$name.ttf').readAsBytesSync(),
          ),
        ),
      );
    await loader.load();
  }
  // The Material icon font next to flutter_tester. Its file name's case
  // differs between machines (the deploy machine is Linux), so match it
  // ignoring case, as test/layout_overflow_test.dart does.
  var dir = File(Platform.resolvedExecutable).parent;
  File? font;
  while (font == null) {
    final fonts = Directory('${dir.path}/artifacts/material_fonts');
    if (fonts.existsSync()) {
      for (final file in fonts.listSync().whereType<File>()) {
        if (file.uri.pathSegments.last.toLowerCase() ==
            'materialicons-regular.otf') {
          font = file;
        }
      }
      if (font == null) return;
    } else if (dir.parent.path == dir.path) {
      return; // not found: the test font
    } else {
      dir = dir.parent;
    }
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
  await icons.load();
}

Future<void> _open(WidgetTester tester, {required bool quotation}) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: quotation
            ? const QuotationBuilderPage()
            : const InvoiceBuilderPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Picks a name typed for this document only (no server needed).
Future<void> _useTypedItem(
  WidgetTester tester,
  Finder field,
  String name,
) async {
  await tester.scrollUntilVisible(
    field,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  // A third of the way down, clear of the save bar at the bottom.
  await Scrollable.ensureVisible(tester.element(field), alignment: 0.3);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, name);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('picker-free-text')));
  await tester.pumpAndSettle();
}

/// The Rate box: the one with the rupee sign in front.
final _rateBox = find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.prefixText == '₹ ',
);

void main() {
  // The app's fonts (in the repo), so line breaks are measured as in the
  // app. The Material icon font is only loaded where flutter_tester has it.
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BusinessSettings.isGstRegistered.value = true;
  });
  tearDown(() => BusinessSettings.isGstRegistered.value = false);

  test('Rate shows 2 decimals', () {
    expect(rateText(110), '110.00');
    expect(rateText(110.0), '110.00');
    expect(rateText('110.5'), '110.50');
    expect(rateText('190.476'), '190.48');
    expect(rateText('1,234'), '1234.00');
    expect(rateText(0), '0.00');
    expect(rateText(null), '');
    expect(rateText(''), '');
  });

  for (final quotation in [false, true]) {
    final name = quotation ? 'quotation' : 'invoice';

    testWidgets('new $name: no helper lines, dates in full', (tester) async {
      await _open(tester, quotation: quotation);
      for (final helper in [
        'Number set automatically unless you type one',
        'Leave blank for automatic numbering for your business.',
        'Needed for a B2B sale.',
        'Compared with your business state to choose CGST + SGST or IGST.',
      ]) {
        expect(find.text(helper), findsNothing, reason: helper);
      }
      // "13 Dec 2026", never cut to "13 Dec 2…".
      final today = screenDate(DateTime.now());
      await tester.scrollUntilVisible(
        find.text(quotation ? 'Valid until' : 'Due date'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final date = tester.renderObject<RenderParagraph>(find.text(today).first);
      expect(date.didExceedMaxLines, isFalse);
      expect(find.byIcon(Icons.calendar_today_outlined), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('new $name: numbered cards, trash icon, Rate with 2 decimals', (
      tester,
    ) async {
      await _open(tester, quotation: quotation);
      const long = 'Catering Services for the Wedding Reception';
      await _useTypedItem(
        tester,
        find.text('Choose a product or service'),
        long,
      );
      // The full name, the number badge, no big Change or ✕.
      expect(find.text(long), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(find.text(long)).didExceedMaxLines,
        isFalse,
      );
      expect(find.text('1'), findsWidgets);
      expect(find.text('Change'), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byTooltip('Remove this item'), findsNothing);

      // Rate 110 becomes 110.00 when the box loses focus.
      await tester.enterText(_rateBox.first, '110');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('110.00'), findsOneWidget);

      // A second card: number 2 and a trash icon on each.
      await tester.ensureVisible(find.text('Add another item'));
      await tester.tap(find.text('Add another item'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsWidgets);
      expect(find.byTooltip('Remove this item'), findsWidgets);

      // Qty, Rate and GST % line up on one row.
      final qty = tester.getTopLeft(find.text('Qty').first).dy;
      expect(tester.getTopLeft(find.text('Rate').first).dy, qty);
      expect(tester.getTopLeft(find.text('GST %').first).dy, qty);
      expect(tester.takeException(), isNull);

      if (_screenshots) {
        await tester.ensureVisible(find.text(long));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              _boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory('docs/screenshots/2026-12-13').createSync(recursive: true);
          File(
            'docs/screenshots/2026-12-13/c15-new-$name-360.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    });
  }

  testWidgets('new invoice: WhatsApp number and Email each on their own line', (
    tester,
  ) async {
    await _open(tester, quotation: false);
    Offset label(String text) => tester.getTopLeft(
      find.textContaining(RegExp('^$text'), findRichText: true).first,
    );
    await tester.scrollUntilVisible(
      find.text('Invoice date'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final phone = label('WhatsApp number');
    final email = label('Email');
    expect(email.dy, greaterThan(phone.dy));
    expect(email.dx, phone.dx);
  });

  testWidgets('description: an empty box with a grey hint, no sample text', (
    tester,
  ) async {
    await _open(tester, quotation: false);
    expect(find.textContaining('Digital signature'), findsNothing);
    await tester.scrollUntilVisible(
      find.text(
        'Optional note for your customer, e.g. details of the work, '
        'delivery or event.',
      ),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  });
}
