/// Part O4: the order uploads go in. The change request: customers and
/// items, then invoices (with their numbers), then payments, then edits and
/// deletes. Within each group, the order they were saved on the phone.
library;

import 'local_tables.dart';

/// Kinds of change waiting to upload.
abstract final class OutboxKind {
  static const customer = 'customer';
  static const product = 'product';
  static const invoice = 'invoice';
  static const quotation = 'quotation';
  static const payment = 'payment';
  static const invoiceEdit = 'invoice_edit';
  static const quotationEdit = 'quotation_edit';
  static const customerEdit = 'customer_edit';
  static const productEdit = 'product_edit';
  static const invoiceDelete = 'invoice_delete';
  static const quotationConvert = 'quotation_convert';

  /// Round 2, R21: opening stock, Add / Remove stock or a stock count, and
  /// an opening stock changed.
  static const stockMovement = 'stock_movement';
  static const stockMovementEdit = 'stock_movement_edit';

  /// The table a kind changes.
  static String table(String kind) => switch (kind) {
    customer || customerEdit => 'customers',
    product || productEdit => 'products',
    invoice || invoiceEdit || invoiceDelete => 'invoices',
    quotation || quotationEdit || quotationConvert => 'quotations',
    payment => 'payments',
    stockMovement || stockMovementEdit => 'stock_movements',
    _ => kind,
  };

  /// Its group in the upload order.
  static int rank(String kind) => switch (kind) {
    customer || product => 0,
    invoice || quotation || stockMovement => 1,
    quotationConvert => 2,
    payment => 3,
    customerEdit ||
    productEdit ||
    invoiceEdit ||
    quotationEdit ||
    stockMovementEdit => 4,
    invoiceDelete => 5,
    _ => 6,
  };
}

/// The changes to upload now, in order; refused ones wait for the user.
List<OutboxItem> uploadOrder(Iterable<OutboxItem> outbox) {
  final waiting = [
    for (final item in outbox)
      if (!item.rejected) item,
  ];
  waiting.sort((a, b) {
    final byRank = OutboxKind.rank(a.kind).compareTo(OutboxKind.rank(b.kind));
    return byRank != 0 ? byRank : a.seq.compareTo(b.seq);
  });
  return waiting;
}

/// "3 invoices, 1 payment waiting to upload" (O5); null when nothing waits.
String? waitingSentence(Iterable<OutboxItem> outbox) {
  var invoices = 0;
  var payments = 0;
  var other = 0;
  for (final item in outbox) {
    switch (OutboxKind.table(item.kind)) {
      case 'invoices':
        invoices++;
      case 'payments':
        payments++;
      default:
        other++;
    }
  }
  String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
  final parts = [
    if (invoices > 0) count(invoices, 'invoice'),
    if (payments > 0) count(payments, 'payment'),
    if (other > 0) count(other, 'other change'),
  ];
  if (parts.isEmpty) return null;
  return '${parts.join(', ')} waiting to upload';
}
