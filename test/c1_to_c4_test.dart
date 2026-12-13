// C1–C4 (13 Dec 2026): the payment message, the WhatsApp / email text for
// invoices and quotations, the 6-day quotation default and PDF file names.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/modern_ui.dart';
import 'package:simplek/money.dart';
import 'package:simplek/share_text.dart';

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
  const sender = MessageSender(
    name: 'Malabar Traders',
    phone: '98470 12345',
    email: 'hello@malabar.in',
  );

  group('C2 invoice message', () {
    test('the owner\'s layout, line by line', () {
      expect(
        invoiceMessage(
          customerName: 'Technosphere',
          number: 'INV/2026-27/03',
          from: sender,
          total: Paise.parse('11000'),
          dueDate: DateTime(2026, 12, 16),
        ),
        'Hello *Technosphere*,\n'
        '\n'
        'Here is your invoice *INV/2026-27/03* from *Malabar Traders*.\n'
        '\n'
        'Amount due: *₹11,000.00*\n'
        'Due date: 16 Dec 2026\n'
        '\n'
        'Please pay using the bank or UPI details on the invoice.\n'
        '\n'
        'For any help, contact us:\n'
        'Phone: 98470 12345\n'
        'Email: hello@malabar.in\n'
        '\n'
        'Thank you,\n'
        'Malabar Traders\n'
        '\n'
        '_Invoice made with Simplek · simplek.in_',
      );
    });

    test('leaves out an empty due date, phone and email', () {
      final text = invoiceMessage(
        customerName: 'Technosphere',
        number: 'INV/2026-27/03',
        from: const MessageSender(name: 'Malabar Traders'),
        total: Paise.parse('110000'),
      );
      expect(text, contains('Amount due: *₹1,10,000.00*\n\nPlease pay'));
      expect(text, isNot(contains('Due date')));
      expect(text, isNot(contains('contact us')));
      expect(text, isNot(contains('Phone')));
    });

    test('a part-paid invoice shows the balance and what was paid', () {
      final text = invoiceMessage(
        customerName: 'Technosphere',
        number: 'INV/2026-27/03',
        from: sender,
        total: Paise.parse('11000'),
        paid: Paise.parse('5000'),
      );
      expect(
        text,
        contains('Balance due: *₹6,000.00* (₹5,000.00 already paid)'),
      );
    });

    test('email: the same lines without the asterisks', () {
      final text = invoiceMessage(
        customerName: 'Technosphere',
        number: 'INV/2026-27/03',
        from: sender,
        total: Paise.parse('11000'),
        forEmail: true,
      );
      expect(
        text,
        startsWith(
          'Hello Technosphere,\n\nHere is your invoice '
          'INV/2026-27/03 from Malabar Traders.',
        ),
      );
      expect(text, isNot(contains('*')));
      expect(text, endsWith('\n\nInvoice made with Simplek · simplek.in'));
    });
  });

  group('C3 quotation message', () {
    test('total and validity', () {
      final text = quotationMessage(
        customerName: 'Technosphere',
        number: 'QTN/2026-27/05',
        from: sender,
        total: Paise.parse('25000'),
        quotationDate: DateTime(2026, 12, 9),
        validUntil: DateTime(2026, 12, 15),
      );
      expect(
        text,
        startsWith(
          'Hello *Technosphere*,\n\n'
          'Here is your quotation *QTN/2026-27/05* from *Malabar Traders*.\n\n'
          'Quotation total: *₹25,000.00*\n\n'
          'This quotation is valid until *15 Dec 2026* (6 days).\n'
          "Once you approve it, we'll send you the invoice.\n\n"
          'For any help, contact us:',
        ),
      );
      expect(text, endsWith('_Quotation made with Simplek · simplek.in_'));
    });
  });

  group('C3 quotation validity', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    tearDown(() => BusinessSettings.quoteValidDays.value = 6);

    for (final days in [6, 10]) {
      testWidgets('a new quotation is valid for the default $days days', (
        tester,
      ) async {
        BusinessSettings.quoteValidDays.value = days;
        await tester.pumpWidget(
          MaterialApp(
            theme: simplekTheme(Brightness.light),
            home: const QuotationBuilderPage(),
          ),
        );
        await tester.pumpAndSettle();
        final until = DateTime.now().add(Duration(days: days));
        expect(
          find.textContaining(screenDate(until), findRichText: true),
          findsOneWidget,
        );
      });
    }
  });
}
