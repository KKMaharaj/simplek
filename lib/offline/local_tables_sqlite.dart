import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'local_tables.dart';

/// [account]'s database in the app's private storage
/// (`simplek_<account>.db`).
Future<LocalTables> openLocalTables(String account) async {
  final safe = account.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
  final path = p.join(await getDatabasesPath(), 'simplek_$safe.db');
  final db = await openDatabase(
    path,
    version: 1,
    onCreate: (db, version) async {
      await db.execute(
        'create table rows (tbl text not null, id text not null, '
        'data text not null, primary key (tbl, id))',
      );
      await db.execute(
        'create table meta (key text primary key, value text not null)',
      );
      await db.execute(
        'create table outbox (seq integer primary key autoincrement, '
        'kind text not null, entity_id text not null, payload text not null, '
        'created_at text not null, attempts integer not null default 0, '
        'error text, rejected integer not null default 0)',
      );
    },
  );
  return _SqliteTables(db);
}

class _SqliteTables implements LocalTables {
  _SqliteTables(this._db);
  final Database _db;

  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async {
    final result = <String, Map<String, Map<String, dynamic>>>{
      for (final table in copiedTables) table: {},
    };
    for (final row in await _db.query('rows')) {
      final table = row['tbl'] as String;
      (result[table] ??= {})[row['id'] as String] = Map<String, dynamic>.from(
        jsonDecode(row['data'] as String) as Map,
      );
    }
    return result;
  }

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert('rows', {
          'tbl': table,
          'id': '${row['id']}',
          'data': jsonEncode(row),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> remove(String table, List<String> ids) async {
    if (ids.isEmpty) return;
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in ids) {
        batch.delete(
          'rows',
          where: 'tbl = ? and id = ?',
          whereArgs: [table, id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<String?> meta(String key) async {
    final rows = await _db.query('meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> setMeta(String key, String? value) async {
    if (value == null) {
      await _db.delete('meta', where: 'key = ?', whereArgs: [key]);
    } else {
      await _db.insert('meta', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<int> addOutbox(
    String kind,
    String entityId,
    Map<String, dynamic> payload,
  ) => _db.transaction((txn) async {
    final existing = await txn.query(
      'outbox',
      columns: ['seq'],
      where: 'kind = ? and entity_id = ?',
      whereArgs: [kind, entityId],
    );
    if (existing.isNotEmpty) {
      final seq = existing.first['seq'] as int;
      await txn.update(
        'outbox',
        {
          'payload': jsonEncode(payload),
          'attempts': 0,
          'error': null,
          'rejected': 0,
        },
        where: 'seq = ?',
        whereArgs: [seq],
      );
      return seq;
    }
    return txn.insert('outbox', {
      'kind': kind,
      'entity_id': entityId,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  });

  @override
  Future<List<OutboxItem>> outbox() async => [
    for (final row in await _db.query('outbox', orderBy: 'seq'))
      OutboxItem(
        seq: row['seq'] as int,
        kind: row['kind'] as String,
        entityId: row['entity_id'] as String,
        payload: Map<String, dynamic>.from(
          jsonDecode(row['payload'] as String) as Map,
        ),
        createdAt:
            DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
        attempts: row['attempts'] as int,
        error: row['error'] as String?,
        rejected: row['rejected'] == 1,
      ),
  ];

  @override
  Future<void> removeOutbox(int seq) =>
      _db.delete('outbox', where: 'seq = ?', whereArgs: [seq]);

  @override
  Future<void> markOutbox(int seq, {String? error, bool rejected = false}) =>
      _db.rawUpdate(
        'update outbox set attempts = attempts + 1, error = ?, rejected = ? '
        'where seq = ?',
        [error, rejected ? 1 : 0, seq],
      );

  @override
  Future<void> clearCopy() async {
    await _db.delete('rows');
    await _db.delete(
      'meta',
      where: "key in ('complete', 'pulled_at') or key like 'since_%'",
    );
  }

  @override
  Future<void> close() => _db.close();
}
