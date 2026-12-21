// Round 2, R14: the report maths in lib/reports/report_builders.dart, on a
// small business with every case: a paid, a part-paid, an unpaid and an
// overdue invoice, a draft, a cancelled and a deleted one, a plain invoice
// from before GST, an inter-state sale to an unregistered customer, and
// payments in three modes.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/money.dart';
import 'package:simplek/reports/report_builders.dart';

Map<String, dynamic> item(
  String name, {
  String product = 'p1',
  num quantity = 1,
  required num taxable,
  num rate = 18,
  bool igst = false,
}) {
  final tax = taxable * rate / 100;
  return {
    'product_id': product,
    'item_name': name,
    'quantity': quantity,
    'uqc_code': 'NOS',
    'gst_rate': rate,
    'taxable_amount': taxable,
    'tax_amount': tax,
    'igst_amount': igst ? tax : 0,
    'cgst_amount': igst ? 0 : tax / 2,
    'sgst_amount': igst ? 0 : tax / 2,
    'total_amount': taxable + tax,
  };
}

Map<String, dynamic> invoice(
  String id,
  String number,
  String date, {
  String customer = 'Hotel Sahyadri',
  String gstin = '',
  String status = 'sent',
  required List<Map<String, dynamic>> items,
  num paid = 0,
  String? due,
  String? deleted,
  bool tax = true,
  String pos = 'Karnataka',
}) {
  num sum(String key) => items.fold<num>(0, (n, i) => n + (i[key] as num));
  final total = sum('total_amount');
  return {
    'id': id,
    'invoice_number': number,
    'invoice_date': date,
    'due_date': due,
    'customer_name': customer,
    'customer_gstin': gstin,
    'status': status,
    'subtotal': sum('taxable_amount'),
    'tax_amount': sum('tax_amount'),
    'igst_amount': sum('igst_amount'),
    'cgst_amount': sum('cgst_amount'),
    'sgst_amount': sum('sgst_amount'),
    'total_amount': total,
    'paid_amount': paid,
    'balance_amount': total - paid,
    'deleted_at': deleted,
    'is_tax_invoice': tax,
    'place_of_supply': pos,
    'items': items,
  };
}

final data = ReportData(
  invoices: [
    // Paid in full, B2B.
    invoice(
      'a',
      'INV/1',
      '2095-04-02',
      gstin: '29AABCU9603R1ZM',
      items: [item('Idli batter', quantity: 10, taxable: 1000)],
      paid: 1180,
      status: 'paid',
    ),
    // Part paid, due 2095-04-10 (overdue by 21 days on 1 May).
    invoice(
      'b',
      'INV/2',
      '2095-04-05',
      items: [item('Catering', product: 'p2', taxable: 5000)],
      paid: 900,
      status: 'partial',
      due: '2095-04-10',
    ),
    // Unpaid, inter-state to an unregistered customer.
    invoice(
      'c',
      'INV/3',
      '2095-04-20',
      customer: 'Goa Stores',
      pos: 'Goa',
      items: [item('Idli batter', quantity: 5, taxable: 500, igst: true)],
      due: '2095-05-20',
    ),
    // Cancelled, deleted and draft: in no total.
    invoice(
      'd',
      'INV/4',
      '2095-04-21',
      status: 'cancelled',
      items: [item('Idli batter', taxable: 100)],
    ),
    invoice(
      'e',
      'INV/5',
      '2095-04-22',
      deleted: '2095-04-23T10:00:00Z',
      items: [item('Idli batter', taxable: 200)],
    ),
    invoice(
      'f',
      '',
      '2095-04-23',
      status: 'draft',
      items: [item('Idli batter', taxable: 300)],
    ),
    // An offline phone series, and a plain invoice from before GST.
    invoice(
      'g',
      'P1-1',
      '2095-04-24',
      items: [item('Coffee powder', product: 'p3', taxable: 100, rate: 0)],
      paid: 100,
      status: 'paid',
    ),
    invoice(
      'h',
      'INV/0',
      '2095-03-15',
      items: [item('Catering', product: 'p2', taxable: 2000)],
      due: '2095-03-20',
      tax: false,
    ),
  ],
  payments: [
    {
      'invoice_id': 'a',
      'amount': 1180,
      'payment_method': 'upi',
      'payment_date': '2095-04-03',
    },
    {
      'invoice_id': 'b',
      'amount': 500,
      'payment_method': 'cash',
      'payment_date': '2095-04-06',
    },
    {
      'invoice_id': 'b',
      'amount': 400,
      'payment_method': 'bank_transfer',
      'payment_date': '2095-04-28',
    },
    {
      'invoice_id': 'g',
      'amount': 100,
      'payment_mode': 'cash',
      'payment_date': '2095-04-24',
    },
    // On the deleted invoice: not counted.
    {
      'invoice_id': 'e',
      'amount': 236,
      'payment_method': 'upi',
      'payment_date': '2095-04-22',
    },
  ],
  quotations: [
    {
      'quotation_number': 'Q/1',
      'quotation_date': '2095-04-01',
      'valid_until': '2095-04-15',
      'status': 'sent',
      'customer_name': 'Hotel Sahyadri',
      'total_amount': 999,
    },
    {
      'quotation_number': 'Q/2',
      'quotation_date': '2095-04-02',
      'valid_until': '2095-05-30',
      'status': 'sent',
      'customer_name': 'Goa Stores',
      'total_amount': 500,
    },
    {
      'quotation_number': 'Q/3',
      'quotation_date': '2095-04-03',
      'status': 'sent',
      'converted_invoice_id': 'a',
      'customer_name': 'Hotel Sahyadri',
      'total_amount': 1180,
    },
  ],
  customers: [
    {'name': 'Hotel Sahyadri', 'phone': '9800000001'},
    {'name': 'Goa Stores', 'phone': '9800000002'},
    {'name': 'New Customer', 'phone': ''},
  ],
  products: [
    {'id': 'p1', 'name': 'Idli batter', 'hsn_sac_code': '1106'},
    {'id': 'p2', 'name': 'Catering', 'hsn_sac_code': '996334'},
    {'id': 'p3', 'name': 'Coffee powder', 'hsn_sac_code': ''},
  ],
);

final april = ReportQuery(
  from: DateTime(2095, 4, 1),
  to: DateTime(2095, 4, 30),
  today: DateTime(2095, 5, 1),
  businessState: 'Karnataka',
);

Paise rs(num rupees) => Paise.parse(rupees);

void main() {
  test('Sale report counts only real invoices in the dates', () {
    final table = saleReport(data, april);
    expect(
      [for (final r in table.rows) r.cells[1]],
      ['P1-1', 'INV/3', 'INV/2', 'INV/1'],
    );
    // 1180 + 5900 + 590 + 100
    expect(table.totals![3], rs(7770));
    expect(table.totals![5], rs(5000 + 590));
    expect(table.rows.first.invoiceId, 'g');
  });

  test('search narrows a report', () {
    final table = saleReport(
      data,
      ReportQuery(
        from: april.from,
        to: april.to,
        today: april.today,
        search: 'goa',
      ),
    );
    expect(table.rows.length, 1);
    expect(table.totals![3], rs(590));
  });

  test('Payments by mode: deleted invoices left out, total is Collected', () {
    final table = paymentsByMode(data, april);
    final modes = {for (final r in table.rows) r.cells[0]: r.cells[2]};
    expect(modes, {'UPI': rs(1180), 'Cash': rs(600), 'Bank': rs(400)});
    expect(table.totals![2], rs(2180));
    expect(table.totals![1], 4);
    expect(table.rows.first.cells[3], 54);
  });

  test('Dues with ageing puts each balance in its bucket', () {
    final table = duesAgeing(data, ReportQuery(today: DateTime(2095, 5, 1)));
    final rows = {for (final r in table.rows) r.cells[0]: r.cells};
    // INV/2: 5000 due 10 Apr, 21 days late. INV/0: 2360 due 20 Mar, 42 days.
    expect(rows['Hotel Sahyadri']![2], rs(5000));
    expect(rows['Hotel Sahyadri']![3], rs(2360));
    expect(rows['Hotel Sahyadri']![6], rs(7360));
    // INV/3 is not yet due.
    expect(rows['Goa Stores']![1], rs(590));
    expect(table.totals![6], rs(7950));
  });

  test('Customer statement starts from the opening balance', () {
    final table = customerStatement(
      data,
      ReportQuery(
        from: DateTime(2095, 4, 1),
        to: DateTime(2095, 4, 30),
        today: april.today,
        customer: 'hotel sahyadri',
      ),
    );
    expect(table.rows.first.cells[1], 'Opening balance');
    expect(table.rows.first.cells[4], rs(2360));
    expect(table.totals![2], rs(1180 + 5900 + 100));
    expect(table.totals![3], rs(1180 + 900 + 100));
    expect(table.totals![4], rs(2360 + 5000));
    // Invoice before its payment on the same day.
    final details = [for (final r in table.rows) r.cells[1]];
    expect(
      details.indexOf('Invoice P1-1') <
          details.indexWhere((d) => '$d'.contains('for P1-1')),
      isTrue,
    );
  });

  test('a statement asks for a customer first', () {
    expect(customerStatement(data, april).rows, isEmpty);
  });

  test('Quotations report reads each state', () {
    final table = quotationsReport(data, april);
    final states = {for (final r in table.rows) r.cells[1]: r.cells[4]};
    expect(states, {'Q/1': 'Expired', 'Q/2': 'Open', 'Q/3': 'Converted'});
  });

  test('Deleted invoices lists only deleted ones', () {
    final table = deletedInvoices(data, april);
    expect([for (final r in table.rows) r.cells[1]], ['INV/5']);
  });

  test('All customers includes customers with no invoices', () {
    final table = allCustomers(data, april);
    expect(table.rows.map((r) => r.cells[0]), contains('New Customer'));
    final sahyadri = table.rows.firstWhere(
      (r) => r.cells[0] == 'Hotel Sahyadri',
    );
    expect(sahyadri.cells[4], rs(7360));
    expect(sahyadri.cells[3], rs(2180));
  });

  test('Item-wise sales and best sellers', () {
    final items = itemWiseSales(data, april);
    final batter = items.rows.firstWhere((r) => r.cells[0] == 'Idli batter');
    expect(batter.cells[2], 15);
    expect(batter.cells[6], rs(1180 + 590));
    final byQuantity = bestSellers(
      data,
      ReportQuery(
        from: april.from,
        to: april.to,
        today: april.today,
        option: 'quantity',
      ),
    );
    expect(byQuantity.rows.first.cells[1], 'Idli batter');
    final byAmount = bestSellers(data, april);
    expect(byAmount.rows.first.cells[1], 'Catering');
  });

  test('HSN summary keeps B2B and B2C apart and flags a missing code', () {
    final table = hsnSummary(data, april);
    final lines = [
      for (final r in table.rows) '${r.cells[0]} ${r.cells[1]} ${r.cells[5]}',
    ];
    expect(lines, [
      'B2B 1106 18',
      'B2C 1106 18',
      'B2C 996334 18',
      'B2C Missing 0',
    ]);
    expect(table.tiles.any((t) => t.$1 == 'Missing HSN/SAC'), isTrue);
    // INV/0 is not a tax invoice: not in GST reports.
    expect(table.totals![6], rs(1000 + 500 + 5000 + 100));
  });

  test('GSTR-3B 3.1 and 3.2', () {
    final table = gstr3bSales(data, april);
    final a = table.rows[1].cells;
    expect(a[1], rs(6500));
    expect(a[2], rs(90));
    expect(a[3], rs(540));
    expect(table.rows[3].cells[1], rs(100));
    final goa = table.rows.last.cells;
    expect(goa[0], '30-Goa');
    expect(goa[1], rs(500));
    expect(goa[2], rs(90));
  });

  test('Documents issued: each series, deleted and cancelled counted', () {
    final table = documentsIssued(data, april);
    final rows = [for (final r in table.rows) r.cells];
    expect(rows.length, 2);
    final inv = rows.firstWhere((r) => r[1] == 'INV/1');
    expect(inv[2], 'INV/5');
    expect(inv[3], 5);
    expect(inv[4], 2);
    expect(inv[5], 3);
    expect(rows.firstWhere((r) => r[1] == 'P1-1')[5], 1);
  });

  test('Rate-wise and state-wise add up to the same taxable value', () {
    expect(gstRateWise(data, april).totals![1], rs(6600));
    final states = stateWiseSales(data, april);
    expect(states.totals![2], rs(6600));
    expect(
      states.rows.map((r) => r.cells[0]),
      containsAll(['Karnataka', 'Goa']),
    );
  });

  test('Day book and all transactions', () {
    final book = dayBook(data, april);
    expect(book.totals![1], 4);
    expect(book.totals![4], rs(2180));
    expect(book.totals![5], 3);
    final all = allTransactions(data, april);
    expect(all.rows.length, 4 + 4 + 3);
  });

  test('ReportData reads the server payload', () {
    final copy = ReportData.fromJson({
      'invoices': data.invoices,
      'payments': data.payments,
      'quotations': const [],
      'customers': const [],
      'products': data.products,
    });
    expect(saleReport(copy, april).totals![3], rs(7770));
  });
}
