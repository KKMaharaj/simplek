// The worked GST examples on the website (website change request 29 Nov 2026,
// part 3, section 7) must match the app's own money rule (lib/money.dart).
// Each amount on the page carries a data-gst key; this test works the same
// invoice out with LineMoney/DocumentMoney and compares the text.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/document_text.dart';
import 'package:simplek/money.dart';

String _cell(String html, String key) {
  final match = RegExp(
    'data-gst="${RegExp.escape(key)}"[^>]*>([^<]*)<',
  ).firstMatch(html);
  expect(match, isNotNull, reason: 'website/index.html has no data-gst="$key"');
  return match!.group(1)!.trim();
}

void main() {
  final html = File('website/index.html').readAsStringSync();

  test('same state: 100 plates at ₹180, 5% GST, CGST + SGST', () {
    final line = LineMoney.of(quantity: 100, rate: 180, gstRate: 5);
    final doc = DocumentMoney([line], intraState: true);
    expect(_cell(html, 'same-taxable'), rupees(doc.subtotal.inRupees));
    expect(_cell(html, 'same-cgst'), rupees(doc.cgst.inRupees));
    expect(_cell(html, 'same-sgst'), rupees(doc.sgst.inRupees));
    expect(doc.roundOff, Paise.zero);
    expect(_cell(html, 'same-total'), rupees(doc.payable.inRupees));
  });

  test('other state: 2 almirahs at ₹12,500, 18% GST, IGST', () {
    final line = LineMoney.of(quantity: 2, rate: 12500, gstRate: 18);
    final doc = DocumentMoney([line], intraState: false);
    expect(_cell(html, 'other-taxable'), rupees(doc.subtotal.inRupees));
    expect(_cell(html, 'other-igst'), rupees(doc.igst.inRupees));
    expect(doc.roundOff, Paise.zero);
    expect(_cell(html, 'other-total'), rupees(doc.payable.inRupees));
    expect(_cell(html, 'other-words'), '"${amountInWords(doc.payable.inRupees)}"');
  });
}
