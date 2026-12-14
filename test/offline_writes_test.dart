// Part O4: saves made on the phone without internet are kept in its copy
// and queued to upload in order. The server's side of the queue (phone
// numbers, the plan limit, the edit check, conversion) is in
// supabase/tests/20261216_device_series_regressions.sql and
// 20261216_offline_convert_regressions.sql.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart';
import 'package:simplek/offline/local_tables.dart';
import 'package:simplek/offline/offline_copy.dart';
import 'package:simplek/offline/outbox_order.dart';

Future<OfflineCopy> _phoneCopy() async {
  final copy = OfflineCopy(MemoryTables());
  await copy.load();
  await copy.pull(
    (table, since) async => {
      'server_time': '2026-12-14T10:00:00Z',
      'rows': [
        if (table == 'quotations')
          {
            'id': 'q1',
            'quotation_number': 'QTN/2026-27/P1-01',
            'customer_name': 'Asha',
            'quotation_date': '2026-12-10',
            'total_amount': 118,
            'cgst_amount': 9,
            'sgst_amount': 9,
            'igst_amount': 0,
            'is_gst_quotation': true,
            'customer_gstin': '29AABCU9603R1ZM',
            'items': [
              {
                'id': 'qi1',
                'quotation_id': 'q1',
                'item_name': 'Tea',
                'quantity': 2,
                'unit_price': 50,
                'taxable_amount': 100,
                'tax_amount': 18,
                'total_amount': 118,
              },
            ],
          },
      ],
    },
  );
  return copy;
}

Map<String, dynamic> _header(String number, num total) => {
  'invoice_number': number,
  'customer_name': 'Asha',
  'invoice_date': '2026-12-14',
  'subtotal': total,
  'tax_amount': 0,
  'total_amount': total,
  'tax_type': 'none',
};

void main() {
  late OfflineCopy copy;

  setUp(() async {
    copy = await _phoneCopy();
    OfflineSync.copy = copy;
  });

  tearDown(() => OfflineSync.copy = null);

  test(
    'an invoice made offline keeps its number and waits to upload',
    () async {
      final saved = await OfflineWrites.saveInvoice(
        id: 'i1',
        header: _header('INV/2026-27/P1-01', 100),
        items: [
          {'item_name': 'Tea', 'quantity': 1, 'unit_price': 100},
        ],
        isEdit: false,
        prefix: 'INV',
        description: '',
        asDraft: false,
      );
      expect(saved!['invoice_number'], 'INV/2026-27/P1-01');
      expect(saved['status'], 'sent');
      expect(copy.byId('invoices', 'i1')!['_pending'], isTrue);
      final outbox = await copy.tables.outbox();
      expect(outbox.single.kind, OutboxKind.invoice);
      expect(outbox.single.payload['p_is_edit'], isFalse);
      // While it waits, a new save of it goes to the queue, not the server.
      await Future<void>.delayed(Duration.zero);
      expect(OfflineWrites.waiting('i1'), isTrue);
      expect(OfflineWrites.waiting('other'), isFalse);

      // Edited again before it uploaded: still one new invoice to upload.
      await OfflineWrites.saveInvoice(
        id: 'i1',
        header: _header('INV/2026-27/P1-01', 150),
        items: const [],
        isEdit: true,
        prefix: 'INV',
        description: '',
        asDraft: false,
      );
      final again = await copy.tables.outbox();
      expect(again.single.kind, OutboxKind.invoice);
      expect(again.single.payload['p_is_edit'], isFalse);
      expect((again.single.payload['p_header'] as Map)['total_amount'], 150);

      // The same number twice in a year is refused, as the server would.
      expect(
        () => OfflineWrites.saveInvoice(
          id: 'i2',
          header: _header('inv/2026-27/p1-01', 10),
          items: const [],
          isEdit: false,
          prefix: 'INV',
          description: '',
          asDraft: false,
        ),
        throwsA(isA<Exception>()),
      );
    },
  );

  test('an edit of an uploaded invoice sends the copy it changed', () async {
    await copy.applyServerRows('invoices', [
      {
        'id': 'i9',
        'invoice_number': 'INV/2026-27/24',
        'invoice_date': '2026-12-01',
        'status': 'sent',
        'total_amount': 100,
        'paid_amount': 0,
        'balance_amount': 100,
        'updated_at': '2026-12-01T09:00:00Z',
      },
    ]);
    await OfflineWrites.saveInvoice(
      id: 'i9',
      header: _header('INV/2026-27/24', 120),
      items: const [],
      isEdit: true,
      prefix: 'INV',
      description: '',
      asDraft: false,
    );
    final item = (await copy.tables.outbox()).single;
    expect(item.kind, OutboxKind.invoiceEdit);
    expect(item.payload['p_is_edit'], isTrue);
    expect(
      (item.payload['p_header'] as Map)['base_updated_at'],
      '2026-12-01T09:00:00Z',
    );
  });

  test('a payment offline updates the invoice at once', () async {
    await copy.applyServerRows('invoices', [
      {
        'id': 'i9',
        'invoice_number': 'INV/2026-27/24',
        'status': 'sent',
        'total_amount': 100,
        'paid_amount': 0,
        'balance_amount': 100,
      },
    ]);
    expect(
      await OfflineWrites.recordPayment({
        'p_invoice_id': 'i9',
        'p_amount': 40,
        'p_payment_method': 'cash',
        'p_payment_date': '2026-12-14',
        'p_client_request_id': 'pay-1',
      }),
      isTrue,
    );
    final invoice = copy.byId('invoices', 'i9')!;
    expect(invoice['paid_amount'], 40.0);
    expect(invoice['balance_amount'], 60.0);
    expect(invoice['status'], 'partial');
    // A figure the server works out again: not held back from downloads.
    expect(invoice['_pending'], isNull);
    expect(copy.byId('payments', 'pay-1')!['amount'], 40.0);
    final item = (await copy.tables.outbox()).single;
    expect(item.kind, OutboxKind.payment);
    expect(item.payload['p_client_request_id'], 'pay-1');
  });

  test(
    'a delete offline leaves the phone and uploads after the invoice',
    () async {
      await OfflineWrites.saveInvoice(
        id: 'i1',
        header: _header('INV/2026-27/P1-01', 100),
        items: const [],
        isEdit: false,
        prefix: 'INV',
        description: '',
        asDraft: false,
      );
      expect(await OfflineWrites.deleteInvoice('i1'), isTrue);
      expect(copy.byId('invoices', 'i1'), isNull);
      final order = uploadOrder(await copy.tables.outbox());
      expect(order.map((o) => o.kind), [
        OutboxKind.invoice,
        OutboxKind.invoiceDelete,
      ]);
    },
  );

  test(
    'a quotation converted offline becomes a phone-series invoice',
    () async {
      final invoice = await OfflineWrites.convertQuotation({
        'p_quotation_id': 'q1',
        'p_invoice_date': '2026-12-14',
        'p_number_prefix': 'INV',
        'p_invoice_number': 'INV/2026-27/P1-02',
        'p_invoice_id': 'i5',
      });
      expect(invoice!['invoice_number'], 'INV/2026-27/P1-02');
      expect(invoice['subtotal'], 100.0);
      expect(invoice['tax_amount'], 18.0);
      expect(invoice['is_tax_invoice'], isTrue);
      // Owner's answer of 14 Dec 2026: the quotation's customer GSTIN is kept.
      expect(invoice['customer_gstin'], '29AABCU9603R1ZM');
      expect((invoice['items'] as List).single['item_name'], 'Tea');
      expect(copy.byId('quotations', 'q1')!['converted_invoice_id'], 'i5');
      expect(
        (await copy.tables.outbox()).single.kind,
        OutboxKind.quotationConvert,
      );
    },
  );

  test('the plan limit on the phone counts what waits to upload', () async {
    final plan = {
      'plan_code': 'free',
      'allowed': 50,
      'used': 48,
      'enforced': true,
    };
    final tables = MemoryTables();
    expect(planLimitMessageOnPhone(plan, await tables.outbox()), isNull);
    await tables.addOutbox(OutboxKind.invoice, 'a', {'p_as_draft': false});
    // A draft doesn't count.
    await tables.addOutbox(OutboxKind.invoice, 'b', {'p_as_draft': true});
    expect(planLimitMessageOnPhone(plan, await tables.outbox()), isNull);
    await tables.addOutbox(OutboxKind.quotationConvert, 'c', {});
    expect(
      planLimitMessageOnPhone(plan, await tables.outbox()),
      "You've used your 50 free invoices.",
    );
    // Only blocks while the limits are enforced.
    expect(
      planLimitMessageOnPhone({
        ...plan,
        'enforced': false,
      }, await tables.outbox()),
      isNull,
    );
    expect(planLimitMessageOnPhone(null, await tables.outbox()), isNull);
  });
}
