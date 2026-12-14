/// Part O1: the full copy of the business on the phone, kept in memory for
/// the screens and saved in [LocalTables].
///
/// [pull] downloads what changed since the last download, table by table
/// (everything the first time). Rows the phone changed and hasn't uploaded
/// yet (`_pending`) are never overwritten by a download; the upload decides
/// (O4).
library;

import 'local_tables.dart';

/// Downloads one table's rows changed since [since] (all when null).
/// Returns `{server_time, rows}` as the `offline_changes` function does.
typedef ChangesFetch =
    Future<Map<String, dynamic>> Function(String table, DateTime? since);

class OfflineCopy {
  OfflineCopy(this.tables);

  final LocalTables tables;
  final Map<String, Map<String, Map<String, dynamic>>> _data = {
    for (final table in copiedTables) table: {},
  };
  DateTime? _pulledAt;
  bool _complete = false;

  /// Bumped after every change to the copy, so screens can reload.
  int version = 0;

  /// Downloads overlap by this much, so a change saved while a download ran
  /// is never missed (fetching a row twice is harmless).
  static const overlap = Duration(minutes: 5);

  /// True once a full download finished on this phone.
  bool get complete => _complete;

  /// When the last download finished (this phone's clock).
  DateTime? get pulledAt => _pulledAt;

  Future<void> load() async {
    final all = await tables.loadAll();
    for (final table in copiedTables) {
      _data[table] = all[table] ?? {};
    }
    _complete = await tables.meta('complete') == 'yes';
    _pulledAt = DateTime.tryParse(await tables.meta('pulled_at') ?? '');
    version++;
  }

  /// All rows of [table] (deleted invoices are never kept).
  Iterable<Map<String, dynamic>> rows(String table) =>
      _data[table]?.values ?? const [];

  Map<String, dynamic>? byId(String table, String id) => _data[table]?[id];

  int count(String table) => _data[table]?.length ?? 0;

  /// Downloads what changed since the last download (everything with
  /// [full] or the first time). [onProgress] gets the tables done so far and
  /// how many there are.
  Future<void> pull(
    ChangesFetch fetch, {
    bool full = false,
    void Function(int done, int of)? onProgress,
  }) async {
    final everything = full || !_complete;
    var done = 0;
    onProgress?.call(done, copiedTables.length);
    for (final table in copiedTables) {
      final since = everything
          ? null
          : DateTime.tryParse(await tables.meta('since_$table') ?? '');
      final result = await fetch(table, since);
      final rows = [
        for (final row in (result['rows'] as List? ?? const []))
          Map<String, dynamic>.from(row as Map),
      ];
      await applyServerRows(table, rows, replaceAll: since == null);
      final serverTime = DateTime.tryParse('${result['server_time']}');
      if (serverTime != null) {
        await tables.setMeta(
          'since_$table',
          serverTime.subtract(overlap).toUtc().toIso8601String(),
        );
      }
      onProgress?.call(++done, copiedTables.length);
    }
    _complete = true;
    _pulledAt = DateTime.now();
    await tables.setMeta('complete', 'yes');
    await tables.setMeta('pulled_at', _pulledAt!.toIso8601String());
    version++;
  }

  /// Puts the server's [rows] of [table] in the copy. With [replaceAll]
  /// (a full download) rows the server no longer has are dropped, except
  /// ones still waiting to upload.
  Future<void> applyServerRows(
    String table,
    List<Map<String, dynamic>> rows, {
    bool replaceAll = false,
  }) async {
    final target = _data.putIfAbsent(table, () => {});
    final keep = <Map<String, dynamic>>[];
    final drop = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      final id = '${row['id']}';
      seen.add(id);
      if (target[id]?['_pending'] == true) continue;
      if (table == 'invoices' && row['deleted_at'] != null) {
        drop.add(id);
      } else {
        keep.add(row);
      }
    }
    if (replaceAll) {
      for (final entry in target.entries) {
        if (!seen.contains(entry.key) && entry.value['_pending'] != true) {
          drop.add(entry.key);
        }
      }
    }
    for (final row in keep) {
      target['${row['id']}'] = row;
    }
    for (final id in drop) {
      target.remove(id);
    }
    await tables.upsert(table, keep);
    await tables.remove(table, drop);
    if (table == 'invoices' && drop.isNotEmpty) {
      // A deleted invoice's payments go with it.
      final gone = drop.toSet();
      final payments = [
        for (final p in _data['payments']!.values)
          if (gone.contains('${p['invoice_id']}')) '${p['id']}',
      ];
      for (final id in payments) {
        _data['payments']!.remove(id);
      }
      await tables.remove('payments', payments);
    }
    version++;
  }

  /// Saves a row changed on this phone (marked `_pending` until uploaded,
  /// unless [pending] is false: a figure the server works out again, such as
  /// an invoice's paid amount after a payment).
  Future<void> saveLocal(
    String table,
    Map<String, dynamic> row, {
    bool pending = true,
  }) async {
    final saved = {...row, '_pending': pending}
      ..removeWhere((key, value) => key == '_pending' && value == false);
    _data.putIfAbsent(table, () => {})['${row['id']}'] = saved;
    await tables.upsert(table, [saved]);
    version++;
  }

  /// After an upload: the server's copy replaces the phone's.
  Future<void> markUploaded(
    String table,
    Map<String, dynamic> serverRow,
  ) async {
    final id = '${serverRow['id']}';
    final local = _data[table]?[id];
    final merged = {...?local, ...serverRow}..remove('_pending');
    _data.putIfAbsent(table, () => {})[id] = merged;
    await tables.upsert(table, [merged]);
    version++;
  }

  /// Log-out: the copy is forgotten; changes waiting to upload stay.
  Future<void> forget() async {
    for (final rows in _data.values) {
      rows.removeWhere((_, row) => row['_pending'] != true);
    }
    final pending = {
      for (final entry in _data.entries) entry.key: entry.value.values.toList(),
    };
    await tables.clearCopy();
    for (final entry in pending.entries) {
      await tables.upsert(entry.key, entry.value);
    }
    _complete = false;
    _pulledAt = null;
    version++;
  }

  Future<void> removeLocal(String table, String id) async {
    _data[table]?.remove(id);
    await tables.remove(table, [id]);
    version++;
  }
}
