// C6 (13 Dec 2026): "Set up later" for the business set-up.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

Widget _page({Future<void> Function()? later, bool minimal = false}) =>
    MaterialApp(
      theme: simplekTheme(Brightness.light),
      home: BusinessOnboardingPage(
        ownerName: 'Akhil',
        businessName: 'Malnad Kitchen',
        mobile: '9036426630',
        onSetUpLater: later,
        minimal: minimal,
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('set-up is skipped after Set up later, and for accountants', () {
    expect(needsBusinessSetup(hasProfile: false, sharedBusinesses: 0), isTrue);
    expect(
      needsBusinessSetup(
        hasProfile: false,
        sharedBusinesses: 0,
        setUpLater: true,
      ),
      isFalse,
    );
    expect(needsBusinessSetup(hasProfile: false, sharedBusinesses: 2), isFalse);
    expect(needsBusinessSetup(hasProfile: true, sharedBusinesses: 0), isFalse);
  });

  testWidgets('a normal sign-up can choose Set up later', (tester) async {
    var later = false;
    await tester.pumpWidget(_page(later: () async => later = true));
    await tester.pumpAndSettle();
    expect(find.text('Set up your business'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-up-later')));
    expect(later, isTrue);
  });

  testWidgets('without the callback there is no Set up later', (tester) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    expect(find.text('Set up later'), findsNothing);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('before a first invoice: one short step', (tester) async {
    await tester.pumpWidget(_page(minimal: true));
    await tester.pumpAndSettle();
    expect(find.text('Your business details'), findsOneWidget);
    expect(
      find.text('Needed before your first invoice or quotation.'),
      findsOneWidget,
    );
    expect(find.text('Save and continue'), findsOneWidget);
    expect(find.textContaining('1. Business'), findsNothing);
    expect(find.text('Log out'), findsNothing);
    expect(find.byKey(const ValueKey('business-pan')), findsOneWidget);
  });
}
