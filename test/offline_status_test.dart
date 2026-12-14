// Part O5: the offline banner, the "Waiting" mark and what Sync and backup
// says about a change waiting on the phone or refused by the server.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart';
import 'package:simplek/offline/local_tables.dart';
import 'package:simplek/offline/outbox_order.dart';

OutboxItem _item(
  String kind,
  String id, {
  Map<String, dynamic> payload = const {},
  bool rejected = false,
}) => OutboxItem(
  seq: id.hashCode,
  kind: kind,
  entityId: id,
  payload: payload,
  createdAt: DateTime(2026, 12, 14),
  rejected: rejected,
  error: rejected ? 'GSTIN is not valid' : null,
);

void main() {
  test('the banner says what waits, and is quiet when nothing does', () {
    final outbox = [
      _item(OutboxKind.invoice, 'a'),
      _item(OutboxKind.invoice, 'b'),
      _item(OutboxKind.invoice, 'c'),
      _item(OutboxKind.payment, 'd'),
    ];
    expect(
      offlineBannerText(offline: true, outbox: outbox, justUploaded: false),
      'Offline · 3 invoices, 1 payment waiting to upload',
    );
    expect(
      offlineBannerText(offline: true, outbox: const [], justUploaded: false),
      'Offline',
    );
    expect(
      offlineBannerText(offline: false, outbox: const [], justUploaded: false),
      isNull,
    );
    expect(
      offlineBannerText(offline: false, outbox: const [], justUploaded: true),
      'All changes uploaded',
    );
    expect(
      offlineBannerText(
        offline: false,
        outbox: [_item(OutboxKind.customer, 'x', rejected: true)],
        justUploaded: false,
      ),
      '1 change needs your attention',
    );
  });

  test('a waiting or refused change is named in words', () {
    expect(
      outboxItemTitle(
        _item(
          OutboxKind.invoice,
          'a',
          payload: {
            'p_header': {'invoice_number': 'INV/2026-27/P1-03'},
          },
        ),
        null,
      ),
      'Invoice INV/2026-27/P1-03',
    );
    expect(
      outboxItemTitle(
        _item(OutboxKind.payment, 'p', payload: {'p_amount': 500}),
        null,
      ),
      contains('Payment of'),
    );
    expect(
      outboxItemTitle(
        _item(
          OutboxKind.customer,
          'c',
          payload: {
            'row': {'name': 'Asha Traders'},
          },
        ),
        null,
      ),
      'Customer "Asha Traders"',
    );
  });

  testWidgets('the Waiting mark has a word, not colour alone', (tester) async {
    OfflineSync.outbox.value = [_item(OutboxKind.invoice, 'i1')];
    addTearDown(() => OfflineSync.outbox.value = const []);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(children: [WaitingFor('i1'), WaitingFor('other')]),
        ),
      ),
    );
    expect(find.text('Waiting'), findsOneWidget);
    OfflineSync.outbox.value = const [];
    await tester.pump();
    expect(find.text('Waiting'), findsNothing);
  });
}
