/// Round 2, R14 (20 Dec 2026): every report on the Reports list, worked out
/// from one [ReportData] (the server's `report_data`, or the phone's offline
/// copy). Pure Dart, so `test/round2_reports_test.dart` checks the numbers.
/// Totals follow the Reports rule (`countedInvoices`: no drafts, cancelled
/// or deleted invoices) except where a report is about those (Deleted
/// invoices, Documents issued). Money is exact paise ([Paise]).
library;

import '../money.dart';
import '../offline/local_queries.dart';
import '../stock/stock_ledger.dart';

typedef ReportRecord = Map<String, dynamic>;

/// How a column is shown and exported.
enum ColumnKind { text, money, number, date, percent }

class ReportColumn {
  const ReportColumn(this.label, [this.kind = ColumnKind.text]);
  final String label;
  final ColumnKind kind;
  bool get numeric =>
      kind == ColumnKind.money ||
      kind == ColumnKind.number ||
      kind == ColumnKind.percent;
}

/// One row: its cells (a [Paise] for money, a num, a [DateTime] or text),
/// and what tapping it opens.
class ReportRow {
  const ReportRow(
    this.cells, {
    this.invoiceId,
    this.customer,
    this.bold = false,
  });
  final List<Object?> cells;
  final String? invoiceId;
  final String? customer;

  /// A heading or opening-balance line.
  final bool bold;
}

class ReportTable {
  ReportTable({
    required this.title,
    required this.columns,
    required this.rows,
    this.totals,
    this.tiles = const [],
    this.notes = const [],
    this.empty = 'Nothing in these dates.',
  });
  final String title;
  final List<ReportColumn> columns;
  final List<ReportRow> rows;

  /// The totals line, fixed at the bottom; null when totals make no sense.
  final List<Object?>? totals;

  /// (label, value) summary tiles at the top.
  final List<(String, String)> tiles;
  final List<String> notes;
  final String empty;
}

/// What a report is asked for.
class ReportQuery {
  const ReportQuery({
    this.from,
    this.to,
    this.search = '',
    this.customer = '',
    this.option = '',
    required this.today,
    this.businessState = '',
  });
  final DateTime? from;
  final DateTime? to;
  final String search;

  /// The customer for a statement.
  final String customer;

  /// A report's own switch, e.g. "quantity" for Best sellers.
  final String option;
  final DateTime today;

  /// The business's state, for intra- or inter-state supplies.
  final String businessState;
}

/// Everything the reports work from.
class ReportData {
  ReportData({
    required this.invoices,
    required this.payments,
    required this.quotations,
    required this.customers,
    required this.products,
    this.stockMovements = const [],
  });

  factory ReportData.fromJson(Map<String, dynamic> json) {
    List<ReportRecord> rows(String key) => [
      for (final row in (json[key] as List? ?? const []))
        Map<String, dynamic>.from(row as Map),
    ];
    return ReportData(
      invoices: rows('invoices'),
      payments: rows('payments'),
      quotations: rows('quotations'),
      customers: rows('customers'),
      products: rows('products'),
      stockMovements: rows('stock_movements'),
    );
  }

  final List<ReportRecord> invoices;
  final List<ReportRecord> payments;
  final List<ReportRecord> quotations;
  final List<ReportRecord> customers;
  final List<ReportRecord> products;

  /// Round 2, R21: the stock rows the owner wrote (sales come from the
  /// invoices).
  final List<ReportRecord> stockMovements;

  late final StockLedger stock = StockLedger(
    products: products,
    movements: stockMovements,
    invoices: invoices,
  );

  late final Map<String, ReportRecord> _products = {
    for (final product in products) '${product['id']}': product,
  };
  late final Map<String, ReportRecord> _invoicesById = {
    for (final invoice in invoices) '${invoice['id']}': invoice,
  };

  ReportRecord? productOf(ReportRecord item) =>
      _products['${item['product_id']}'];
  ReportRecord? invoiceOf(Object? id) => _invoicesById['$id'];

  /// The invoices every total counts, in the dates.
  List<ReportRecord> counted(ReportQuery q) =>
      countedInvoices(invoices, from: q.from, to: q.to);

  /// Payments on counted invoices, received in the dates.
  List<ReportRecord> received(ReportQuery q) {
    final open = {
      for (final invoice in countedInvoices(invoices)) '${invoice['id']}',
    };
    return [
      for (final payment in payments)
        if (open.contains('${payment['invoice_id']}') &&
            _inDates(payment['payment_date'], q))
          payment,
    ];
  }
}

String _day(Object? value) {
  final text = value?.toString() ?? '';
  return text.length >= 10 ? text.substring(0, 10) : text;
}

String _dbDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

bool _inDates(Object? value, ReportQuery q) {
  final day = _day(value);
  if (q.from != null && day.compareTo(_dbDay(q.from!)) < 0) return false;
  if (q.to != null && day.compareTo(_dbDay(q.to!)) > 0) return false;
  return true;
}

DateTime? _date(Object? value) => DateTime.tryParse(_day(value));

Paise _money(Object? value) => Paise.parse(value);
Paise _sum(Iterable<ReportRecord> rows, String key) =>
    Paise.sum(rows.map((row) => _money(row[key])));

String _name(Object? value, [String fallback = 'No name']) {
  final text = '${value ?? ''}'.trim();
  return text.isEmpty ? fallback : text;
}

String _key(Object? value) => '${value ?? ''}'.trim().toLowerCase();

bool _matches(ReportQuery q, List<Object?> cells) {
  final term = q.search.trim().toLowerCase();
  if (term.isEmpty) return true;
  return cells.any((cell) => '${cell ?? ''}'.toLowerCase().contains(term));
}

List<ReportRow> _searched(ReportQuery q, List<ReportRow> rows) => [
  for (final row in rows)
    if (_matches(q, row.cells)) row,
];

String _count(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

String _rupees(Paise amount) => rupees(amount.inRupees);

/// Whole percent of [part] in [whole].
int percentOf(Paise part, Paise whole) =>
    whole.value == 0 ? 0 : (part.value * 100 / whole.value).round();

/// "UPI", "Cash", "Bank", "Card", "Cheque" or "Other".
String paymentModeName(ReportRecord payment) {
  final raw = _key(
    _name(payment['payment_method'], '').isEmpty
        ? payment['payment_mode']
        : payment['payment_method'],
  );
  return switch (raw) {
    'upi' => 'UPI',
    'cash' => 'Cash',
    'bank_transfer' || 'bank' || 'neft' || 'rtgs' || 'imps' => 'Bank',
    'card' => 'Card',
    'cheque' || 'check' => 'Cheque',
    _ => 'Other',
  };
}

/// An item's IGST, CGST and SGST. Older items keep only the tax: it is
/// split as the invoice was (IGST when the invoice has IGST).
({Paise taxable, Paise igst, Paise cgst, Paise sgst, Paise total}) itemTax(
  ReportRecord item,
  ReportRecord invoice,
) {
  final taxable = _money(item['taxable_amount'] ?? item['amount']);
  final tax = _money(item['tax_amount']);
  var igst = _money(item['igst_amount']);
  var cgst = _money(item['cgst_amount']);
  var sgst = _money(item['sgst_amount']);
  if ((igst + cgst + sgst).isZero && !tax.isZero) {
    if (_money(invoice['igst_amount']).value > 0) {
      igst = tax;
    } else {
      cgst = tax.half;
      sgst = tax - cgst;
    }
  }
  return (
    taxable: taxable,
    igst: igst,
    cgst: cgst,
    sgst: sgst,
    total: _money(item['total_amount']).isZero
        ? taxable + igst + cgst + sgst
        : _money(item['total_amount']),
  );
}

List<ReportRecord> _items(ReportRecord invoice) => [
  for (final item in (invoice['items'] as List? ?? const []))
    Map<String, dynamic>.from(item as Map),
];

String _itemName(ReportRecord item) =>
    _name(item['item_name'] ?? item['product_name'], 'Unnamed item');

/// Whether the invoice went to a GST-registered customer.
bool isB2b(ReportRecord invoice) =>
    _name(invoice['customer_gstin'], '').isNotEmpty;

// ---------------------------------------------------------------- Sales

/// Sale report: one line per invoice.
ReportTable saleReport(ReportData d, ReportQuery q) {
  final invoices = d.counted(q)
    ..sort((a, b) => '${b['invoice_date']}'.compareTo('${a['invoice_date']}'));
  final rows = _searched(q, [
    for (final invoice in invoices)
      ReportRow([
        _date(invoice['invoice_date']),
        _name(invoice['invoice_number'], '-'),
        _name(invoice['customer_name']),
        _money(invoice['total_amount']),
        _money(invoice['paid_amount']),
        _money(invoice['balance_amount']),
      ], invoiceId: '${invoice['id']}'),
  ]);
  Paise column(int i) => Paise.sum(rows.map((r) => r.cells[i] as Paise));
  return ReportTable(
    title: 'Sale report',
    columns: const [
      ReportColumn('Date', ColumnKind.date),
      ReportColumn('Invoice'),
      ReportColumn('Customer'),
      ReportColumn('Total', ColumnKind.money),
      ReportColumn('Received', ColumnKind.money),
      ReportColumn('Balance due', ColumnKind.money),
    ],
    rows: rows,
    totals: [
      'Total',
      '',
      _count(rows.length, 'invoice'),
      column(3),
      column(4),
      column(5),
    ],
    tiles: [
      ('Invoices', '${rows.length}'),
      ('Total sale', _rupees(column(3))),
      ('Balance due', _rupees(column(5))),
    ],
  );
}

/// Day book: each day's sales, money received and quotations.
ReportTable dayBook(ReportData d, ReportQuery q) {
  final days = <String, List<Object>>{};
  List<Object> dayOf(Object? value) => days.putIfAbsent(
    _day(value),
    () => [0, Paise.zero, 0, Paise.zero, 0, Paise.zero],
  );
  for (final invoice in d.counted(q)) {
    final day = dayOf(invoice['invoice_date']);
    day[0] = (day[0] as int) + 1;
    day[1] = (day[1] as Paise) + _money(invoice['total_amount']);
  }
  for (final payment in d.received(q)) {
    final day = dayOf(payment['payment_date']);
    day[2] = (day[2] as int) + 1;
    day[3] = (day[3] as Paise) + _money(payment['amount']);
  }
  for (final quote in d.quotations) {
    if (!_inDates(quote['quotation_date'], q)) continue;
    final day = dayOf(quote['quotation_date']);
    day[4] = (day[4] as int) + 1;
    day[5] = (day[5] as Paise) + _money(quote['total_amount']);
  }
  final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
  final rows = _searched(q, [
    for (final key in keys) ReportRow([_date(key), ...days[key]!]),
  ]);
  Paise money(int i) => Paise.sum(rows.map((r) => r.cells[i] as Paise));
  int count(int i) => rows.fold(0, (n, r) => n + (r.cells[i] as int));
  return ReportTable(
    title: 'Day book',
    columns: const [
      ReportColumn('Date', ColumnKind.date),
      ReportColumn('Invoices', ColumnKind.number),
      ReportColumn('Sales', ColumnKind.money),
      ReportColumn('Payments', ColumnKind.number),
      ReportColumn('Received', ColumnKind.money),
      ReportColumn('Quotations', ColumnKind.number),
      ReportColumn('Quoted', ColumnKind.money),
    ],
    rows: rows,
    totals: [
      'Total',
      count(1),
      money(2),
      count(3),
      money(4),
      count(5),
      money(6),
    ],
    tiles: [
      ('Sales', _rupees(money(2))),
      ('Received', _rupees(money(4))),
      ('Days', '${rows.length}'),
    ],
  );
}

/// All transactions: invoices, payments and quotations, newest first.
ReportTable allTransactions(ReportData d, ReportQuery q) {
  final rows = <ReportRow>[
    for (final invoice in d.counted(q))
      ReportRow([
        _date(invoice['invoice_date']),
        'Invoice',
        _name(invoice['invoice_number'], '-'),
        _name(invoice['customer_name']),
        _money(invoice['total_amount']),
      ], invoiceId: '${invoice['id']}'),
    for (final payment in d.received(q))
      ReportRow([
        _date(payment['payment_date']),
        'Payment (${paymentModeName(payment)})',
        _name(d.invoiceOf(payment['invoice_id'])?['invoice_number'], '-'),
        _name(d.invoiceOf(payment['invoice_id'])?['customer_name']),
        _money(payment['amount']),
      ], invoiceId: '${payment['invoice_id']}'),
    for (final quote in d.quotations)
      if (_inDates(quote['quotation_date'], q))
        ReportRow([
          _date(quote['quotation_date']),
          'Quotation',
          _name(quote['quotation_number'], '-'),
          _name(quote['customer_name']),
          _money(quote['total_amount']),
        ]),
  ];
  rows.sort((a, b) {
    final x = a.cells[0] as DateTime?;
    final y = b.cells[0] as DateTime?;
    if (x == null || y == null) return 0;
    return y.compareTo(x);
  });
  final shown = _searched(q, rows);
  return ReportTable(
    title: 'All transactions',
    columns: const [
      ReportColumn('Date', ColumnKind.date),
      ReportColumn('Type'),
      ReportColumn('Number'),
      ReportColumn('Customer'),
      ReportColumn('Amount', ColumnKind.money),
    ],
    rows: shown,
    tiles: [
      ('Invoices', '${shown.where((r) => r.cells[1] == 'Invoice').length}'),
      (
        'Payments',
        '${shown.where((r) => '${r.cells[1]}'.startsWith('Payment')).length}',
      ),
      ('Quotations', '${shown.where((r) => r.cells[1] == 'Quotation').length}'),
    ],
  );
}

/// Payments received by mode: amount, count and share; total = Collected.
ReportTable paymentsByMode(ReportData d, ReportQuery q) {
  final modes = <String, (int, Paise)>{};
  for (final payment in d.received(q)) {
    final mode = paymentModeName(payment);
    final (count, amount) = modes[mode] ?? (0, Paise.zero);
    modes[mode] = (count + 1, amount + _money(payment['amount']));
  }
  final total = Paise.sum(modes.values.map((m) => m.$2));
  final names = modes.keys.toList()
    ..sort((a, b) => modes[b]!.$2.value.compareTo(modes[a]!.$2.value));
  final rows = _searched(q, [
    for (final mode in names)
      ReportRow([
        mode,
        modes[mode]!.$1,
        modes[mode]!.$2,
        percentOf(modes[mode]!.$2, total),
      ]),
  ]);
  final count = modes.values.fold(0, (n, m) => n + m.$1);
  return ReportTable(
    title: 'Payments received by mode',
    columns: const [
      ReportColumn('Mode'),
      ReportColumn('Payments', ColumnKind.number),
      ReportColumn('Amount', ColumnKind.money),
      ReportColumn('Share', ColumnKind.percent),
    ],
    rows: rows,
    totals: ['Collected', count, total, total.isZero ? 0 : 100],
    tiles: [('Collected', _rupees(total)), ('Payments', '$count')],
    empty: 'No payments received in these dates.',
  );
}

/// Dues with ageing, by customer: not yet due, then days past the due date.
ReportTable duesAgeing(ReportData d, ReportQuery q) {
  final asOf = q.to != null && q.to!.isBefore(q.today) ? q.to! : q.today;
  final byCustomer = <String, (String, List<Paise>)>{};
  for (final invoice in countedInvoices(d.invoices, to: asOf)) {
    final balance = _money(invoice['balance_amount']);
    if (balance.value <= 0) continue;
    final due = _date(invoice['due_date']);
    final days = due == null
        ? 0
        : DateTime.utc(
            asOf.year,
            asOf.month,
            asOf.day,
          ).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
    final bucket = days <= 0
        ? 0
        : days <= 30
        ? 1
        : days <= 60
        ? 2
        : days <= 90
        ? 3
        : 4;
    final name = _name(invoice['customer_name']);
    final entry = byCustomer.putIfAbsent(
      _key(name),
      () => (name, List.filled(5, Paise.zero)),
    );
    entry.$2[bucket] = entry.$2[bucket] + balance;
  }
  final rows =
      [
        for (final (name, buckets) in byCustomer.values)
          ReportRow([name, ...buckets, Paise.sum(buckets)], customer: name),
      ]..sort(
        (a, b) =>
            (b.cells[6] as Paise).value.compareTo((a.cells[6] as Paise).value),
      );
  final shown = _searched(q, rows);
  Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
  final overdue = column(2) + column(3) + column(4) + column(5);
  return ReportTable(
    title: 'Dues with ageing',
    columns: const [
      ReportColumn('Customer'),
      ReportColumn('Not yet due', ColumnKind.money),
      ReportColumn('0–30 days', ColumnKind.money),
      ReportColumn('31–60 days', ColumnKind.money),
      ReportColumn('61–90 days', ColumnKind.money),
      ReportColumn('90+ days', ColumnKind.money),
      ReportColumn('Total due', ColumnKind.money),
    ],
    rows: shown,
    totals: ['Total', for (var i = 1; i <= 6; i++) column(i)],
    tiles: [
      ('To collect', _rupees(column(6))),
      ('Overdue', _rupees(overdue)),
      ('Customers', '${shown.length}'),
    ],
    notes: ['Days past the due date, as of ${_dbDay(asOf)}.'],
    empty: 'Nothing is due. Every invoice is paid.',
  );
}

/// The state of a quotation on [today]: Converted, Accepted, Expired or
/// Open.
String quotationState(ReportRecord quote, DateTime today) {
  final status = _key(quote['status']);
  if (_name(quote['converted_invoice_id'], '').isNotEmpty ||
      status == 'converted') {
    return 'Converted';
  }
  if (status == 'accepted') return 'Accepted';
  if (status == 'rejected') return 'Rejected';
  final until = _date(quote['valid_until']);
  if (status == 'expired' ||
      (until != null &&
          until.isBefore(DateTime(today.year, today.month, today.day)))) {
    return 'Expired';
  }
  return 'Open';
}

ReportTable quotationsReport(ReportData d, ReportQuery q) {
  final quotes =
      [
        for (final quote in d.quotations)
          if (_inDates(quote['quotation_date'], q)) quote,
      ]..sort(
        (a, b) => '${b['quotation_date']}'.compareTo('${a['quotation_date']}'),
      );
  final rows = _searched(q, [
    for (final quote in quotes)
      ReportRow([
        _date(quote['quotation_date']),
        _name(quote['quotation_number'], '-'),
        _name(quote['customer_name']),
        _date(quote['valid_until']),
        quotationState(quote, q.today),
        _money(quote['total_amount']),
      ]),
  ]);
  (int, Paise) of(String state) {
    final some = rows.where((r) => r.cells[4] == state);
    return (some.length, Paise.sum(some.map((r) => r.cells[5] as Paise)));
  }

  String tile(String state) {
    final (n, amount) = of(state);
    return '$n · ${_rupees(amount)}';
  }

  return ReportTable(
    title: 'Quotations report',
    columns: const [
      ReportColumn('Date', ColumnKind.date),
      ReportColumn('Quotation'),
      ReportColumn('Customer'),
      ReportColumn('Valid until', ColumnKind.date),
      ReportColumn('Status'),
      ReportColumn('Amount', ColumnKind.money),
    ],
    rows: rows,
    totals: [
      'Total',
      '',
      _count(rows.length, 'quotation'),
      null,
      '',
      Paise.sum(rows.map((r) => r.cells[5] as Paise)),
    ],
    tiles: [
      ('Open', tile('Open')),
      ('Accepted', tile('Accepted')),
      ('Expired', tile('Expired')),
      ('Converted', tile('Converted')),
    ],
    empty: 'No quotations in these dates.',
  );
}

ReportTable deletedInvoices(ReportData d, ReportQuery q) {
  final rows = _searched(q, [
    for (final invoice in d.invoices)
      if (invoice['deleted_at'] != null && _inDates(invoice['invoice_date'], q))
        ReportRow([
          _date(invoice['invoice_date']),
          _name(invoice['invoice_number'], 'Draft'),
          _name(invoice['customer_name']),
          _money(invoice['total_amount']),
          _date(invoice['deleted_at']),
        ]),
  ])..sort((a, b) => '${b.cells[4]}'.compareTo('${a.cells[4]}'));
  return ReportTable(
    title: 'Deleted invoices',
    columns: const [
      ReportColumn('Invoice date', ColumnKind.date),
      ReportColumn('Invoice'),
      ReportColumn('Customer'),
      ReportColumn('Amount', ColumnKind.money),
      ReportColumn('Deleted on', ColumnKind.date),
    ],
    rows: rows,
    totals: [
      'Total',
      _count(rows.length, 'invoice'),
      '',
      Paise.sum(rows.map((r) => r.cells[3] as Paise)),
      null,
    ],
    tiles: [('Deleted', '${rows.length}')],
    notes: const [
      'Deleted invoices count in no total, report or GST return. Their numbers are never used again.',
    ],
    empty: 'No invoices were deleted in these dates.',
  );
}

// ------------------------------------------------------------ Customers

/// Customer statement: invoices and payments with a running balance,
/// starting from what was due before the dates.
ReportTable customerStatement(ReportData d, ReportQuery q) {
  final who = _key(q.customer);
  if (who.isEmpty) {
    return ReportTable(
      title: 'Customer statement',
      columns: const [ReportColumn('Date')],
      rows: const [],
      empty: 'Choose a customer to see their statement.',
    );
  }
  final invoices = [
    for (final invoice in countedInvoices(d.invoices))
      if (_key(invoice['customer_name']) == who) invoice,
  ];
  final ids = {for (final invoice in invoices) '${invoice['id']}'};
  final payments = [
    for (final payment in d.payments)
      if (ids.contains('${payment['invoice_id']}')) payment,
  ];
  final entries =
      <(String, ReportRow, Paise, Paise)>[
        for (final invoice in invoices)
          (
            _day(invoice['invoice_date']),
            ReportRow([
              _date(invoice['invoice_date']),
              'Invoice ${_name(invoice['invoice_number'], '')}'.trim(),
            ], invoiceId: '${invoice['id']}'),
            _money(invoice['total_amount']),
            Paise.zero,
          ),
        for (final payment in payments)
          (
            _day(payment['payment_date']),
            ReportRow([
              _date(payment['payment_date']),
              'Payment (${paymentModeName(payment)}) for '
                  '${_name(d.invoiceOf(payment['invoice_id'])?['invoice_number'], '-')}',
            ], invoiceId: '${payment['invoice_id']}'),
            Paise.zero,
            _money(payment['amount']),
          ),
      ]..sort((a, b) {
        final day = a.$1.compareTo(b.$1);
        // An invoice comes before a payment on the same day.
        return day != 0 ? day : (a.$3.isZero ? 1 : 0) - (b.$3.isZero ? 1 : 0);
      });
  var balance = Paise.zero;
  final rows = <ReportRow>[];
  var billed = Paise.zero;
  var paid = Paise.zero;
  final start = q.from == null ? null : _dbDay(q.from!);
  final end = q.to == null ? null : _dbDay(q.to!);
  var opened = start == null;
  for (final (day, row, debit, credit) in entries) {
    if (end != null && day.compareTo(end) > 0) break;
    if (!opened && day.compareTo(start!) >= 0) {
      rows.add(
        ReportRow([q.from, 'Opening balance', null, null, balance], bold: true),
      );
      opened = true;
    }
    balance = balance + debit - credit;
    if (start != null && day.compareTo(start) < 0) continue;
    billed = billed + debit;
    paid = paid + credit;
    rows.add(
      ReportRow([
        ...row.cells,
        debit.isZero ? null : debit,
        credit.isZero ? null : credit,
        balance,
      ], invoiceId: row.invoiceId),
    );
  }
  if (!opened) {
    rows.add(
      ReportRow([q.from, 'Opening balance', null, null, balance], bold: true),
    );
  }
  final name = invoices.isEmpty
      ? q.customer
      : _name(invoices.first['customer_name']);
  return ReportTable(
    title: 'Statement: $name',
    columns: const [
      ReportColumn('Date', ColumnKind.date),
      ReportColumn('Details'),
      ReportColumn('Billed', ColumnKind.money),
      ReportColumn('Paid', ColumnKind.money),
      ReportColumn('Balance', ColumnKind.money),
    ],
    rows: rows,
    totals: ['Closing balance', '', billed, paid, balance],
    tiles: [
      ('Billed', _rupees(billed)),
      ('Paid', _rupees(paid)),
      ('Balance due', _rupees(balance)),
    ],
    empty: 'No invoices or payments for this customer.',
  );
}

/// All customers: billed and paid in the dates, due now, last invoice.
ReportTable allCustomers(ReportData d, ReportQuery q) {
  final counted = d.counted(q);
  final everything = countedInvoices(d.invoices);
  final names = <String, String>{
    for (final customer in d.customers)
      if (customer['is_active'] != false)
        _key(customer['name']): _name(customer['name']),
    for (final invoice in counted)
      _key(invoice['customer_name']): _name(invoice['customer_name']),
  };
  final phones = {
    for (final customer in d.customers)
      _key(customer['name']): _name(customer['phone'], ''),
  };
  final paidIn = <String, Paise>{};
  for (final payment in d.received(q)) {
    final key = _key(d.invoiceOf(payment['invoice_id'])?['customer_name']);
    paidIn[key] = (paidIn[key] ?? Paise.zero) + _money(payment['amount']);
  }
  final rows = <ReportRow>[];
  for (final MapEntry(:key, value: name) in names.entries) {
    final mine = counted.where((i) => _key(i['customer_name']) == key);
    final all = everything.where((i) => _key(i['customer_name']) == key);
    final last = all
        .map((i) => _day(i['invoice_date']))
        .fold<String>('', (a, b) => b.compareTo(a) > 0 ? b : a);
    rows.add(
      ReportRow([
        name,
        phones[key] ?? '',
        _sum(mine, 'total_amount'),
        paidIn[key] ?? Paise.zero,
        _sum(all, 'balance_amount'),
        _date(last),
      ], customer: name),
    );
  }
  rows.sort(
    (a, b) =>
        '${a.cells[0]}'.toLowerCase().compareTo('${b.cells[0]}'.toLowerCase()),
  );
  final shown = _searched(q, rows);
  Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
  return ReportTable(
    title: 'All customers',
    columns: const [
      ReportColumn('Customer'),
      ReportColumn('Mobile'),
      ReportColumn('Billed', ColumnKind.money),
      ReportColumn('Paid', ColumnKind.money),
      ReportColumn('Due now', ColumnKind.money),
      ReportColumn('Last invoice', ColumnKind.date),
    ],
    rows: shown,
    totals: [
      'Total',
      _count(shown.length, 'customer'),
      column(2),
      column(3),
      column(4),
      null,
    ],
    tiles: [
      ('Customers', '${shown.length}'),
      ('Billed', _rupees(column(2))),
      ('Due now', _rupees(column(4))),
    ],
    empty: 'No customers yet.',
  );
}

ReportTable salesByCustomer(ReportData d, ReportQuery q) {
  final groups = <String, List<ReportRecord>>{};
  for (final invoice in d.counted(q)) {
    groups.putIfAbsent(_key(invoice['customer_name']), () => []).add(invoice);
  }
  final rows =
      [
        for (final group in groups.values)
          ReportRow([
            _name(group.first['customer_name']),
            group.length,
            _sum(group, 'subtotal'),
            _sum(group, 'tax_amount'),
            _sum(group, 'total_amount'),
            _sum(group, 'balance_amount'),
          ], customer: _name(group.first['customer_name'])),
      ]..sort(
        (a, b) =>
            (b.cells[4] as Paise).value.compareTo((a.cells[4] as Paise).value),
      );
  final shown = _searched(q, rows);
  Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
  final count = shown.fold(0, (n, r) => n + (r.cells[1] as int));
  return ReportTable(
    title: 'Sales by customer',
    columns: const [
      ReportColumn('Customer'),
      ReportColumn('Invoices', ColumnKind.number),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('Tax', ColumnKind.money),
      ReportColumn('Total', ColumnKind.money),
      ReportColumn('Due', ColumnKind.money),
    ],
    rows: shown,
    totals: ['Total', count, column(2), column(3), column(4), column(5)],
    tiles: [('Customers', '${shown.length}'), ('Sales', _rupees(column(4)))],
  );
}

ReportTable itemsByCustomer(ReportData d, ReportQuery q) {
  final lines = <String, (String, String, num, Paise)>{};
  for (final invoice in d.counted(q)) {
    final customer = _name(invoice['customer_name']);
    for (final item in _items(invoice)) {
      final name = _itemName(item);
      final key = '${_key(customer)}|${_key(name)}';
      final (_, _, quantity, amount) =
          lines[key] ?? (customer, name, 0, Paise.zero);
      lines[key] = (
        customer,
        name,
        quantity + (num.tryParse('${item['quantity']}') ?? 0),
        amount + itemTax(item, invoice).total,
      );
    }
  }
  final rows =
      [
        for (final (customer, name, quantity, amount) in lines.values)
          ReportRow([customer, name, quantity, amount], customer: customer),
      ]..sort((a, b) {
        final name = '${a.cells[0]}'.toLowerCase().compareTo(
          '${b.cells[0]}'.toLowerCase(),
        );
        return name != 0
            ? name
            : (b.cells[3] as Paise).value.compareTo(
                (a.cells[3] as Paise).value,
              );
      });
  final shown = _searched(q, rows);
  return ReportTable(
    title: 'Items by customer',
    columns: const [
      ReportColumn('Customer'),
      ReportColumn('Item'),
      ReportColumn('Quantity', ColumnKind.number),
      ReportColumn('Amount', ColumnKind.money),
    ],
    rows: shown,
    totals: [
      'Total',
      '',
      null,
      Paise.sum(shown.map((r) => r.cells[3] as Paise)),
    ],
  );
}

// ---------------------------------------------------------------- Items

class _ItemTotals {
  _ItemTotals(this.name, this.hsn, this.unit);
  final String name;
  final String hsn;
  final String unit;
  num quantity = 0;
  Paise taxable = Paise.zero;
  Paise tax = Paise.zero;
  Paise total = Paise.zero;
}

Map<String, _ItemTotals> _itemTotals(ReportData d, ReportQuery q) {
  final items = <String, _ItemTotals>{};
  for (final invoice in d.counted(q)) {
    for (final item in _items(invoice)) {
      final name = _itemName(item);
      final product = d.productOf(item);
      final totals = items.putIfAbsent(
        _key(name),
        () => _ItemTotals(
          name,
          _name(product?['hsn_sac_code'], ''),
          _name(item['uqc_code'] ?? item['unit'] ?? product?['uqc_code'], ''),
        ),
      );
      final money = itemTax(item, invoice);
      totals
        ..quantity += num.tryParse('${item['quantity']}') ?? 0
        ..taxable = totals.taxable + money.taxable
        ..tax = totals.tax + money.igst + money.cgst + money.sgst
        ..total = totals.total + money.total;
    }
  }
  return items;
}

ReportTable itemWiseSales(ReportData d, ReportQuery q) {
  final items = _itemTotals(d, q).values.toList()
    ..sort((a, b) => b.total.value.compareTo(a.total.value));
  final rows = _searched(q, [
    for (final item in items)
      ReportRow([
        item.name,
        item.hsn,
        item.quantity,
        item.unit,
        item.taxable,
        item.tax,
        item.total,
      ]),
  ]);
  Paise column(int i) => Paise.sum(rows.map((r) => r.cells[i] as Paise));
  return ReportTable(
    title: 'Item-wise sales',
    columns: const [
      ReportColumn('Item'),
      ReportColumn('HSN/SAC'),
      ReportColumn('Quantity', ColumnKind.number),
      ReportColumn('Unit'),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('Tax', ColumnKind.money),
      ReportColumn('Total', ColumnKind.money),
    ],
    rows: rows,
    totals: ['Total', '', null, '', column(4), column(5), column(6)],
    tiles: [('Items sold', '${rows.length}'), ('Sales', _rupees(column(6)))],
  );
}

/// Best sellers: the top 10 by amount, or by quantity when [ReportQuery.option]
/// is "quantity".
ReportTable bestSellers(ReportData d, ReportQuery q) {
  final byQuantity = q.option == 'quantity';
  final items = _itemTotals(d, q).values.toList()
    ..sort(
      (a, b) => byQuantity
          ? b.quantity.compareTo(a.quantity)
          : b.total.value.compareTo(a.total.value),
    );
  final rows = _searched(q, [
    for (final (index, item) in items.take(10).indexed)
      ReportRow([index + 1, item.name, item.quantity, item.unit, item.total]),
  ]);
  return ReportTable(
    title: 'Best sellers',
    columns: const [
      ReportColumn('#', ColumnKind.number),
      ReportColumn('Item'),
      ReportColumn('Quantity', ColumnKind.number),
      ReportColumn('Unit'),
      ReportColumn('Amount', ColumnKind.money),
    ],
    rows: rows,
    tiles: [('Ranked by', byQuantity ? 'Quantity' : 'Amount')],
  );
}

// ------------------------------------------------------------------ GST

/// The GST invoices: tax invoices only (plain invoices made before GST
/// registration are left out).
List<ReportRecord> taxInvoices(ReportData d, ReportQuery q) => [
  for (final invoice in d.counted(q))
    if (invoice['is_tax_invoice'] != false) invoice,
];

bool _interState(ReportRecord invoice, ReportQuery q) {
  if (_money(invoice['igst_amount']).value > 0) return true;
  if (_money(invoice['cgst_amount']).value > 0) return false;
  final pos = _name(invoice['place_of_supply'], '');
  return pos.isNotEmpty &&
      q.businessState.isNotEmpty &&
      !sameGstState(pos, q.businessState);
}

/// GSTR-3B, the sales part: 3.1 outward supplies and 3.2 inter-state
/// supplies to unregistered persons by place of supply.
ReportTable gstr3bSales(ReportData d, ReportQuery q) {
  var taxable = Paise.zero,
      igst = Paise.zero,
      cgst = Paise.zero,
      sgst = Paise.zero;
  var nilExempt = Paise.zero;
  final unregistered = <String, (Paise, Paise)>{};
  for (final invoice in taxInvoices(d, q)) {
    final inter = _interState(invoice, q);
    for (final item in _items(invoice)) {
      final money = itemTax(item, invoice);
      final rate =
          num.tryParse('${item['gst_rate'] ?? item['gst_percent']}') ?? 0;
      if (rate == 0) {
        nilExempt = nilExempt + money.taxable;
        continue;
      }
      taxable = taxable + money.taxable;
      igst = igst + money.igst;
      cgst = cgst + money.cgst;
      sgst = sgst + money.sgst;
      if (inter && !isB2b(invoice)) {
        final pos = _name(invoice['place_of_supply'], 'Not given');
        final (t, i) = unregistered[pos] ?? (Paise.zero, Paise.zero);
        unregistered[pos] = (t + money.taxable, i + money.igst);
      }
    }
  }
  final rows = <ReportRow>[
    const ReportRow(['3.1 Outward supplies'], bold: true),
    ReportRow([
      '(a) Taxable outward supplies (other than zero-rated, nil-rated and exempted)',
      taxable,
      igst,
      cgst,
      sgst,
      Paise.zero,
    ]),
    ReportRow([
      '(b) Zero-rated outward supplies',
      Paise.zero,
      Paise.zero,
      null,
      null,
      Paise.zero,
    ]),
    ReportRow([
      '(c) Other outward supplies (nil-rated, exempted)',
      nilExempt,
      null,
      null,
      null,
      null,
    ]),
    ReportRow([
      '(d) Inward supplies liable to reverse charge',
      Paise.zero,
      Paise.zero,
      Paise.zero,
      Paise.zero,
      Paise.zero,
    ]),
    ReportRow([
      '(e) Non-GST outward supplies',
      Paise.zero,
      null,
      null,
      null,
      null,
    ]),
    const ReportRow([
      '3.2 Inter-state supplies to unregistered persons',
    ], bold: true),
    for (final MapEntry(:key, :value)
        in (unregistered.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key))))
      ReportRow([
        '${gstStateCode(key) ?? ''}-$key'.replaceFirst(RegExp(r'^-'), ''),
        value.$1,
        value.$2,
        null,
        null,
        null,
      ]),
  ];
  return ReportTable(
    title: 'GSTR-3B sales',
    columns: const [
      ReportColumn('Nature of supplies'),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('IGST', ColumnKind.money),
      ReportColumn('CGST', ColumnKind.money),
      ReportColumn('SGST', ColumnKind.money),
      ReportColumn('Cess', ColumnKind.money),
    ],
    rows: rows,
    tiles: [
      ('Taxable value', _rupees(taxable)),
      ('Tax', _rupees(igst + cgst + sgst)),
    ],
    notes: const [
      'Only the sales part of GSTR-3B. Simplek keeps no purchases, so input tax credit (table 4) is not here.',
    ],
  );
}

/// HSN/SAC summary (GSTR-1 table 12), with B2B and B2C apart.
ReportTable hsnSummary(ReportData d, ReportQuery q) {
  final lines = <String, List<Object>>{};
  for (final invoice in taxInvoices(d, q)) {
    final kind = isB2b(invoice) ? 'B2B' : 'B2C';
    for (final item in _items(invoice)) {
      final product = d.productOf(item);
      final hsn = _name(product?['hsn_sac_code'], '');
      final unit = _name(
        item['uqc_code'] ?? item['unit'] ?? product?['uqc_code'],
        'NOS',
      );
      final rate =
          num.tryParse('${item['gst_rate'] ?? item['gst_percent']}') ?? 0;
      final key = '$kind|$hsn|$unit|$rate';
      final line = lines.putIfAbsent(
        key,
        () => [
          kind,
          hsn.isEmpty ? 'Missing' : hsn,
          _name(product?['hsn_sac_description'] ?? item['item_name'], ''),
          unit,
          0,
          rate,
          Paise.zero,
          Paise.zero,
          Paise.zero,
          Paise.zero,
        ],
      );
      final money = itemTax(item, invoice);
      line[4] = (line[4] as num) + (num.tryParse('${item['quantity']}') ?? 0);
      line[6] = (line[6] as Paise) + money.taxable;
      line[7] = (line[7] as Paise) + money.igst;
      line[8] = (line[8] as Paise) + money.cgst;
      line[9] = (line[9] as Paise) + money.sgst;
    }
  }
  final rows = lines.values.toList()
    ..sort((a, b) {
      final kind = '${a[0]}'.compareTo('${b[0]}');
      if (kind != 0) return kind;
      final hsn = '${a[1]}'.compareTo('${b[1]}');
      return hsn != 0 ? hsn : (a[5] as num).compareTo(b[5] as num);
    });
  final shown = _searched(q, [for (final row in rows) ReportRow(row)]);
  Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
  final missing = shown.where((r) => r.cells[1] == 'Missing').length;
  return ReportTable(
    title: 'HSN/SAC summary',
    columns: const [
      ReportColumn('B2B / B2C'),
      ReportColumn('HSN/SAC'),
      ReportColumn('Description'),
      ReportColumn('UQC'),
      ReportColumn('Quantity', ColumnKind.number),
      ReportColumn('Rate', ColumnKind.percent),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('IGST', ColumnKind.money),
      ReportColumn('CGST', ColumnKind.money),
      ReportColumn('SGST', ColumnKind.money),
    ],
    rows: shown,
    totals: [
      'Total',
      '',
      '',
      '',
      null,
      null,
      column(6),
      column(7),
      column(8),
      column(9),
    ],
    tiles: [
      ('Taxable value', _rupees(column(6))),
      ('Tax', _rupees(column(7) + column(8) + column(9))),
      if (missing > 0) ('Missing HSN/SAC', '$missing'),
    ],
  );
}

ReportTable gstRateWise(ReportData d, ReportQuery q) {
  final rates = <num, List<Object>>{};
  for (final invoice in taxInvoices(d, q)) {
    for (final item in _items(invoice)) {
      final rate =
          num.tryParse('${item['gst_rate'] ?? item['gst_percent']}') ?? 0;
      final line = rates.putIfAbsent(
        rate,
        () => [
          rate,
          Paise.zero,
          Paise.zero,
          Paise.zero,
          Paise.zero,
          Paise.zero,
        ],
      );
      final money = itemTax(item, invoice);
      line[1] = (line[1] as Paise) + money.taxable;
      line[2] = (line[2] as Paise) + money.igst;
      line[3] = (line[3] as Paise) + money.cgst;
      line[4] = (line[4] as Paise) + money.sgst;
      line[5] = (line[5] as Paise) + money.total;
    }
  }
  final keys = rates.keys.toList()..sort();
  final rows = _searched(q, [for (final rate in keys) ReportRow(rates[rate]!)]);
  Paise column(int i) => Paise.sum(rows.map((r) => r.cells[i] as Paise));
  return ReportTable(
    title: 'GST rate-wise report',
    columns: const [
      ReportColumn('GST rate', ColumnKind.percent),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('IGST', ColumnKind.money),
      ReportColumn('CGST', ColumnKind.money),
      ReportColumn('SGST', ColumnKind.money),
      ReportColumn('Total', ColumnKind.money),
    ],
    rows: rows,
    totals: ['Total', column(1), column(2), column(3), column(4), column(5)],
    tiles: [
      ('Taxable value', _rupees(column(1))),
      ('Tax', _rupees(column(2) + column(3) + column(4))),
    ],
  );
}

/// Documents issued (GSTR-1 table 13): each invoice series with its first
/// and last number, total, cancelled or deleted, and net issued. The same
/// rule as the server's `report_documents_issued`.
ReportTable documentsIssued(ReportData d, ReportQuery q) {
  final series = <String, List<(String, num?, bool)>>{};
  for (final invoice in d.invoices) {
    final number = _name(invoice['invoice_number'], '');
    if (number.isEmpty ||
        invoice['status'] == 'draft' ||
        invoice['is_tax_invoice'] == false ||
        !_inDates(invoice['invoice_date'], q)) {
      continue;
    }
    final counter = RegExp(r'([0-9]+)$').firstMatch(number)?.group(1);
    final name = number.toUpperCase().replaceFirst(RegExp(r'[0-9]+$'), '');
    series.putIfAbsent(name, () => []).add((
      number,
      counter == null ? null : num.parse(counter),
      invoice['status'] == 'cancelled' || invoice['deleted_at'] != null,
    ));
  }
  final names = series.keys.toList()..sort();
  final rows = <ReportRow>[];
  for (final name in names) {
    final docs = series[name]!
      ..sort((a, b) {
        if (a.$2 == null || b.$2 == null) return a.$1.compareTo(b.$1);
        return a.$2!.compareTo(b.$2!);
      });
    final cancelled = docs.where((doc) => doc.$3).length;
    rows.add(
      ReportRow([
        'Invoices for outward supply',
        docs.first.$1,
        docs.last.$1,
        docs.length,
        cancelled,
        docs.length - cancelled,
      ]),
    );
  }
  final shown = _searched(q, rows);
  int column(int i) => shown.fold(0, (n, r) => n + (r.cells[i] as int));
  return ReportTable(
    title: 'Documents issued',
    columns: const [
      ReportColumn('Nature of document'),
      ReportColumn('From'),
      ReportColumn('To'),
      ReportColumn('Total', ColumnKind.number),
      ReportColumn('Cancelled', ColumnKind.number),
      ReportColumn('Net issued', ColumnKind.number),
    ],
    rows: shown,
    totals: ['Total', '', '', column(3), column(4), column(5)],
    tiles: [('Series', '${shown.length}'), ('Net issued', '${column(5)}')],
    notes: const [
      'Each series on its own line, including each phone\'s offline series (P1, P2…). Deleted invoices count as cancelled.',
    ],
  );
}

ReportTable stateWiseSales(ReportData d, ReportQuery q) {
  final states = <String, List<Object>>{};
  for (final invoice in taxInvoices(d, q)) {
    final pos = _name(
      invoice['place_of_supply'],
      q.businessState.isEmpty ? 'Not given' : q.businessState,
    );
    final line = states.putIfAbsent(
      pos,
      () => [
        pos,
        0,
        Paise.zero,
        Paise.zero,
        Paise.zero,
        Paise.zero,
        Paise.zero,
      ],
    );
    line[1] = (line[1] as int) + 1;
    line[2] = (line[2] as Paise) + _money(invoice['subtotal']);
    line[3] = (line[3] as Paise) + _money(invoice['igst_amount']);
    line[4] = (line[4] as Paise) + _money(invoice['cgst_amount']);
    line[5] = (line[5] as Paise) + _money(invoice['sgst_amount']);
    line[6] = (line[6] as Paise) + _money(invoice['total_amount']);
  }
  final rows = states.values.toList()
    ..sort((a, b) => (b[6] as Paise).value.compareTo((a[6] as Paise).value));
  final shown = _searched(q, [for (final row in rows) ReportRow(row)]);
  Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
  return ReportTable(
    title: 'State-wise sales',
    columns: const [
      ReportColumn('Place of supply'),
      ReportColumn('Invoices', ColumnKind.number),
      ReportColumn('Taxable value', ColumnKind.money),
      ReportColumn('IGST', ColumnKind.money),
      ReportColumn('CGST', ColumnKind.money),
      ReportColumn('SGST', ColumnKind.money),
      ReportColumn('Total', ColumnKind.money),
    ],
    rows: shown,
    totals: [
      'Total',
      shown.fold<int>(0, (n, r) => n + (r.cells[1] as int)),
      column(2),
      column(3),
      column(4),
      column(5),
      column(6),
    ],
    tiles: [('States', '${shown.length}'), ('Sales', _rupees(column(6)))],
  );
}

// Round 2, R21: the Stock group. Quantities only: no cost price and no
// stock value (the owner's decision).

String _unit(ReportRecord product) => '${product['uqc_code'] ?? ''}'.trim();

/// Stock summary: each item's stock at the end of the dates (or now).
ReportTable stockSummary(ReportData d, ReportQuery q) {
  final stock = d.stock;
  final rows = _searched(q, [
    for (final product in stock.products)
      () {
        final id = product['id'];
        final now = stock.balance(id, asOf: q.to);
        final low = num.tryParse('${product['low_stock_at'] ?? ''}');
        final state = now < 0
            ? StockState.belowZero
            : now == 0
            ? StockState.out
            : low != null && now <= low
            ? StockState.low
            : StockState.ok;
        return ReportRow([
          _name(product['name']),
          _unit(product),
          now,
          low,
          stockStateLabel(state),
        ]);
      }(),
  ]);
  int count(String label) => rows.where((r) => r.cells[4] == label).length;
  return ReportTable(
    title: 'Stock summary',
    columns: const [
      ReportColumn('Item'),
      ReportColumn('Unit'),
      ReportColumn('In stock', ColumnKind.number),
      ReportColumn('Low stock alert at', ColumnKind.number),
      ReportColumn('Status'),
    ],
    rows: rows,
    tiles: [
      ('Items', '${rows.length}'),
      ('Low', '${count('Low')}'),
      ('Out of stock', '${count('Out of stock')}'),
      ('Below zero', '${count('Below zero')}'),
    ],
    empty: 'No items track stock yet. Turn on Track stock on a product.',
  );
}

/// Stock movement: opening, added, sold, removed (by reason), adjusted and
/// closing stock of each item in the dates.
ReportTable stockMovement(ReportData d, ReportQuery q) {
  final rows = _searched(q, [
    for (final period in d.stock.period(from: q.from, to: q.to))
      ReportRow([
        _name(period.product['name']),
        _unit(period.product),
        period.opening,
        period.added,
        period.sold,
        period.removedTotal,
        [
          for (final reason in period.removed.entries)
            '${reason.key} ${stockQty(reason.value)}',
        ].join(' · '),
        period.adjusted,
        period.closing,
      ]),
  ]);
  num column(int i) =>
      roundQty(rows.fold<num>(0, (sum, r) => sum + (r.cells[i] as num)));
  return ReportTable(
    title: 'Stock movement',
    columns: const [
      ReportColumn('Item'),
      ReportColumn('Unit'),
      ReportColumn('Opening', ColumnKind.number),
      ReportColumn('Added', ColumnKind.number),
      ReportColumn('Sold', ColumnKind.number),
      ReportColumn('Removed', ColumnKind.number),
      ReportColumn('Removed for'),
      ReportColumn('Adjusted', ColumnKind.number),
      ReportColumn('Closing', ColumnKind.number),
    ],
    rows: rows,
    tiles: [
      ('Items', '${rows.length}'),
      ('Added', stockQty(column(3))),
      ('Sold', stockQty(column(4))),
      ('Removed', stockQty(column(5))),
    ],
    notes: const [
      'Quantities only: Simplek keeps no cost price or stock value.',
    ],
    empty: 'No items track stock yet. Turn on Track stock on a product.',
  );
}

/// Low / out of stock: the items that need stock now.
ReportTable lowStock(ReportData d, ReportQuery q) {
  final stock = d.stock;
  final rows = _searched(q, [
    for (final product in stock.needingAttention())
      ReportRow([
        _name(product['name']),
        _unit(product),
        stock.balance(product['id']),
        num.tryParse('${product['low_stock_at'] ?? ''}'),
        stockStateLabel(stock.state(product['id'])),
      ]),
  ]);
  return ReportTable(
    title: 'Low / out of stock',
    columns: const [
      ReportColumn('Item'),
      ReportColumn('Unit'),
      ReportColumn('In stock', ColumnKind.number),
      ReportColumn('Low stock alert at', ColumnKind.number),
      ReportColumn('Status'),
    ],
    rows: rows,
    tiles: [('Items', '${rows.length}')],
    empty: 'Every item has stock.',
  );
}
