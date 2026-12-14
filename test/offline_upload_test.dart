// Part O4: uploads go in the change request's order, and the offline
// banner counts what waits (O5).
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/offline/local_tables.dart';
import 'package:simplek/offline/outbox_order.dart';

void main() {
  test(
    'customers and items, then invoices, payments, edits and deletes',
    () async {
      final tables = MemoryTables();
      await tables.addOutbox(OutboxKind.invoiceDelete, 'i0', {});
      await tables.addOutbox(OutboxKind.payment, 'p1', {});
      await tables.addOutbox(OutboxKind.invoiceEdit, 'i9', {});
      await tables.addOutbox(OutboxKind.invoice, 'i1', {});
      await tables.addOutbox(OutboxKind.customer, 'c1', {});
      await tables.addOutbox(OutboxKind.quotation, 'q1', {});
      await tables.addOutbox(OutboxKind.product, 'r1', {});
      await tables.addOutbox(OutboxKind.invoice, 'i2', {});
      final order = uploadOrder(await tables.outbox());
      expect(order.map((o) => o.entityId), [
        'c1',
        'r1',
        'i1',
        'q1',
        'i2',
        'p1',
        'i9',
        'i0',
      ]);
    },
  );

  test('refused changes wait for the user', () async {
    final tables = MemoryTables();
    await tables.addOutbox(OutboxKind.invoice, 'i1', {});
    await tables.addOutbox(OutboxKind.invoice, 'i2', {});
    final first = (await tables.outbox()).first;
    await tables.markOutbox(first.seq, error: 'Bad GSTIN', rejected: true);
    expect(uploadOrder(await tables.outbox()).map((o) => o.entityId), ['i2']);
  });

  test('what waits, in words', () async {
    final tables = MemoryTables();
    expect(waitingSentence(await tables.outbox()), isNull);
    for (final id in ['i1', 'i2', 'i3']) {
      await tables.addOutbox(OutboxKind.invoice, id, {});
    }
    await tables.addOutbox(OutboxKind.payment, 'p1', {});
    expect(
      waitingSentence(await tables.outbox()),
      '3 invoices, 1 payment waiting to upload',
    );
    await tables.addOutbox(OutboxKind.customer, 'c1', {});
    await tables.addOutbox(OutboxKind.customerEdit, 'c2', {});
    expect(
      waitingSentence(await tables.outbox()),
      '3 invoices, 1 payment, 2 other changes waiting to upload',
    );
    expect(OutboxKind.table(OutboxKind.invoiceDelete), 'invoices');
  });
}
