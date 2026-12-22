// Part O1 (29 Nov 2026): the phone's full copy of the business. The
// server's side is in supabase/tests/20261216_offline_copy_regressions.sql.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/offline/local_tables.dart';
import 'package:simplek/offline/offline_copy.dart';

class _Server {
  final Map<String, List<Map<String, dynamic>>> rows = {
    for (final table in copiedTables) table: [],
  };
  final calls = <String>[];
  DateTime now = DateTime.utc(2026, 12, 14, 10);

  Future<Map<String, dynamic>> fetch(String table, DateTime? since) async {
    calls.add('$table ${since == null ? 'all' : 'since'}');
    return {
      'server_time': now.toIso8601String(),
      'rows': [
        for (final row in rows[table]!)
          if (since == null
              ? row['deleted_at'] == null
              : DateTime.parse(row['updated_at'] as String).isAfter(since))
            row,
      ],
    };
  }
}

Map<String, dynamic> _row(
  String id,
  DateTime at, [
  Map<String, dynamic>? more,
]) => {'id': id, 'updated_at': at.toIso8601String(), ...?more};

void main() {
  test(
    'the first download copies everything, then only what changed',
    () async {
      final server = _Server();
      final t0 = server.now;
      server.rows['customers']!.add(_row('c1', t0, {'name': 'Asha'}));
      server.rows['invoices']!.add(
        _row('i1', t0, {
          'invoice_number': 'INV/1',
          'items': [
            {'id': 'l1', 'item_name': 'Tea'},
          ],
        }),
      );
      server.rows['payments']!.add(_row('p1', t0, {'invoice_id': 'i1'}));
      final tables = MemoryTables();
      final copy = OfflineCopy(tables);
      await copy.load();
      expect(copy.complete, isFalse);
      final progress = <String>[];
      await copy.pull(
        server.fetch,
        onProgress: (d, o) => progress.add('$d/$o'),
      );
      expect(copy.complete, isTrue);
      // Customers, products, invoices, quotations, payments and (R21)
      // stock rows.
      expect(progress.first, '0/6');
      expect(progress.last, '6/6');
      expect(copy.byId('customers', 'c1')!['name'], 'Asha');
      expect((copy.byId('invoices', 'i1')!['items'] as List).length, 1);
      expect(server.calls.every((c) => c.endsWith('all')), isTrue);

      // Kept on the phone: a new copy object reads the same data.
      final again = OfflineCopy(tables);
      await again.load();
      expect(again.complete, isTrue);
      expect(again.count('payments'), 1);

      // Next time: only rows changed since the last download (less overlap).
      server.calls.clear();
      server.now = t0.add(const Duration(hours: 1));
      server.rows['customers']!.add(
        _row('c2', t0.add(const Duration(minutes: 30)), {'name': 'Ravi'}),
      );
      await again.pull(server.fetch);
      expect(server.calls.every((c) => c.endsWith('since')), isTrue);
      expect(again.byId('customers', 'c2')!['name'], 'Ravi');
      expect(again.count('customers'), 2);
    },
  );

  test('a deleted invoice leaves the phone with its payments', () async {
    final copy = OfflineCopy(MemoryTables());
    await copy.load();
    await copy.applyServerRows('invoices', [
      {'id': 'i1'},
      {'id': 'i2'},
    ]);
    await copy.applyServerRows('payments', [
      {'id': 'p1', 'invoice_id': 'i1'},
      {'id': 'p2', 'invoice_id': 'i2'},
    ]);
    await copy.applyServerRows('invoices', [
      {'id': 'i1', 'deleted_at': '2026-12-14T10:00:00Z'},
    ]);
    expect(copy.byId('invoices', 'i1'), isNull);
    expect(copy.byId('payments', 'p1'), isNull);
    expect(copy.byId('payments', 'p2'), isNotNull);
  });

  test(
    'a change waiting to upload is never overwritten by a download',
    () async {
      final copy = OfflineCopy(MemoryTables());
      await copy.load();
      await copy.saveLocal('customers', {'id': 'c1', 'name': 'Mine'});
      await copy.applyServerRows('customers', [
        {'id': 'c1', 'name': 'Theirs'},
      ], replaceAll: true);
      expect(copy.byId('customers', 'c1')!['name'], 'Mine');
      await copy.markUploaded('customers', {'id': 'c1', 'name': 'Mine'});
      expect(copy.byId('customers', 'c1')!['_pending'], isNull);
      await copy.applyServerRows('customers', [
        {'id': 'c1', 'name': 'Theirs'},
      ]);
      expect(copy.byId('customers', 'c1')!['name'], 'Theirs');
    },
  );

  test('a full download drops rows the server no longer has', () async {
    final copy = OfflineCopy(MemoryTables());
    await copy.load();
    await copy.applyServerRows('products', [
      {'id': 'a'},
      {'id': 'b'},
    ]);
    await copy.saveLocal('products', {'id': 'new'});
    await copy.applyServerRows('products', [
      {'id': 'a'},
    ], replaceAll: true);
    expect(copy.byId('products', 'b'), isNull);
    expect(copy.byId('products', 'a'), isNotNull);
    expect(copy.byId('products', 'new'), isNotNull);
  });

  test('log-out forgets the copy but keeps what waits to upload', () async {
    final tables = MemoryTables();
    final copy = OfflineCopy(tables);
    await copy.load();
    await copy.applyServerRows('customers', [
      {'id': 'c1'},
    ]);
    await copy.saveLocal('customers', {'id': 'c2'});
    await tables.addOutbox('customer', 'c2', {'id': 'c2'});
    await tables.setMeta('device_code', 'P1');
    await tables.setMeta('counter_invoice_P1_2026', '7');
    await copy.forget();
    expect(await tables.meta('device_code'), 'P1');
    expect(await tables.meta('counter_invoice_P1_2026'), '7');
    expect(await tables.meta('since_customers'), isNull);
    final reopened = OfflineCopy(tables);
    await reopened.load();
    expect(reopened.complete, isFalse);
    expect(reopened.byId('customers', 'c1'), isNull);
    expect(reopened.byId('customers', 'c2'), isNotNull);
    expect((await tables.outbox()).length, 1);
  });

  test('the outbox keeps the order and one entry per record', () async {
    final tables = MemoryTables();
    await tables.addOutbox('customer', 'c1', {'v': 1});
    await tables.addOutbox('invoice', 'i1', {'v': 1});
    await tables.addOutbox('customer', 'c1', {'v': 2});
    final items = await tables.outbox();
    expect(items.map((o) => o.entityId), ['c1', 'i1']);
    expect(items.first.payload['v'], 2);
    await tables.markOutbox(
      items.first.seq,
      error: 'Bad GSTIN',
      rejected: true,
    );
    expect((await tables.outbox()).first.rejected, isTrue);
    await tables.removeOutbox(items.first.seq);
    expect((await tables.outbox()).single.entityId, 'i1');
  });
}
