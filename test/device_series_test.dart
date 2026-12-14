// Part O2 (owner's decision, 29 Nov 2026): each phone has its own invoice
// series. The server's side is in
// supabase/tests/20261216_device_series_regressions.sql.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart' show documentsIssuedLine, offlineAsOfText;
import 'package:simplek/offline/device_series.dart';

void main() {
  test('phone numbers look like INV/2026-27/P1-01', () {
    expect(
      formatDeviceNumber('inv', DateTime(2026, 12, 14), 'P1', 1),
      'INV/2026-27/P1-01',
    );
    expect(
      formatDeviceNumber('QTN', DateTime(2027, 3, 31), 'P2', 9),
      'QTN/2026-27/P2-09',
    );
    // At least two digits, growing when needed (owner's rule, 19 Nov).
    expect(
      formatDeviceNumber('INV', DateTime(2026, 4, 1), 'P1', 100),
      'INV/2026-27/P1-100',
    );
    expect(financialYearLabel(DateTime(2099, 4, 1)), '2099-00');
  });

  test('only phone-series numbers are recognised', () {
    expect(isDeviceSeriesNumber('INV/2026-27/P1-07'), isTrue);
    expect(isDeviceSeriesNumber('inv/2026-27/p12-100'), isTrue);
    expect(isDeviceSeriesNumber('INV/2026-27/07'), isFalse);
    expect(isDeviceSeriesNumber('SHOP-P1'), isFalse);
    expect(isDeviceSeriesNumber(null), isFalse);
    expect(parseDeviceNumber('INV/2026-27/p3-12'), (code: 'P3', counter: 12));
  });

  test('the next number follows this phone and year only', () {
    final today = DateTime(2026, 12, 14);
    final documents = [
      (number: 'INV/2026-27/P1-01', date: DateTime(2026, 5, 1)),
      (number: 'BILL/2026-27/P1-04', date: DateTime(2026, 6, 1)),
      (number: 'INV/2026-27/P2-09', date: DateTime(2026, 6, 1)),
      (number: 'INV/2026-27/31', date: DateTime(2026, 6, 1)),
      (number: 'INV/2025-26/P1-40', date: DateTime(2026, 3, 1)),
    ];
    expect(
      nextDeviceNumber(
        prefix: 'INV',
        date: today,
        code: 'P1',
        documents: documents,
      ),
      'INV/2026-27/P1-05',
    );
    // The phone's own counter remembers a deleted P1-06.
    expect(
      nextDeviceNumber(
        prefix: 'INV',
        date: today,
        code: 'P1',
        documents: documents,
        storedCounter: 6,
      ),
      'INV/2026-27/P1-07',
    );
    // A new financial year starts again at 01.
    expect(
      nextDeviceNumber(
        prefix: 'INV',
        date: DateTime(2027, 4, 1),
        code: 'P1',
        documents: documents,
      ),
      'INV/2027-28/P1-01',
    );
    // A second phone runs from 01 too.
    expect(
      nextDeviceNumber(
        prefix: 'INV',
        date: today,
        code: 'P3',
        documents: documents,
      ),
      'INV/2026-27/P3-01',
    );
    expect(
      deviceCounterKey('invoice', 'p1', DateTime(2027, 1, 5)),
      'counter_invoice_P1_2026',
    );
  });

  test('Offline · as of, in the owner\'s words', () {
    expect(
      offlineAsOfText(DateTime(2026, 11, 29, 22, 15)),
      'Offline · as of 29 Nov, 10:15 pm',
    );
    expect(
      offlineAsOfText(DateTime(2026, 12, 1, 0, 5)),
      'Offline · as of 1 Dec, 12:05 am',
    );
    expect(offlineAsOfText(null), 'Offline');
  });

  test('documents issued in words', () {
    expect(documentsIssuedLine({'total': 1, 'cancelled': 0}), '1 invoice');
    expect(
      documentsIssuedLine({'total': 37, 'cancelled': 2}),
      '37 invoices, 2 cancelled or deleted, 35 net issued',
    );
  });
}
