// ignore_for_file: invalid_use_of_visible_for_testing_member
// Round 2 (change request of 20 Dec 2026): renders the changed screens of
// the real app, against the website pictures' stand-in server and Malnad
// Kitchen sample data, at phone widths 360 and 390 px and web widths 1024 and
// 1440 px, in light and dark mode. Every overflow ("RenderFlex overflowed")
// is listed at the end and fails the run.
//
//   SIMPLEK_CHECK=1 flutter test tool/round2_check/check_test.dart
//   SIMPLEK_CHECK=1 SIMPLEK_CHECK_ONLY=invoices flutter test tool/round2_check/check_test.dart
//
// Pictures go to build/round2_check/<screen>-<width>-<light|dark>.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/src/interface.dart'; // ignore: implementation_imports
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/demo/demo_mode.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../website_screens/fake_backend.dart';
import '../website_screens/fake_printing.dart';
import '../website_screens/sample_data.dart';

final _enabled = Platform.environment['SIMPLEK_CHECK'] == '1';
final _only = Platform.environment['SIMPLEK_CHECK_ONLY'];
const _out = 'build/round2_check';
final _boundary = GlobalKey();
final _problems = <String>[];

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

Future<void> _settle(WidgetTester tester, {int frames = 25}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _finish(WidgetTester tester) async {
  await tester.runAsync(() => Supabase.instance.client.removeAllChannels());
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() => Supabase.instance.client.realtime.disconnect());
  await tester.pump(const Duration(seconds: 60));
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

/// Phone sizes are tall enough to show a long screen in one picture.
const sizes = [
  ('360', Size(360, 1400)),
  ('390', Size(390, 1400)),
  ('1024', Size(1024, 900)),
  ('1440', Size(1440, 900)),
];

/// One screen: [tab] opens it; [go] then taps to the place to check.
typedef Go = Future<void> Function(WidgetTester tester, bool phone);

void screen(String name, int tab, [Go? go, double tall = 0]) {
  final only = _only;
  if (only != null && !only.split(',').contains(name)) return;
  for (final (width, size) in sizes) {
    for (final dark in [false, true]) {
      final id = '$name-$width-${dark ? 'dark' : 'light'}';
      testWidgets(id, skip: !_enabled, (tester) async {
        tester.view.physicalSize = tall > 0 ? Size(size.width, tall) : size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        DesignSettings.destination.value = tab;
        // R16: the demo's banner on top of the app.
        DemoMode.on = name.startsWith('demo-');
        addTearDown(() => DemoMode.on = false);
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTouch;
        final previous = FlutterError.onError;
        FlutterError.onError = (details) {
          final text = details.exceptionAsString();
          _problems.add('$id: ${text.split('\n').first}');
        };
        try {
          await tester.pumpWidget(
            RepaintBoundary(
              key: _boundary,
              child: const MyApp(home: AuthGate()),
            ),
          );
          await _settle(tester);
          BusinessSettings.themeMode.value = dark
              ? ThemeMode.dark
              : ThemeMode.light;
          await _settle(tester, frames: 5);
          if (go != null) {
            try {
              await go(tester, size.width < 600);
            } catch (error) {
              _problems.add('$id: could not get there: $error');
            }
          }
          await _settle(tester, frames: 10);
          await _shot(tester, id);
          await _finish(tester);
        } finally {
          FlutterError.onError = previous;
        }
      });
    }
  }
}

/// Taps the first widget showing [text], scrolling it into view first.
Future<void> tapText(WidgetTester tester, Pattern text) async {
  final finder = text is String ? find.text(text) : find.textContaining(text);
  await Scrollable.ensureVisible(tester.element(finder.first));
  await _settle(tester, frames: 3);
  await tester.tap(finder.first, warnIfMissed: false);
  await _settle(tester);
}

/// Scrolls the main list until [text] shows, then puts it near the top.
Future<void> scrollTo(WidgetTester tester, Pattern text) async {
  final finder = text is String ? find.text(text) : find.textContaining(text);
  for (var n = 0; n < 25 && finder.evaluate().isEmpty; n++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await _settle(tester, frames: 2);
  }
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.1);
  await _settle(tester, frames: 5);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_enabled) return;
    await _loadFonts();
    Sample.images['logo.png'] = File(
      'tool/website_screens/malnad-kitchen-logo.png',
    ).readAsBytesSync();
    _mockPlugins();
    PrintingPlatform.instance = FakePrinting(
      Directory('$_out/app_files').absolute.path,
      Platform.environment['SIMPLEK_PYTHON'] ?? 'python',
    );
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
    if (!_enabled) return;
    if (unknownRequests.isNotEmpty) {
      // ignore: avoid_print
      print('Unknown requests:\n${unknownRequests.join('\n')}');
    }
    // ignore: avoid_print
    print(
      _problems.isEmpty
          ? 'No layout problems.'
          : 'Layout problems:\n${_problems.join('\n')}',
    );
    File('$_out/problems.txt').writeAsStringSync(_problems.join('\n'));
  });

  screen('home', 0, null, 3400);
  screen('invoices', 1);
  screen('customers', 2);
  screen('items', 3);
  screen('more', 4);
  screen('reports', 7, null, 2600);
  // R14: a wide report, a report with ageing columns, the HSN summary and a
  // customer statement.
  Future<void> Function(WidgetTester, bool) report(String id, [String? who]) =>
      (tester, phone) async {
        final row = find.byKey(ValueKey('report-$id'));
        await Scrollable.ensureVisible(tester.element(row.first));
        await _settle(tester, frames: 3);
        await tester.tap(row.first);
        await _settle(tester);
        if (who != null) {
          await tester.tap(find.byKey(const ValueKey('report-customer')));
          await _settle(tester);
          await tapText(tester, who);
        }
      };
  screen('report-sale', 7, report('sale'));
  screen('report-dues', 7, report('dues'));
  screen('report-hsn', 7, report('hsn'));
  screen('report-statement', 7, report('statement', 'Hotel Sahyadri'));
  // R15: GSTR-1 and its checks.
  screen('gstr1', 7, report('gstr1'));
  // A real phone's height: the page scrolls and the table keeps room.
  screen('gstr1-short', 7, report('gstr1'), 760);
  screen('gstr1-checks', 7, (tester, phone) async {
    await report('gstr1')(tester, phone);
    await tester.tap(find.byKey(const ValueKey('gstr1-issues')));
    await _settle(tester);
  });
  screen('details-gst', 4, (tester, phone) async {
    final more = find.byKey(const ValueKey('more-edit-business'));
    await tester.tap(
      more.evaluate().isEmpty
          ? find.byKey(const ValueKey('sidebar-business'))
          : more,
    );
    await _settle(tester);
    if (find.byKey(const ValueKey('details-turnover')).evaluate().isEmpty) {
      throw StateError('No turnover switch');
    }
  }, 1800);
  screen('history', 2, (tester, phone) => tapText(tester, 'Hotel Sahyadri'));
  // Settings in one tall picture, so every row can be checked.
  screen('settings', 8, null, 7000);
  // R9: a change enables Save; leaving then asks first.
  screen('settings-unsaved', 8, (tester, phone) async {
    bool enabled() =>
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('settings-save-top')),
            )
            .onPressed !=
        null;
    if (enabled()) throw StateError('Save is on before any change');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('settings-due-days')),
        matching: find.byType(EditableText),
      ),
      '10',
    );
    await _settle(tester);
    if (!enabled()) throw StateError('Save is off after a change');
    // Leave for Home: the question shows.
    await tester.tap(find.text('Home').first);
    await _settle(tester);
    if (find.text('You have unsaved changes.').evaluate().isEmpty) {
      throw StateError('No unsaved-changes question');
    }
  }, 7000);
  // R8: the pencil on More (phone) or the sidebar's business card (web)
  // opens Business details.
  screen('details', 4, (tester, phone) async {
    final more = find.byKey(const ValueKey('more-edit-business'));
    await tester.tap(
      more.evaluate().isEmpty
          ? find.byKey(const ValueKey('sidebar-business'))
          : more,
    );
    await _settle(tester);
  }, 1800);

  // Record payment for an invoice: the customer and date wrap, never cut.
  screen('payment', 1, (tester, phone) async {
    await tapText(tester, 'Hotel Sahyadri');
    await tapText(tester, 'Record payment');
  });
  // R21: stock. The Inventory tab, an item's history, Add / Remove stock,
  // the stock count, the item form and the warning on a new invoice.
  Future<void> inventory(WidgetTester tester, bool phone) async {
    await tester.tap(find.text('Inventory').first);
    await _settle(tester);
  }

  Future<void> coffee(WidgetTester tester, bool phone) async {
    await inventory(tester, phone);
    await tapText(tester, 'Coffee powder, 250 g');
  }

  screen('inventory', 3, inventory);
  screen('stock-history', 3, coffee);
  screen('stock-add', 3, (tester, phone) async {
    await coffee(tester, phone);
    await tester.tap(find.byKey(const ValueKey('stock-add')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-purchase')));
    await _settle(tester);
  });
  screen('stock-remove', 3, (tester, phone) async {
    await coffee(tester, phone);
    await tester.tap(find.byKey(const ValueKey('stock-remove')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('stock-quantity')), '12');
    await _settle(tester);
  });
  screen('stock-count', 3, (tester, phone) async {
    await inventory(tester, phone);
    await tester.tap(find.byKey(const ValueKey('inventory-count')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).at(1), '5');
    await _settle(tester);
  });
  screen('item-stock', 3, (tester, phone) async {
    await tapText(tester, 'Coffee powder, 250 g');
    await scrollTo(tester, 'Track stock');
  });
  screen('invoice-stock', 0, (tester, phone) async {
    await tapText(tester, 'New invoice');
    await tapText(tester, 'Choose a product or service');
    await tapText(tester, 'Coffee powder, 250 g');
    await tester.enterText(
      find
          .byWidgetPredicate(
            (widget) => widget is EditableText && widget.controller.text == '1',
          )
          .first,
      '12',
    );
    await _settle(tester);
    await scrollTo(tester, RegExp('Stock after this'));
  });
  screen('report-stock', 7, report('stock-movement'));
  // R16: the live demo's banner, on Home.
  screen('demo-home', 0);
  // The item picker's whole title, on a phone too.
  screen('picker-item', 0, (tester, phone) async {
    await tapText(tester, 'New invoice');
    await tapText(tester, 'Choose a product or service');
  });
}
