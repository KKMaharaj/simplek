// C7 (13 Dec 2026): the fingerprint is asked only after "Lock after"
// (30 minutes by default) away from Simplek, even after the app was closed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/app_lock.dart';

Widget _gate() => MaterialApp(
  home: AppLockGate(
    onUsePassword: () async {},
    child: const Scaffold(body: Text('Home')),
  ),
);

Future<void> _load({required int minutesAgo, int? lockAfter}) async {
  SharedPreferences.setMockInitialValues({
    'app_lock_enabled_u1': true,
    'app_lock_last_used_u1': DateTime.now()
        .subtract(Duration(minutes: minutesAgo))
        .millisecondsSinceEpoch,
    if (lockAfter != null) 'app_lock_after_minutes_u1': lockAfter,
  });
  await AppLock.load('u1');
}

void main() {
  test('due only after the chosen time', () {
    final now = DateTime(2026, 12, 13, 12);
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
    expect(AppLock.defaultLockAfterMinutes, 30);
    expect(AppLock.isDue(now, lastUsed: ago(29), lockAfter: 30), isFalse);
    expect(AppLock.isDue(now, lastUsed: ago(30), lockAfter: 30), isTrue);
    expect(AppLock.isDue(now, lastUsed: ago(4), lockAfter: 5), isFalse);
    expect(AppLock.isDue(now, lastUsed: ago(59), lockAfter: 60), isFalse);
    expect(AppLock.isDue(now, lastUsed: ago(0), lockAfter: 0), isTrue);
    expect(
      AppLock.lockAfterChoices.map((c) => c.$2),
      ['Immediately', '5 minutes', '30 minutes', '1 hour'],
    );
    expect(
      appLockSummary(30),
      "Asked when Simplek hasn't been used for 30 minutes.",
    );
  });

  testWidgets('used 10 minutes ago: opens straight in', (tester) async {
    await _load(minutesAgo: 10);
    expect(AppLock.lockAfterMinutes.value, 30);
    await tester.pumpWidget(_gate());
    await tester.pump();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Simplek is locked'), findsNothing);
  });

  testWidgets('used 31 minutes ago: asks once', (tester) async {
    await _load(minutesAgo: 31);
    await tester.pumpWidget(_gate());
    await tester.pump();
    expect(find.text('Simplek is locked'), findsOneWidget);
  });

  testWidgets('"Lock after: Immediately" always asks', (tester) async {
    await _load(minutesAgo: 1, lockAfter: 0);
    await tester.pumpWidget(_gate());
    await tester.pump();
    expect(find.text('Simplek is locked'), findsOneWidget);
  });

  testWidgets('opening records the time on the phone', (tester) async {
    await _load(minutesAgo: 10);
    await tester.pumpWidget(_gate());
    await tester.pump();
    final saved = (await SharedPreferences.getInstance()).getInt(
      'app_lock_last_used_u1',
    );
    expect(
      DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(saved!)),
      lessThan(const Duration(minutes: 1)),
    );
  });

  testWidgets('the Lock after choice saves per account', (tester) async {
    await _load(minutesAgo: 10);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLockAfterChoice())),
    );
    await tester.tap(find.byKey(const ValueKey('app-lock-after')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour').last);
    await tester.pumpAndSettle();
    expect(AppLock.lockAfterMinutes.value, 60);
    expect(
      (await SharedPreferences.getInstance()).getInt(
        'app_lock_after_minutes_u1',
      ),
      60,
    );
  });
}
