// C16 (13 Dec 2026): the welcome tour.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

Future<void> _phone(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(360, 640), Size(390, 844)]) {
    testWidgets('four screens, Skip, Next and Start free at $size', (
      tester,
    ) async {
      await _phone(tester, size);
      bool? signup;
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.light),
          home: WelcomeTourPage(onFinished: (value) => signup = value),
        ),
      );
      await tester.pumpAndSettle();
      expect(await WelcomeTour.seen(), isFalse);
      for (final (index, (title, _)) in WelcomeTour.slides.indexed) {
        expect(find.text(title), findsOneWidget, reason: title);
        if (index < 3) {
          expect(find.byKey(const ValueKey('tour-skip')), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('tour-next')));
          await tester.pumpAndSettle();
        }
      }
      expect(find.byKey(const ValueKey('tour-skip')), findsNothing);
      expect(find.text('GSTR-1 report'), findsOneWidget);
      expect(find.text('A login for your accountant'), findsOneWidget);
      expect(
        find.text('First 50 invoices free · No card needed'),
        findsOneWidget,
      );
      expect(find.text('I already have an account'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tour-start-free')));
      await tester.pumpAndSettle();
      expect(signup, isTrue);
      expect(await WelcomeTour.seen(), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Skip goes to login and is remembered', (tester) async {
    bool? signup;
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: WelcomeTourPage(onFinished: (value) => signup = value),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tour-skip')));
    await tester.pumpAndSettle();
    expect(signup, isFalse);
    expect(await WelcomeTour.seen(), isTrue);
  });

  testWidgets('Take the tour from Help ends with Done', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.dark),
        home: const WelcomeTourPage(),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Start free'), findsNothing);
  });

  testWidgets('the web login points', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: simplekTheme(Brightness.light),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: 400, child: WelcomeTourPoints()),
          ),
        ),
      ),
    );
    for (final (title, _) in WelcomeTour.slides) {
      expect(find.text(title), findsOneWidget);
    }
  });
}
