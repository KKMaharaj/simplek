/// Part O1: the phone's own database. One per signed-in account, in the
/// app's private storage. It holds the full copy of the business (rows of
/// each table as JSON), a few values (when it last downloaded, the device
/// code) and the outbox of changes waiting to upload.
///
/// [MemoryTables] keeps the same in memory, for tests and for platforms
/// without SQLite (the web app works online and never opens a copy).
library;

import 'local_tables_stub.dart'
    if (dart.library.io) 'local_tables_sqlite.dart'
    as platform;

/// The tables copied to the phone.
const copiedTables = [
  'customers',
  'products',
  'invoices',
  'quotations',
  'payments',
  // Round 2, R21: the stock rows the owner writes.
  'stock_movements',
];

/// One change waiting to upload.
class OutboxItem {
  const OutboxItem({
    required this.seq,
    required this.kind,
    required this.entityId,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
    this.error,
    this.rejected = false,
  });

  /// Order of saving on this phone; uploads go in this order within a kind.
  final int seq;

  /// What to upload: customer, product, invoice, invoice_delete, quotation,
  /// payment.
  final String kind;
  final String entityId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int attempts;

  /// The server's reason, when it refused the change.
  final String? error;

  /// True when the server refused it: it waits for "Edit and retry".
  final bool rejected;
}

abstract class LocalTables {
  /// Every row of every copied table: table → id → row.
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll();
  Future<void> upsert(String table, List<Map<String, dynamic>> rows);
  Future<void> remove(String table, List<String> ids);

  Future<String?> meta(String key);
  Future<void> setMeta(String key, String? value);

  /// Adds a change to upload. A later change of the same [kind] and
  /// [entityId] that isn't uploaded yet replaces the earlier one's payload
  /// (it keeps its place in the order).
  Future<int> addOutbox(
    String kind,
    String entityId,
    Map<String, dynamic> payload,
  );
  Future<List<OutboxItem>> outbox();
  Future<void> removeOutbox(int seq);
  Future<void> markOutbox(int seq, {String? error, bool rejected = false});

  /// Forgets the copied rows and when they were downloaded, keeping the
  /// outbox and the device's series (its code and counters) (log-out).
  Future<void> clearCopy();

  Future<void> close();
}

/// Values that describe the downloaded copy (forgotten at log-out).
bool isCopyMeta(String key) =>
    key == 'complete' || key == 'pulled_at' || key.startsWith('since_');

/// Opens [account]'s database on this device.
Future<LocalTables> openLocalTables(String account) =>
    platform.openLocalTables(account);

class MemoryTables implements LocalTables {
  final Map<String, Map<String, Map<String, dynamic>>> _rows = {
    for (final table in copiedTables) table: {},
  };
  final Map<String, String> _meta = {};
  final List<OutboxItem> _outbox = [];
  int _seq = 0;

  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async => {
    for (final entry in _rows.entries)
      entry.key: {
        for (final row in entry.value.entries)
          row.key: Map<String, dynamic>.from(row.value),
      },
  };

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows) async {
    final target = _rows.putIfAbsent(table, () => {});
    for (final row in rows) {
      target['${row['id']}'] = Map<String, dynamic>.from(row);
    }
  }

  @override
  Future<void> remove(String table, List<String> ids) async {
    final target = _rows[table];
    if (target == null) return;
    for (final id in ids) {
      target.remove(id);
    }
  }

  @override
  Future<String?> meta(String key) async => _meta[key];

  @override
  Future<void> setMeta(String key, String? value) async {
    if (value == null) {
      _meta.remove(key);
    } else {
      _meta[key] = value;
    }
  }

  @override
  Future<int> addOutbox(
    String kind,
    String entityId,
    Map<String, dynamic> payload,
  ) async {
    final index = _outbox.indexWhere(
      (o) => o.kind == kind && o.entityId == entityId,
    );
    if (index >= 0) {
      final old = _outbox[index];
      _outbox[index] = OutboxItem(
        seq: old.seq,
        kind: kind,
        entityId: entityId,
        payload: payload,
        createdAt: old.createdAt,
      );
      return old.seq;
    }
    final item = OutboxItem(
      seq: ++_seq,
      kind: kind,
      entityId: entityId,
      payload: payload,
      createdAt: DateTime.now(),
    );
    _outbox.add(item);
    return item.seq;
  }

  @override
  Future<List<OutboxItem>> outbox() async => List.of(_outbox);

  @override
  Future<void> removeOutbox(int seq) async =>
      _outbox.removeWhere((o) => o.seq == seq);

  @override
  Future<void> markOutbox(
    int seq, {
    String? error,
    bool rejected = false,
  }) async {
    final index = _outbox.indexWhere((o) => o.seq == seq);
    if (index < 0) return;
    final old = _outbox[index];
    _outbox[index] = OutboxItem(
      seq: old.seq,
      kind: old.kind,
      entityId: old.entityId,
      payload: old.payload,
      createdAt: old.createdAt,
      attempts: old.attempts + 1,
      error: error,
      rejected: rejected,
    );
  }

  @override
  Future<void> clearCopy() async {
    for (final rows in _rows.values) {
      rows.clear();
    }
    _meta.removeWhere((key, _) => isCopyMeta(key));
  }

  @override
  Future<void> close() async {}
}
