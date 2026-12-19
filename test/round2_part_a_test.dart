// Change request of 20 Dec 2026 (round 2), Part A: bugs R1 to R7.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/district_names.dart';
import 'package:simplek/india_states.dart';
import 'package:simplek/app_lock.dart';
import 'package:simplek/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/app_theme.dart';
import 'package:simplek/motion.dart';
import 'package:simplek/pin_address.dart';
import 'package:simplek/paging.dart';
import 'package:simplek/ui_kit.dart';

Map<String, dynamic> _invoice(String id) => {'id': id, 'customer_name': id};

void main() {
  group('R1: each invoice appears once', () {
    test('uniqueById keeps the first copy, in order', () {
      final rows = uniqueById([
        _invoice('a'),
        _invoice('b'),
        _invoice('a'),
        {'no_id': true},
        {'no_id': true},
        _invoice('c'),
        _invoice('b'),
      ]);
      expect(rows.map((r) => r['id']), ['a', 'b', null, null, 'c']);
    });

    test('a page that repeats a row (saved between pages) adds it once',
        () async {
      // 30 invoices on the server; one more is saved after page 1 loads,
      // so page 2 starts with the last row of page 1 again.
      var server = [for (var i = 30; i >= 1; i--) _invoice('$i')];
      Future<PageResult> fetch(int from, int to) async => PageResult(
        server.skip(from).take(to - from + 1).toList(),
        server.length,
      );
      final rows = PagedRows(fetch)..appending = true;
      await rows.goTo(1);
      expect(rows.rows, hasLength(25));
      server = [_invoice('31'), ...server];
      await rows.loadMore();
      // Page 2 starts with "6" again: it is shown once. The new invoice
      // ("31") is at the top and shows on the next refresh.
      var ids = rows.rows.map((r) => r['id']).toList();
      expect(ids, [for (var i = 30; i >= 1; i--) '$i']);
      // The count says 31, so one more page is asked for; it only repeats
      // "1", and the list stops there.
      await rows.loadMore();
      ids = rows.rows.map((r) => r['id']).toList();
      expect(ids, hasLength(30));
      expect(rows.hasMore, isFalse);
      await rows.refresh();
      expect(rows.rows.first['id'], '31');
    });

    test('the offline copy and the server page together show each once',
        () async {
      // Page 1 from the server; page 2 from the phone's copy, which holds
      // every invoice (the connection dropped in between).
      final all = [for (var i = 1; i <= 30; i++) _invoice('$i')];
      var online = true;
      Future<PageResult> fetch(int from, int to) async {
        if (online) {
          return PageResult(all.skip(from).take(to - from + 1).toList(), 30);
        }
        // A copy that is a little behind: one row the server page had is
        // listed again at the start of the next page.
        final copy = [all[24], ...all.skip(25)];
        return PageResult(copy, 30);
      }

      final rows = PagedRows(fetch)..appending = true;
      await rows.goTo(1);
      online = false;
      await rows.loadMore();
      final ids = rows.rows.map((r) => r['id']).toList();
      expect(ids, [for (var i = 1; i <= 30; i++) '$i']);
      expect(rows.total, 30);
      expect(rows.pagesShown, 2);
    });

    test('a page that only repeats rows stops "Show more"', () async {
      final page = [for (var i = 1; i <= 25; i++) _invoice('$i')];
      Future<PageResult> fetch(int from, int to) async =>
          PageResult(page, 40); // a stale count; the rows never change
      final rows = PagedRows(fetch)..appending = true;
      await rows.goTo(1);
      expect(rows.hasMore, isTrue);
      await rows.loadMore();
      expect(rows.rows, hasLength(25));
      expect(rows.hasMore, isFalse);
    });

    testWidgets('rows that scroll into view do not animate', (tester) async {
      final controller = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: controller,
            children: [
              for (var i = 0; i < 40; i++)
                StaggerIn(
                  index: 0,
                  child: SizedBox(height: 80, child: Text('Row $i')),
                ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.jumpTo(2000);
      await tester.pump();
      // Built after the jump: fully shown in the very first frame.
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(of: find.text('Row 30'), matching: find.byType(FadeTransition))
            .first,
      );
      expect(fade.opacity.value, 1);
    });
  });

  group('R5: the PIN code fills State, District and City/Town', () {
    setUpAll(() {
      IndiaDistricts.loadFromJson(
        File('assets/data/states_districts.json').readAsStringSync(),
      );
    });

    test("the owner's list: old names map to the LGD district", () {
      for (final (old, lgd) in [
        ('Shimoga', 'Shivamogga'),
        ('Mysore', 'Mysuru'),
        ('Bangalore', 'Bengaluru Urban'),
        ('Bangalore Rural', 'Bengaluru Rural'),
        ('Belgaum', 'Belagavi'),
        ('Gulbarga', 'Kalaburagi'),
        ('Bellary', 'Ballari'),
        ('Bijapur', 'Vijayapura'),
        ('Tumkur', 'Tumakuru'),
        ('Chikmagalur', 'Chikkamagaluru'),
        ('Chamrajnagar', 'Chamarajanagar'),
        ('Davangere', 'Davanagere'),
        ('Bagalkot', 'Bagalkote'),
        ('Chickballapur', 'Chikkaballapura'),
        ('Ramanagar', 'Bengaluru South'),
        ('Yadgiri', 'Yadgir'),
        ('SHIVAMOGGA', 'Shivamogga'),
        ('Dakshina Kannada', 'Dakshina Kannada'),
        ('Udupi', 'Udupi'),
      ]) {
        expect(IndiaDistricts.match('Karnataka', old), lgd, reason: old);
      }
    });

    test('other states, and names used in two states', () {
      for (final (state, old, lgd) in [
        ('Kerala', 'Trivandrum', 'Thiruvananthapuram'),
        ('Kerala', 'Calicut', 'Kozhikode'),
        ('Tamil Nadu', 'Tuticorin', 'Thoothukkudi'),
        ('Tamil Nadu', 'Nilgiris', 'The Nilgiris'),
        ('Tamil Nadu', 'Kanyakumari', 'Kanniyakumari'),
        ('Maharashtra', 'Ahmednagar', 'Ahilyanagar'),
        ('Maharashtra', 'Aurangabad', 'Chhatrapati Sambhajinagar'),
        ('Maharashtra', 'Osmanabad', 'Dharashiv'),
        ('Bihar', 'Aurangabad', 'Aurangabad'),
        ('Chhattisgarh', 'Bijapur', 'Bijapur'),
        ('Haryana', 'Gurgaon', 'Gurugram'),
        ('Uttar Pradesh', 'Allahabad', 'Prayagraj'),
        ('Uttar Pradesh', 'Faizabad', 'Ayodhya'),
        ('Madhya Pradesh', 'Hoshangabad', 'Narmadapuram'),
        ('Odisha', 'Cuttack', 'Kataka'),
        ('Odisha', 'Balasore', 'Baleshwar'),
        ('Andhra Pradesh', 'Anantapur', 'Ananthapuramu'),
        ('Andhra Pradesh', 'Cuddapah', 'Y.s.r. Kadapa'),
        ('Telangana', 'K.V.Rangareddy', 'Ranga Reddy'),
        ('Gujarat', 'Kutch', 'Kachchh'),
        ('Gujarat', 'Panchmahals', 'Panch Mahals'),
        ('Punjab', 'Mohali', 'S.a.s Nagar'),
        ('West Bengal', 'Calcutta', 'Kolkata'),
        ('West Bengal', 'North 24 Parganas', 'North 24 Parganas'),
        ('Delhi', 'South Delhi', 'South'),
        ('Delhi', 'New Delhi', 'New Delhi'),
        ('Jharkhand', 'East Singhbhum', 'East Singhbum'),
        ('Rajasthan', 'Chittaurgarh', 'Chittorgarh'),
      ]) {
        expect(IndiaDistricts.match(state, old), lgd, reason: '$state $old');
      }
    });

    test('near spellings match; unrelated names do not', () {
      expect(IndiaDistricts.match('Kerala', 'Pathanamthita'), 'Pathanamthitta');
      expect(IndiaDistricts.match('Tamil Nadu', 'Tiruchirapalli'),
          'Tiruchirappalli');
      expect(IndiaDistricts.match('Karnataka', 'Bhadravathi'), isNull);
      expect(IndiaDistricts.match('Karnataka', 'Sagar'), isNull);
      expect(IndiaDistricts.match('Karnataka', ''), isNull);
    });

    test("India Post's old state names are known", () {
      expect(stateNamed('Orissa')?.name, 'Odisha');
      expect(stateNamed('Pondicherry')?.name, 'Puducherry');
      expect(stateNamed('Chattisgarh')?.name, 'Chhattisgarh');
      expect(stateNamed('Daman & Diu')?.name,
          'Dadra and Nagar Haveli and Daman and Diu');
      expect(districtKey('S.A.S. Nagar'), 'sasnagar');
    });

    test('577201: Karnataka, Shivamogga, City Shivamogga, no post office list',
        () {
      // As India Post answers for 577201 (the owner's picture).
      final found = PinAddress.from([
        for (final name in [
          'Jayanagar ND',
          'Ravindranagr-shimoga',
          'Shimoga',
          'Shimoga Ambedkarnagar',
          'Shimoga District Office',
          'Shimoga Railway Station',
        ])
          PostOffice(name, 'Shimoga', 'Shimoga', 'Karnataka'),
      ]);
      expect(found.state, 'Karnataka');
      expect(found.districts, ['Shivamogga']);
      expect(found.district, 'Shivamogga');
      expect(found.cityFor(), 'Shivamogga');
    });

    test('the taluk is the town; "NA" falls back to the district', () {
      final taluk = PinAddress.from([
        const PostOffice('Bhadravathi', 'Bhadravathi', 'Shimoga', 'Karnataka'),
        const PostOffice('New Town', 'Bhadravathi', 'Shimoga', 'Karnataka'),
      ]);
      expect(taluk.cityFor(), 'Bhadravathi');
      final none = PinAddress.from([
        const PostOffice('Kasba', 'NA', 'Mysore', 'Karnataka'),
      ]);
      expect(none.district, 'Mysuru');
      expect(none.cityFor(), 'Mysuru');
    });

    test('two districts for one PIN: those two only, to choose from', () {
      final found = PinAddress.from([
        const PostOffice('A', 'Hosanagara', 'Shimoga', 'Karnataka'),
        const PostOffice('B', 'Hosanagara', 'Shimoga', 'Karnataka'),
        const PostOffice('C', 'Koppa', 'Chikmagalur', 'Karnataka'),
      ]);
      expect(found.districts, ['Shivamogga', 'Chikkamagaluru']);
      expect(found.district, isNull);
      expect(found.cityFor('Chikkamagaluru'), 'Koppa');
    });

    test('an unknown state fills nothing', () {
      final found = PinAddress.from([
        const PostOffice('X', 'Y', 'Z', 'Atlantis'),
      ]);
      expect(found.state, isNull);
      expect(found.districts, isEmpty);
    });

    testWidgets('no server: the spinner stops and says what to do',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: simplekTheme(Brightness.dark),
          home: const BusinessOnboardingPage(
            ownerName: 'Akshay',
            businessName: 'Malnad Kitchen',
            mobile: '9036426630',
            minimal: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pin = find.widgetWithText(TextFormField, '6 digits, e.g. 577201');
      await tester.scrollUntilVisible(
        pin,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(pin, '577201');
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text(pincodeNotFound), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('post office'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('every alias names a real LGD district of its state', () {
      for (final MapEntry(key: code, value: aliases)
          in districtAliases.entries) {
        final state = stateForGstCode(code)!.name;
        final list = IndiaDistricts.of(state);
        for (final lgd in aliases.values) {
          expect(list, contains(lgd), reason: '$state: $lgd');
        }
      }
    });
  });

  group('R7: Settings → Lock after', () {
    for (final width in [360.0, 390.0]) {
      for (final dark in [false, true]) {
        testWidgets('label on its own line, choice under it, ${width.toInt()} px '
            '${dark ? 'dark' : 'light'}', (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              theme: simplekTheme(dark ? Brightness.dark : Brightness.light),
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(16),
                  child: Card(child: AppLockAfterChoice()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final label = tester.getRect(find.text('Lock after'));
          final choice = tester.getRect(
            find.byKey(const ValueKey('app-lock-after')),
          );
          // One line of text, not one letter per line.
          expect(label.height, lessThan(30));
          expect(label.width, greaterThan(60));
          // The choice sits under the label, nearly the full width.
          expect(choice.top, greaterThanOrEqualTo(label.bottom));
          expect(choice.width, greaterThan(width - 80));
          expect(find.textContaining('(default)'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('R2: the floating button', () {
    testWidgets('shrinks to a round "+" while the list is scrolled',
        (tester) async {
      final collapsed = ValueNotifier(false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            floatingActionButton: CreateButton(
              label: 'Create',
              onPressed: () {},
              collapsed: collapsed,
            ),
          ),
        ),
      );
      expect(find.text('Create'), findsOneWidget);
      collapsed.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Create'), findsNothing);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byTooltip('Create'), findsOneWidget);
    });
  });
}
