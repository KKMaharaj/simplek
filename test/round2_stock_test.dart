// Round 2, R21: stock is worked out from the movements and the invoices,
// the same way the server books it (supabase/tests/20261226_stock_regressions.sql).
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/offline/local_tables.dart';
import 'package:simplek/offline/outbox_order.dart';
import 'package:simplek/stock/stock_ledger.dart';

const tea = 'tea';

Map<String, dynamic> move(
  String kind,
  num quantity,
  String date, {
  String? reason,
  num? counted,
  num? expected,
  String? bill,
  String? created,
}) => {
  'id': '$kind-$date-$quantity',
  'product_id': tea,
  'kind': kind,
  'quantity': quantity,
  'movement_date': date,
  'reason': ?reason,
  'counted': ?counted,
  'expected': ?expected,
  'purchase_bill_no': ?bill,
  'created_at': created ?? '${date}T10:00:00Z',
};

Map<String, dynamic> invoice(
  String id,
  String date,
  num quantity, {
  String status = 'sent',
  String? deletedAt,
}) => {
  'id': id,
  'invoice_number': 'INV/$id',
  'invoice_date': date,
  'customer_name': 'Ravi',
  'status': status,
  'deleted_at': deletedAt,
  'created_at': '${date}T11:00:00Z',
  'items': [
    {'product_id': tea, 'quantity': quantity},
    {'product_id': 'plate', 'quantity': 5},
  ],
};

final products = [
  {
    'id': tea,
    'name': 'Tea powder',
    'product_type': 'product',
    'track_stock': true,
    'low_stock_at': 300,
  },
  {'id': 'plate', 'name': 'Plate', 'product_type': 'product'},
  {
    'id': 'repair',
    'name': 'Repair',
    'product_type': 'service',
    'track_stock': true,
  },
];

final movements = [
  move('opening', 200, '2095-04-01'),
  move('stock_in', 100, '2095-04-04', bill: 'B-17'),
  move('stock_out', -2, '2095-04-05', reason: 'sample'),
  move(
    'count_adjustment',
    -6,
    '2095-04-30',
    reason: 'count',
    counted: 262,
    expected: 268,
  ),
  // The server's own sale rows are left out: sales come from invoices.
  move('sale', -30, '2095-04-02'),
];

StockLedger ledger(List<Map<String, dynamic>> invoices) =>
    StockLedger(products: products, movements: movements, invoices: invoices);

void main() {
  test('opening 200, sell 30, add 100, sample 2, count 262 gives 262', () {
    final book = ledger([
      invoice('1', '2095-04-02', 30),
      invoice('0', '2095-03-20', 7), // before the opening stock
      invoice('9', '2095-04-03', 10, status: 'draft'),
      invoice('8', '2095-04-03', 10, status: 'cancelled'),
    ]);
    expect(book.balance(tea), 262);
    final history = book.history(tea);
    expect(
      [for (final line in history) (line.what, line.change, line.balance)],
      [
        ('Opening stock', 200, 200),
        ('Sold · INV/1', -30, 170),
        ('Stock added · bill B-17', 100, 270),
        ('Sample given', -2, 268),
        ('Stock count adjustment', -6, 262),
      ],
    );
    expect(history[1].invoiceId, '1');
    expect(history[1].detail, 'Ravi');
    expect(history.last.detail, 'Expected 268, counted 262: 6 short');
    // Only products that track stock; never a service.
    expect([for (final p in book.products) p['id']], [tea]);
  });

  test('deleting the sale puts 30 back', () {
    final book = ledger([
      invoice('1', '2095-04-02', 30, deletedAt: '2095-05-01T10:00:00Z'),
    ]);
    expect(book.balance(tea), 292);
    expect(book.history(tea).any((line) => line.kind == 'sale'), isFalse);
  });

  test('two phones selling offline each take stock once', () {
    final book = ledger([
      invoice('1', '2095-04-02', 30),
      invoice('P1/1', '2095-05-01', 4),
      invoice('P2/1', '2095-05-01', 6),
    ]);
    expect(book.balance(tea), 252);
  });

  test('the warning on the invoice: stock after this sale', () {
    final book = ledger([invoice('1', '2095-04-02', 30)]);
    // A new invoice for 264 leaves −2.
    expect(stockQty(book.balance(tea) - 264), '\u22122');
    // Editing invoice 1 to 35: its own 30 are left out first.
    expect(book.balance(tea, leaveOut: '1') - 35, 257);
  });

  test('Low, Out of stock and Below zero', () {
    expect(ledger([invoice('1', '2095-04-02', 30)]).state(tea), StockState.low);
    expect(
      ledger([invoice('1', '2095-04-02', 292)]).state(tea),
      StockState.out,
    );
    final below = ledger([invoice('1', '2095-04-02', 295)]);
    expect(below.state(tea), StockState.belowZero);
    expect(stockQty(below.balance(tea)), '\u22123');
    expect(below.needingAttention().single['id'], tea);
    expect(
      ledger([
        invoice('1', '2095-04-02', 30),
      ]).balance(tea, asOf: DateTime(2095, 4, 3)),
      170,
    );
  });

  test('Stock movement for a period', () {
    final book = ledger([invoice('1', '2095-04-02', 30)]);
    final april = book
        .period(from: DateTime(2095, 4, 3), to: DateTime(2095, 4, 30))
        .single;
    expect(april.opening, 170);
    expect(april.added, 100);
    expect(april.sold, 0);
    expect(april.removed, {'Sample': 2});
    expect(april.adjusted, -6);
    expect(april.closing, 262);
    final all = book.period().single;
    expect((all.opening, all.sold, all.closing), (200, 30, 262));
  });

  test('quantities and counts read well', () {
    expect(stockQty(12.5), '12.5');
    expect(stockQty(-100), '\u2212100');
    expect(stockChange(100), '+100');
    expect(stockCountText(120, 114), 'Expected 120, counted 114: 6 short');
    expect(stockCountText(10, 13), 'Expected 10, counted 13: 3 extra');
    expect(stockCountText(5, 5), 'Expected 5, counted 5: matches');
  });

  test('offline, stock rows are copied and upload after their item', () {
    expect(copiedTables, contains('stock_movements'));
    expect(OutboxKind.table(OutboxKind.stockMovement), 'stock_movements');
    expect(OutboxKind.table(OutboxKind.stockMovementEdit), 'stock_movements');
    expect(
      OutboxKind.rank(OutboxKind.stockMovement),
      greaterThan(OutboxKind.rank(OutboxKind.product)),
    );
    expect(
      OutboxKind.rank(OutboxKind.stockMovementEdit),
      greaterThan(OutboxKind.rank(OutboxKind.stockMovement)),
    );
  });
}
