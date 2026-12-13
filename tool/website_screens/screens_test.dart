// ignore_for_file: invalid_use_of_visible_for_testing_member
// Makes the website pictures from the real app (website change request
// 29 Nov 2026, D1). Run with tool/website_screens/make.ps1, which also turns
// them into WebP. Skipped unless SIMPLEK_WEBSITE_SCREENS=1.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/src/interface.dart'; // ignore: implementation_imports
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_backend.dart';
import 'fake_printing.dart';
import 'sample_data.dart';

final _enabled = Platform.environment['SIMPLEK_WEBSITE_SCREENS'] == '1';
final _out =
    Platform.environment['SIMPLEK_WEBSITE_SCREENS_DIR'] ??
    'build/website_screens';
final _boundary = GlobalKey();
// Python with pypdfium2 and Pillow, for the PDF pages (see website/README.md).
final _python = Platform.environment['SIMPLEK_PYTHON'] ?? 'python';
late final FakePrinting _printing;

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final loader = FontLoader(family)
      ..addFont(
        Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
      );
    await loader.load();
  }

  await load('Inter', 'assets/fonts/Inter.ttf');
  await load('Fraunces', 'assets/fonts/Fraunces.ttf');
  await load('Roboto', 'assets/fonts/Inter.ttf');
  var dir = File(Platform.resolvedExecutable).parent;
  while (true) {
    final fonts = Directory('${dir.path}/artifacts/material_fonts');
    if (fonts.existsSync()) {
      for (final file in fonts.listSync().whereType<File>()) {
        if (file.uri.pathSegments.last.toLowerCase() ==
            'materialicons-regular.otf') {
          await load('MaterialIcons', file.path);
        }
      }
      return;
    }
    if (dir.parent.path == dir.path) return;
    dir = dir.parent;
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Lets real work (the JSON isolate, file writes) run between frames.
Future<void> _settle(WidgetTester tester, {int frames = 30}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Ends a test with no live-sync timers left.
Future<void> _finish(WidgetTester tester) async {
  await tester.runAsync(() => Supabase.instance.client.removeAllChannels());
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() => Supabase.instance.client.realtime.disconnect());
  await tester.pump(const Duration(seconds: 60));
}

/// Draws the sample logo and signature (no real business's artwork).
Future<void> _drawSampleImages() async {
  Future<Uint8List> draw(Size size, void Function(Canvas) paint) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final image = await recorder.endRecording().toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  }

  Sample.images['logo.png'] = await draw(const Size(240, 240), (canvas) {
    final green = Paint()..color = const Color(0xFF2E7D4F);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 240, 240, const Radius.circular(56)),
      Paint()..color = const Color(0xFFFFF4E8),
    );
    canvas.drawCircle(const Offset(120, 112), 74, green);
    // A banana leaf with a plate on it.
    final leaf = Path()
      ..moveTo(52, 150)
      ..quadraticBezierTo(120, 40, 196, 92)
      ..quadraticBezierTo(150, 176, 52, 150);
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF7CC576));
    canvas.drawCircle(
      const Offset(124, 118),
      26,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      const Offset(124, 118),
      14,
      Paint()..color = const Color(0xFFF07A1A),
    );
    final text = TextPainter(
      text: const TextSpan(
        text: 'MALNAD',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: Color(0xFF2E7D4F),
          letterSpacing: 2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(120 - text.width / 2, 196));
  });

  Sample.images['signature.png'] = await draw(const Size(360, 120), (canvas) {
    final pen = Paint()
      ..color = const Color(0xFF1B2A6B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(20, 80)
      ..cubicTo(40, 10, 70, 10, 60, 70)
      ..cubicTo(55, 100, 90, 40, 110, 60)
      ..cubicTo(125, 75, 140, 30, 160, 55)
      ..cubicTo(175, 75, 190, 40, 210, 58)
      ..cubicTo(230, 76, 250, 30, 270, 62)
      ..cubicTo(285, 85, 310, 50, 340, 48);
    canvas.drawPath(path, pen);
    canvas.drawLine(const Offset(40, 98), const Offset(320, 92), pen);
  });
}

void _mockPlugins() {
  FlutterSecureStorage.setMockInitialValues({});
  final files = Directory('$_out/app_files')..createSync(recursive: true);
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => files.absolute.path,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_enabled) return;
    await _loadFonts();
    await _drawSampleImages();
    _mockPlugins();
    _printing = FakePrinting(
      Directory('$_out/app_files').absolute.path,
      _python,
    );
    PrintingPlatform.instance = _printing;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://sample.supabase.co',
      publishableKey: 'sample',
      httpClient: FakeBackend(),
      authOptions: const FlutterAuthClientOptions(
        localStorage: SampleSessionStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });

  tearDownAll(() {
    if (unknownRequests.isNotEmpty) {
      // ignore: avoid_print
      print('Unknown requests:\n${unknownRequests.join('\n')}');
    }
  });

  const phone = Size(390, 844);
  const web = Size(1440, 900);

  Future<void> open(WidgetTester tester, Size size, {int tab = 0}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    DesignSettings.destination.value = tab;
    // Nothing left over from the last picture (an unfinished invoice).
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    // As on a touch screen: no keyboard focus rings in the pictures.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    await tester.pumpWidget(
      RepaintBoundary(
        key: _boundary,
        child: const MyApp(home: AuthGate()),
      ),
    );
    await _settle(tester);
  }

  for (final (name, size, tab) in [
    ('m-home', phone, 0),
    ('m-reports', phone, 7),
    ('w-dashboard', web, 0),
    ('w-invoices', web, 1),
    ('w-reports', web, 7),
  ]) {
    testWidgets(name, skip: !_enabled, (tester) async {
      await open(tester, size, tab: tab);
      await _shot(tester, name);
      await _finish(tester);
    });
  }

  testWidgets('m-invoice-view', skip: !_enabled, (tester) async {
    await open(tester, phone, tab: 1);
    await tester.tap(find.textContaining('INV/2026-27/24').first);
    await _settle(tester, frames: 40);
    await _shot(tester, 'm-invoice-view');
    await _finish(tester);
  });

  testWidgets('w-invoice-view', skip: !_enabled, (tester) async {
    await open(tester, web, tab: 1);
    await tester.tap(find.textContaining('INV/2026-27/24').first);
    await _settle(tester, frames: 40);
    await _shot(tester, 'w-invoice-view');
    // The same invoice as a real PDF, for invoice-page-1 and the download.
    File('$_out/sample-invoice.pdf').writeAsBytesSync(_printing.lastPdf!);
    await _finish(tester);
  });

  Future<void> openInvoice(WidgetTester tester, Size size) async {
    await open(tester, size, tab: 1);
    await tester.tap(find.textContaining('INV/2026-27/24').first);
    await _settle(tester, frames: 40);
  }

  testWidgets('m-share', skip: !_enabled, (tester) async {
    await openInvoice(tester, phone);
    await tester.tap(find.text('WhatsApp').first);
    await _settle(tester, frames: 10);
    await _shot(tester, 'm-share');
    await _finish(tester);
  });

  testWidgets('m-payment', skip: !_enabled, (tester) async {
    await openInvoice(tester, phone);
    await tester.tap(find.text('Record payment').last);
    await _settle(tester, frames: 50);
    await tester.enterText(find.byType(TextField).first, '25000');
    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(tester, frames: 10);
    await _shot(tester, 'm-payment');
    await _finish(tester);
  });

  testWidgets('w-settings', skip: !_enabled, (tester) async {
    await open(tester, web);
    await tester.tap(find.text('Settings').first);
    await _settle(tester, frames: 30);
    // The business profile: logo, signature, UPI and bank.
    final branding = find.textContaining(
      RegExp(r'^invoice branding$', caseSensitive: false),
    );
    for (var n = 0; n < 30 && branding.evaluate().isEmpty; n++) {
      await tester.dragFrom(const Offset(1100, 450), const Offset(0, -300));
      await _settle(tester, frames: 3);
    }
    await Scrollable.ensureVisible(tester.element(branding.first));
    await _settle(tester, frames: 10);
    await _shot(tester, 'w-settings');
    await _finish(tester);
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.3);
    await _settle(tester, frames: 5);
    await tester.tap(finder);
    await _settle(tester, frames: 12);
  }

  /// New invoice for Hotel Sahyadri with three items.
  Future<void> newInvoice(WidgetTester tester, Size size) async {
    await open(tester, size);
    await tester.tap(find.text('New invoice').first);
    await _settle(tester, frames: 20);
    await tapVisible(tester, find.text('Choose a customer').first);
    await tester.tap(find.text('Hotel Sahyadri').last);
    await _settle(tester, frames: 12);
    final quantities = find.descendant(
      of: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_QuantityStepper',
      ),
      matching: find.byType(TextField),
    );
    for (final (item, qty) in [
      ('Wedding catering, veg', '150'),
      ('Outdoor catering service', '1'),
      ('Filter coffee', '150'),
    ]) {
      final slot = find.textContaining(
        RegExp(r'^(Choose a product or service|Add (another )?item)$'),
      );
      // The form is a lazy list: scroll until the item slot is built.
      for (var n = 0; n < 30 && slot.evaluate().isEmpty; n++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
        await _settle(tester, frames: 3);
      }
      if (find.text('Choose a product or service').evaluate().isEmpty) {
        await tapVisible(tester, slot.last);
      }
      await tapVisible(tester, find.text('Choose a product or service').last);
      await tester.tap(find.text(item).last);
      await _settle(tester, frames: 12);
      await tester.enterText(quantities.last, qty);
      await _settle(tester, frames: 5);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(tester, frames: 10);
  }

  testWidgets('m-new-invoice', skip: !_enabled, (tester) async {
    await newInvoice(tester, phone);
    // Items and the totals with CGST and SGST.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -420));
    await _settle(tester, frames: 10);
    await _shot(tester, 'm-new-invoice');
    await _finish(tester);
  });

  testWidgets('w-new-invoice', skip: !_enabled, (tester) async {
    await newInvoice(tester, web);
    await _shot(tester, 'w-new-invoice');
    await _finish(tester);
  });
}
