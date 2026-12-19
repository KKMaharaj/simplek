// C5 (13 Dec 2026): accountant invite and My clients. The server side is in
// supabase/tests/20261215_accountant_invites_regressions.sql.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: simplekTheme(Brightness.light), home: home);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyClients.hasOwnBusiness.value = true;
  });

  test('the owner sees how far each accountant has got', () {
    expect(accountantStatus({}), 'Invited, not joined yet');
    expect(
      accountantStatus({'joined_at': '2026-12-10T09:00:00+05:30'}),
      'Joined on 10 Dec',
    );
    expect(
      accountantStatus({
        'joined_at': '2026-12-10T09:00:00+05:30',
        'last_opened_at': '2026-12-12T11:00:00+05:30',
      }),
      'Last opened 12 Dec',
    );
  });

  test('a copied link with extra text at its end still opens', () {
    final code = 'ab' * 32;
    expect(inviteToken(code), code);
    expect(inviteToken('$code.'), code);
    expect(inviteToken('$code%20thanks'), code);
    expect(inviteToken(code.toUpperCase()), code);
    expect(inviteToken('short'), 'short');
  });

  test('the sign-in link for an invite comes back with the invite', () {
    // 19 Dec 2026: the invite link alone lets nobody in; the accountant
    // proves the email, and the same invite is then used.
    expect(
      inviteReturnUrl('https://simplek.in/app/', 'abc'),
      'https://simplek.in/app/?accept=abc',
    );
    expect(
      inviteReturnUrl('https://simplek.in/app/?tab=home', 'abc'),
      'https://simplek.in/app/?tab=home&accept=abc',
    );
    // Off the web the link opens the app itself.
    expect(
      inviteReturnUrl('simplek://login-callback/', 'abc'),
      'simplek://login-callback/',
    );
  });

  test('the WhatsApp and SMS invite carries the link', () {
    final text = accountantInviteMessage(
      'Malnad Kitchen',
      'https://simplek.in/app/?accept=abc',
    );
    expect(text, contains('accountant for Malnad Kitchen on Simplek'));
    expect(text, contains('works once, within 7 days'));
    expect(text, endsWith('https://simplek.in/app/?accept=abc'));
  });

  test('an invited accountant never sees business set-up', () {
    expect(needsBusinessSetup(hasProfile: false, sharedBusinesses: 1), isFalse);
  });

  testWidgets('My clients lists every business, with its details', (
    tester,
  ) async {
    MyClients.hasOwnBusiness.value = false;
    await tester.pumpWidget(
      _app(
        MyClientsPage(
          home: true,
          loader: () async => [
            {
              'owner_id': 'a',
              'business_name': 'Malnad Kitchen',
              'gstin': '29EMLPS9051L1Z1',
              'city': 'Mysuru',
              'invoices_this_month': 3,
              'last_invoice': '2026-12-11',
            },
            {
              'owner_id': 'b',
              'business_name': 'Coastal Traders',
              'gstin': '',
              'city': 'Kochi',
              'invoices_this_month': 1,
              'last_invoice': null,
            },
            {'owner_id': 'c', 'business_name': 'Support', 'support': true},
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My clients'), findsOneWidget);
    expect(find.text('Malnad Kitchen'), findsOneWidget);
    expect(
      find.text(
        'GSTIN 29EMLPS9051L1Z1 · Mysuru\n'
        '3 invoices this month · Last invoice 11 Dec 2026',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Kochi\n1 invoice this month · No invoices yet'),
      findsOneWidget,
    );
    expect(find.text('Support'), findsNothing);
    expect(MyClients.count.value, 2);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-own-business')), findsOneWidget);
  });

  testWidgets('no clients yet: says how they appear', (tester) async {
    await tester.pumpWidget(_app(MyClientsPage(loader: () async => [])));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No business has added you yet'),
      findsOneWidget,
    );
  });

  testWidgets('an invited accountant is asked to set a password', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ForcedPasswordPage(
          onDone: () async {},
          reason: NewPasswordReason.invited,
        ),
      ),
    );
    expect(find.text('Set your password'), findsOneWidget);
    expect(find.textContaining('Welcome to Simplek.'), findsOneWidget);
  });
}
