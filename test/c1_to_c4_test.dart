// C1–C4 (13 Dec 2026): the payment message, the WhatsApp / email text for
// invoices and quotations, the 6-day quotation default and PDF file names.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart';
import 'package:simplek/money.dart';

void main() {
  group('C1 payment recorded', () {
    test('names the amount and the invoice', () {
      expect(
        paymentRecordedMessage(Paise.parse('5600'), 'INV/2026-27/24'),
        'Payment of ₹5,600.00 recorded for INV/2026-27/24',
      );
      expect(
        paymentRecordedMessage(Paise.parse('110000'), ''),
        'Payment of ₹1,10,000.00 recorded',
      );
    });
  });
}
