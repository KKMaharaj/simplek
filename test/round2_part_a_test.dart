// Change request of 20 Dec 2026 (round 2), Part A: bugs R1 to R7.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/motion.dart';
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
