// Round 2, Part B (change request of 20 Dec 2026): screens.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/app_theme.dart';
import 'package:simplek/invoice_palette.dart';
import 'package:simplek/main.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 360,
  bool dark = false,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: simplekTheme(dark ? Brightness.dark : Brightness.light),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

/// True when no Text on screen is cut short ("…" or clipped lines).
void _expectNothingCut(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    // A hidden hint (the field has a value) is laid out but never seen.
    final fade = element.findAncestorWidgetOfExactType<AnimatedOpacity>();
    if (fade != null && fade.opacity == 0) continue;
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: paragraph.text.toPlainText(),
    );
  }
  expect(tester.takeException(), isNull);
}

/// The app's own font, so text is measured as on a phone (the test font
/// draws every letter as a wide square).
Future<void> _loadInter() async {
  for (final (family, file) in [
    ('Inter', 'Inter'),
    ('Roboto', 'Inter'),
    ('Fraunces', 'Fraunces'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/$file.ttf').readAsBytesSync(),
          ),
        ),
      );
    await loader.load();
  }
}

void main() {
  setUpAll(_loadInter);
  r9Tests();

  group('R8 More: the top card', () {
    const longName = 'Vallabha Sign Services and Digital Printing Works';

    for (final width in [360.0, 390.0]) {
      for (final dark in [false, true]) {
        testWidgets('the full name wraps, nothing is cut (${width.toInt()} px, '
            '${dark ? 'dark' : 'light'})', (tester) async {
          BusinessSettings.isGstRegistered.value = true;
          await _pump(
            tester,
            Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: MoreBusinessCard(
                  profile: const {
                    'name': longName,
                    'gstin': '29AAAPL1234C1ZV',
                    'city': 'Shivamogga',
                  },
                  onEdit: () {},
                ),
              ),
            ),
            width: width,
            dark: dark,
          );
          expect(find.text(longName), findsOneWidget);
          expect(find.text('GSTIN 29AAAPL1234C1ZV'), findsOneWidget);
          // Initials when no logo is uploaded.
          expect(find.text('VS'), findsOneWidget);
          _expectNothingCut(tester);
          // The pencil: 44 px or more, labelled for screen readers.
          final pencil = find.byKey(const ValueKey('more-edit-business'));
          expect(tester.getSize(pencil).width, greaterThanOrEqualTo(44));
          expect(tester.getSize(pencil).height, greaterThanOrEqualTo(44));
          expect(find.byTooltip('Edit business profile'), findsOneWidget);
          expect(find.text('Edit'), findsNothing);
        });
      }
    }

    test('the small line: GSTIN when registered, else the town', () {
      const profile = {'gstin': '29AAAPL1234C1ZV', 'city': 'Sagar'};
      expect(
        MoreBusinessCard.subtitleOf(profile, gst: true),
        'GSTIN 29AAAPL1234C1ZV',
      );
      expect(MoreBusinessCard.subtitleOf(profile, gst: false), 'Sagar');
      expect(
        MoreBusinessCard.subtitleOf(const {'district': 'Udupi'}, gst: false),
        'Udupi',
      );
      expect(MoreBusinessCard.initialsOf(''), 'S');
      expect(MoreBusinessCard.initialsOf('malnad kitchen'), 'MK');
    });

    testWidgets('a view-only login has no pencil', (tester) async {
      await _pump(
        tester,
        const Scaffold(body: MoreBusinessCard(profile: {'name': 'Shop'})),
      );
      expect(find.byKey(const ValueKey('more-edit-business')), findsNothing);
    });
  });

  group('R8 Business details', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      BusinessSettings.isGstRegistered.value = true;
      BusinessSettings.profile.value = const {
        'name': 'Malnad Kitchen',
        'phone': '9036426630',
        'whatsapp': '',
        'gstin': '29EMLPS9051L1Z1',
        'pan': 'EMLPS9051L',
        'addressLine1': 'Ratnamma Madhava Rao Road',
        'city': 'Shivamogga',
        'district': 'Shivamogga',
        'businessState': 'Karnataka',
        'pincode': '577201',
      };
    });

    for (final width in [360.0, 390.0]) {
      for (final dark in [false, true]) {
        testWidgets('the short screen (${width.toInt()} px, '
            '${dark ? 'dark' : 'light'})', (tester) async {
          await _pump(
            tester,
            const BusinessDetailsPage(loginEmail: 'owner@example.com'),
            width: width,
            dark: dark,
          );
          expect(find.text('Business details'), findsOneWidget);
          expect(
            find.textContaining('Business name', findRichText: true),
            findsWidgets,
          );
          expect(
            find.textContaining('Phone', findRichText: true),
            findsWidgets,
          );
          expect(
            find.textContaining('WhatsApp number', findRichText: true),
            findsWidgets,
          );
          expect(
            find.textContaining('PIN code', findRichText: true),
            findsWidgets,
          );
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('details-all-settings')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          // The login email: read-only, with a lock and the support note.
          final email = tester.widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('details-login-email')),
              matching: find.byType(TextField),
            ),
          );
          expect(email.readOnly, isTrue);
          expect(email.controller!.text, 'owner@example.com');
          expect(find.text(loginEmailNote), findsOneWidget);
          expect(find.byIcon(Icons.lock_outline), findsWidgets);
          // GSTIN and PAN are shown, read-only.
          for (final value in ['29EMLPS9051L1Z1', 'EMLPS9051L']) {
            final field = tester.widget<TextField>(
              find.ancestor(
                of: find.text(value),
                matching: find.byType(TextField),
              ),
            );
            expect(field.readOnly, isTrue, reason: value);
          }
          expect(find.text('Save'), findsOneWidget);
          expect(find.text('All business settings →'), findsOneWidget);
          _expectNothingCut(tester);
        });
      }
    }

    testWidgets('a wrong WhatsApp number is refused', (tester) async {
      await _pump(
        tester,
        const BusinessDetailsPage(loginEmail: 'owner@example.com'),
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('details-whatsapp')),
          matching: find.byType(TextField),
        ),
        '12345',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('details-save')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('details-save')));
      await tester.pumpAndSettle();
      expect(find.text('Check the fields marked in red.'), findsOneWidget);
    });
  });
}

void r9Tests() {
  group('R9 Settings', () {
    for (final width in [360.0, 390.0]) {
      testWidgets('colour tiles: 3 per row, same height, names never cut '
          '(${width.toInt()} px)', (tester) async {
        await _pump(
          tester,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tile = (constraints.maxWidth - 20) / 3;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 12,
                    children: [
                      for (final palette in InvoicePalette.options)
                        InvoiceColourSwatch(
                          palette: palette,
                          width: tile,
                          selected: palette.id == 'black-grey',
                          onTap: () {},
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          width: width,
        );
        final tiles = find.byType(InvoiceColourSwatch);
        expect(tiles, findsNWidgets(10));
        final heights = {
          for (final e in tiles.evaluate())
            tester.getSize(find.byWidget(e.widget)).height,
        };
        expect(heights, hasLength(1), reason: '$heights');
        // Three on the first row.
        final tops = [
          for (final e in tiles.evaluate().take(4))
            tester.getTopLeft(find.byWidget(e.widget)).dy,
        ];
        expect(tops[0], tops[1]);
        expect(tops[1], tops[2]);
        expect(tops[3], greaterThan(tops[2]));
        expect(find.text('Black & Grey'), findsOneWidget);
        expect(find.text('Best for printing'), findsOneWidget);
        _expectNothingCut(tester);
      });
    }

    testWidgets('unsaved changes: Save, Discard or Keep editing', (
      tester,
    ) async {
      final answers = <UnsavedChoice>[];
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  answers.add(await askUnsavedChanges(context)),
              child: const Text('Leave'),
            ),
          ),
        ),
      );
      for (final (key, choice) in [
        ('unsaved-save', UnsavedChoice.save),
        ('unsaved-discard', UnsavedChoice.discard),
        ('unsaved-keep-editing', UnsavedChoice.keepEditing),
      ]) {
        await tester.tap(find.text('Leave'));
        await tester.pumpAndSettle();
        expect(find.text(unsavedChangesMessage), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
        expect(find.text('Discard'), findsOneWidget);
        expect(find.text('Keep editing'), findsOneWidget);
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(answers.last, choice);
      }
    });

    test('the guard decides whether the app may leave', () async {
      expect(await UnsavedChanges.mayLeave(), isTrue);
      Future<bool> stay() async => false;
      UnsavedChanges.register(stay);
      expect(await UnsavedChanges.mayLeave(), isFalse);
      UnsavedChanges.unregister(stay);
      expect(await UnsavedChanges.mayLeave(), isTrue);
    });

    testWidgets('a device preference shows "Applied" for a moment', (
      tester,
    ) async {
      final theme = ValueNotifier(ThemeMode.light);
      await _pump(
        tester,
        Scaffold(
          body: Center(child: AppliedTick(listenable: theme)),
        ),
      );
      double opacity() =>
          tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
      expect(opacity(), 0);
      theme.value = ThemeMode.dark;
      await tester.pump();
      expect(opacity(), 1);
      expect(find.text('Applied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(opacity(), 0);
    });

    test('offline messages say what needs internet', () {
      expect(
        profileSavedOfflineMessage,
        "You're offline. Your changes are saved on this phone and will "
        "upload when you're back online.",
      );
      expect(pincodeOffline, contains('needs internet'));
      expect(gstinOffline, contains('needs internet'));
    });
  });
}
