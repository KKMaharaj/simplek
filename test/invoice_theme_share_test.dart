import 'dart:math';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:simplek/invoice_palette.dart';
import 'package:simplek/whatsapp_contact.dart';
import 'package:simplek/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'WhatsApp numbers normalize without corrupting international numbers',
    () {
      expect(whatsappNumber('98765 43210'), '919876543210');
      expect(whatsappNumber('+91 (98765) 43210'), '919876543210');
      expect(whatsappNumber('0091 9876543210'), '919876543210');
      expect(whatsappNumber('09876543210'), '919876543210');
      expect(whatsappNumber('+44 7700 900123'), '447700900123');
      expect(whatsappNumber(''), isNull);
      expect(whatsappNumber('123abc456789'), isNull);
      const message = 'Hello, PFA invoice INV/2026-27/1 & kindly pay.';
      final uri = whatsappChatUri('919876543210', message);
      expect(uri.path, '/919876543210');
      expect(uri.queryParameters['text'], message);
    },
  );

  // C9 (13 Dec 2026): ten themes on white paper, three colours each.
  test('ten readable themes on white paper and a stable default', () {
    expect(InvoicePalette.options.map((p) => p.id).toSet().length, 10);
    expect(InvoicePalette.options.first.label, 'Simplek Navy & Orange');
    expect(InvoicePalette.options.last.label, 'Black & Grey');
    expect(InvoicePalette.options.last.tag, 'Best for printing');
    expect(InvoicePalette.resolve(null).id, 'royal-sky');
    expect(InvoicePalette.resolve('unknown').id, 'royal-sky');
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (max(x, y) + .05) / (min(x, y) + .05);
    }

    for (final palette in InvoicePalette.options) {
      expect(palette.paperColor, const Color(0xFFFFFFFF), reason: palette.id);
      expect(
        contrast(Colors.white, palette.mainColor),
        greaterThanOrEqualTo(4.5),
        reason: '${palette.label}: white text on the main colour',
      );
      expect(
        contrast(palette.accentColor, Colors.white),
        greaterThanOrEqualTo(4.5),
        reason: '${palette.label}: accent text on white',
      );
      // Text stays readable on the light tint too.
      expect(
        contrast(const Color(0xFF1F2430), palette.tintColor),
        greaterThanOrEqualTo(7),
        reason: '${palette.label}: text on the tint',
      );
    }
  });

  test('old themes move to the new ones', () {
    expect(InvoicePalette.resolve('cream-blue').label, 'Royal Blue & Sky');
    expect(InvoicePalette.resolve('yellow-blue').label, 'Royal Blue & Sky');
    expect(InvoicePalette.resolve('white-blue').id, 'royal-sky');
    expect(InvoicePalette.resolve('white-green').id, 'forest-lime');
    expect(InvoicePalette.resolve('white-red').id, 'maroon-gold');
  });

  test('all ten real invoice PDFs render with multi-page line items', () async {
    final items = List.generate(48, (i) {
      final item = InvoiceLineItem();
      item.productController.text = 'Example product ${i + 1}';
      item.quantityController.text = '2';
      item.rateController.text = '500';
      item.gstRateController.text = '18';
      return item;
    });
    try {
      for (final palette in InvoicePalette.options) {
        final page = InvoicePreviewPage(
          customerName: 'Sample Customer',
          customerAddress: 'Customer Road\nMumbai, Maharashtra',
          customerGstin: '27ABCDE1234F1Z5',
          customerPhone: '9876543210',
          customerEmail: '',
          placeOfSupply: 'Maharashtra',
          invoiceDate: DateTime(2026, 9, 22),
          dueDate: DateTime(2026, 9, 29),
          terms: 'Please pay within seven days.',
          items: items,
          invoiceNumber: 'SAMPLE-001',
          balanceDue: 56640,
          previewProfile: {
            'name': 'Sample Business',
            'address': 'Sample Road, Mumbai',
            'businessState': 'Maharashtra',
            'invoiceTheme': palette.id,
            'bankName': 'Sample Bank',
            'bankAccount': '0000000000',
            'ifsc': 'SAMPLE',
          },
        );
        final bytes = await InvoicePdfRenderer(page).build(PdfPageFormat.a4);
        expect(bytes.take(4).toList(), [37, 80, 68, 70]);
        final output = File('tmp/pdfs/${palette.id}.pdf');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes);
      }
    } finally {
      for (final item in items) {
        item.dispose();
      }
    }
  });
}
