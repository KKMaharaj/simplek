// Round 2, R12/R13: the Invoices list worked out on the phone (offline)
// gives the same answers as the server's invoice_list for the same invoices
// (supabase/tests/20261221_invoice_list_regressions.sql). "Today" is
// 2095-04-25.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/money.dart';
import 'package:simplek/offline/local_queries.dart';
import 'package:simplek/ui_kit.dart';

final _today = DateTime(2095, 4, 25);

Map<String, dynamic> _invoice(
  String? number,
  String date,
  String? due,
  String status,
  String customer,
  num total,
  num balance, {
  String gstin = '',
  String created = '',
  bool deleted = false,
}) => {
  'id': number ?? 'draft',
  'invoice_number': number,
  'invoice_date': date,
  'due_date': due,
  'status': status,
  'customer_name': customer,
  'customer_gstin': gstin,
  'total_amount': total,
  'balance_amount': balance,
  'created_at': created.isEmpty ? '${date}T10:00:00Z' : created,
  'deleted_at': deleted ? '2095-04-24T10:00:00Z' : null,
};

final _invoices = [
  _invoice(
    'INV/A',
    '2095-04-02',
    '2095-04-09',
    'paid',
    'Asha Traders',
    118,
    0,
    gstin: '29ABCDE1234F1Z5',
  ),
  _invoice(
    'INV/B',
    '2095-04-05',
    '2095-04-12',
    'partial',
    'Ravi',
    236.50,
    136.25,
  ),
  _invoice(
    'INV/C',
    '2095-04-20',
    '2095-04-27',
    'sent',
    'Asha Traders',
    50.10,
    50.10,
  ),
  _invoice('INV/D', '2095-03-10', '2095-03-17', 'sent', 'Ravi', 300, 300),
  _invoice('INV/G', '2095-04-24', null, 'partial', 'Bala', 80, 50),
  _invoice(
    'INV/F',
    '2095-04-23',
    '2095-04-24',
    'sent',
    'Ravi',
    555,
    555,
    deleted: true,
  ),
  _invoice(null, '2095-04-21', null, 'draft', 'Ravi', 999, 999),
];

List<String> _numbers(Map<String, dynamic> page) => [
  for (final row in page['rows'] as List) '${row['invoice_number'] ?? 'draft'}',
];

void main() {
  test('counts and newest first', () {
    final page = localInvoicePage(_invoices, today: _today);
    expect(page['counts'], {
      'all': 6,
      'unpaid': 1,
      'overdue': 2,
      'part_paid': 1,
      'paid': 1,
      'draft': 1,
    });
    expect(page['total'], 6);
    expect(
      [
        for (final row in page['rows'] as List)
          '${row['invoice_number'] ?? 'draft'}:${row['state']}',
      ],
      [
        'INV/G:part_paid',
        'draft:draft',
        'INV/C:unpaid',
        'INV/B:overdue',
        'INV/A:paid',
        'INV/D:overdue',
      ],
    );
  });

  test('overdue summary', () {
    final page = localInvoicePage(_invoices, state: 'overdue', today: _today);
    expect(page['total'], 2);
    expect(Paise.parse(page['due']), Paise.parse('436.25'));
  });

  test('customer, dates and paging', () {
    final page = localInvoicePage(
      _invoices,
      from: DateTime(2095, 4, 1),
      to: DateTime(2095, 4, 30),
      customer: 'ravi',
      today: _today,
      sort: 'amount_desc',
      limit: 1,
    );
    expect(page['total'], 2);
    expect(_numbers(page), ['draft']);
  });

  test('GSTIN is searched only when asked', () {
    expect(
      localInvoicePage(
        _invoices,
        term: '1234F',
        gst: true,
        today: _today,
      )['total'],
      1,
    );
    expect(
      localInvoicePage(_invoices, term: '1234F', today: _today)['total'],
      0,
    );
  });

  test('customer A-Z and due date soonest', () {
    final names = [
      for (final row
          in localInvoicePage(
                _invoices,
                sort: 'customer',
                today: _today,
              )['rows']
              as List)
        row['customer_name'],
    ];
    expect(names.take(4), ['Asha Traders', 'Asha Traders', 'Bala', 'Ravi']);
    expect(_numbers(localInvoicePage(_invoices, sort: 'due', today: _today)), [
      'INV/D',
      'INV/A',
      'INV/B',
      'INV/C',
      'INV/G',
      'draft',
    ]);
  });

  test('the row shows the same state as the list', () {
    for (final invoice in _invoices.where((i) => i['deleted_at'] == null)) {
      final word = switch (invoiceListState(invoice, _today)) {
        'part_paid' => 'Part paid',
        final state => state[0].toUpperCase() + state.substring(1),
      };
      expect(invoiceStateOf(invoice, today: _today).word, word);
    }
  });
}
