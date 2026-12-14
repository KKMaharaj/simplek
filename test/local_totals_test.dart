// Part O3: totals worked out on the phone equal the server's for the same
// invoices. The same invoices and the same expected numbers are in
// supabase/tests/20261216_local_totals_regressions.sql, which checks
// dashboard_totals, report_summary, report_customers and report_items.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/offline/local_queries.dart';

Map<String, dynamic> _invoice(
  String id,
  String date,
  String status,
  String customer, {
  required num total,
  num paid = 0,
  num subtotal = 0,
  num tax = 0,
  num cgst = 0,
  num sgst = 0,
  num igst = 0,
  String gstin = '',
  bool taxInvoice = false,
  bool deleted = false,
  List<Map<String, dynamic>> items = const [],
}) => {
  'id': id,
  'invoice_number': 'INV/$id',
  'invoice_date': date,
  'status': status,
  'customer_name': customer,
  'customer_gstin': gstin,
  'total_amount': total,
  'paid_amount': paid,
  'balance_amount': ((total * 100).round() - (paid * 100).round()) / 100,
  'subtotal': subtotal,
  'tax_amount': tax,
  'cgst_amount': cgst,
  'sgst_amount': sgst,
  'igst_amount': igst,
  'is_tax_invoice': taxInvoice,
  'deleted_at': deleted ? '2095-04-24T10:00:00Z' : null,
  'items': items,
};

Map<String, dynamic> _item(String name, num qty, num taxable, num tax) => {
  'item_name': name,
  'quantity': qty,
  'taxable_amount': taxable,
  'tax_amount': tax,
  'total_amount': ((taxable * 100).round() + (tax * 100).round()) / 100,
};

/// The shared fixture (same as the SQL test).
final fixture = [
  _invoice(
    'A',
    '2095-04-02',
    'paid',
    'Asha Traders',
    total: 118,
    paid: 118,
    subtotal: 100,
    tax: 18,
    cgst: 9,
    sgst: 9,
    gstin: '29ABCDE1234F1Z5',
    taxInvoice: true,
    items: [_item('Tea', 2, 100, 18)],
  ),
  _invoice(
    'B',
    '2095-04-05',
    'partial',
    'Ravi',
    total: 236.50,
    paid: 100.25,
    subtotal: 200.42,
    tax: 36.08,
    igst: 36.08,
    taxInvoice: true,
    items: [_item('Coffee', 1, 200.42, 36.08)],
  ),
  _invoice(
    'C',
    '2095-04-20',
    'sent',
    'Asha Traders',
    total: 50.10,
    subtotal: 50.10,
    items: [_item('Tea', 1, 50.10, 0)],
  ),
  _invoice('D', '2095-04-21', 'draft', 'Ravi', total: 999),
  _invoice('E', '2095-04-22', 'cancelled', 'Ravi', total: 777),
  _invoice('F', '2095-04-23', 'sent', 'Ravi', total: 555, deleted: true),
];

void main() {
  test('Home totals: no deleted, draft or cancelled invoices', () {
    expect(localDashboardTotals(fixture), {
      'total_sales': 404.60,
      'collected': 218.25,
      'to_collect': 186.35,
      'invoice_count': 3,
      'unpaid_count': 2,
      'partly_paid_count': 1,
      'paid_count': 1,
    });
    final early = localDashboardTotals(
      fixture,
      from: DateTime(2095, 4, 1),
      to: DateTime(2095, 4, 10),
    );
    expect(early['total_sales'], 354.50);
    expect(early['invoice_count'], 2);
    final asha = localDashboardTotals(fixture, customer: 'Asha Traders');
    expect(asha['total_sales'], 168.10);
    expect(asha['to_collect'], 50.10);
  });

  test('report summary, with GSTR-1 figures over tax invoices only', () {
    final summary = localReportSummary(fixture);
    expect(summary['sales'], 404.60);
    expect(summary['collected'], 218.25);
    expect(summary['outstanding'], 186.35);
    expect(summary['invoice_count'], 3);
    expect(summary['paid_count'], 1);
    expect(summary['pending_count'], 2);
    expect(summary['taxable'], 300.42);
    expect(summary['cgst'], 9.0);
    expect(summary['sgst'], 9.0);
    expect(summary['igst'], 36.08);
    expect(summary['tax'], 54.08);
    expect(summary['b2b_count'], 1);
    expect(summary['b2b_total'], 118.0);
    expect(summary['b2c_count'], 1);
    expect(summary['b2c_total'], 236.50);
    expect(summary['plain_count'], 1);
    expect(summary['weeks'], [
      {'start': '2095-03-24', 'end': '2095-03-30', 'sales': 0.0},
      {'start': '2095-03-31', 'end': '2095-04-06', 'sales': 354.50},
      {'start': '2095-04-07', 'end': '2095-04-13', 'sales': 0.0},
      {'start': '2095-04-14', 'end': '2095-04-20', 'sales': 50.10},
    ]);
  });

  test('customer-wise and item-wise reports', () {
    expect(localReportCustomers(fixture), [
      {
        'customer': 'Ravi',
        'invoice_count': 1,
        'sales': 236.50,
        'tax': 36.08,
        'outstanding': 136.25,
      },
      {
        'customer': 'Asha Traders',
        'invoice_count': 2,
        'sales': 168.10,
        'tax': 18.0,
        'outstanding': 50.10,
      },
    ]);
    expect(localReportItems(fixture), [
      {
        'item': 'Coffee',
        'quantity': 1,
        'taxable': 200.42,
        'tax': 36.08,
        'sales': 236.50,
      },
      {
        'item': 'Tea',
        'quantity': 3,
        'taxable': 150.10,
        'tax': 18.0,
        'sales': 168.10,
      },
    ]);
  });

  test('the invoice list filters, searches and sorts like the server', () {
    List<String> ids(List<Map<String, dynamic>> rows) => [
      for (final row in rows) '${row['id']}',
    ];
    expect(ids(localInvoiceList(fixture)), ['E', 'D', 'C', 'B', 'A']);
    expect(ids(localInvoiceList(fixture, filter: 'Unpaid')), ['C', 'B']);
    expect(ids(localInvoiceList(fixture, filter: 'Drafts')), ['D']);
    expect(ids(localInvoiceList(fixture, filter: 'Paid')), ['A']);
    expect(ids(localInvoiceList(fixture, term: 'asha')), ['C', 'A']);
    expect(ids(localInvoiceList(fixture, term: '29ABC')), isEmpty);
    expect(ids(localInvoiceList(fixture, term: '29ABC', gst: true)), ['A']);
    expect(ids(localInvoiceList(fixture, sort: 'oldest')), [
      'A',
      'B',
      'C',
      'D',
      'E',
    ]);
    expect(ids(localInvoiceList(fixture, sort: 'due')), [
      'D',
      'E',
      'B',
      'C',
      'A',
    ]);
    expect(
      ids(
        localInvoiceList(
          fixture,
          from: DateTime(2095, 4, 3),
          to: DateTime(2095, 4, 21),
        ),
      ),
      ['D', 'C', 'B'],
    );
  });

  test('the quotation list filters and sorts like the server', () {
    final quotations = [
      {
        'id': 'q1',
        'quotation_number': 'QTN/1',
        'customer_name': 'Asha',
        'quotation_date': '2095-04-01',
        'status': 'sent',
        'total_amount': 10,
      },
      {
        'id': 'q2',
        'quotation_number': 'QTN/2',
        'customer_name': 'Ravi',
        'quotation_date': '2095-04-03',
        'status': 'sent',
        'total_amount': 30,
        'converted_invoice_id': 'i9',
      },
      {
        'id': 'q3',
        'quotation_number': 'QTN/3',
        'customer_name': 'Asha',
        'quotation_date': '2095-04-02',
        'status': 'accepted',
        'total_amount': 20,
      },
    ];
    List<String> ids(List<Map<String, dynamic>> rows) => [
      for (final row in rows) '${row['id']}',
    ];
    expect(ids(localQuotationList(quotations)), ['q2', 'q3', 'q1']);
    // A converted quotation shows under All only.
    expect(ids(localQuotationList(quotations, filter: 'Sent')), ['q1']);
    expect(ids(localQuotationList(quotations, term: 'asha')), ['q3', 'q1']);
    expect(ids(localQuotationList(quotations, sort: 'amount')), [
      'q2',
      'q3',
      'q1',
    ]);
    expect(ids(localQuotationList(quotations, sort: 'oldest')), [
      'q1',
      'q3',
      'q2',
    ]);
  });
}
