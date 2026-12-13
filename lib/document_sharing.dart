import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import 'platform/local_files.dart';

/// Words skipped before the customer's name in a file name (C4).
const _nameTitles = {'ms', 'the', 'sri', 'shri', 'mr', 'mrs', 'dr'};

/// The PDF file name (change request 13 Dec 2026, C4):
/// `Technosphere_INV-2026-27-03.pdf`. The customer part is the first word
/// of the name after M/s, The, Sri, Shri, Mr, Mrs, Ms or Dr, letters and
/// digits only, at most 20 characters; without one it is the kind
/// (`Invoice_INV-2026-27-03.pdf`). "/" in the number becomes "-", and the
/// name can never be read as a folder path.
String documentPdfFilename(String kind, String number, {String customer = ''}) {
  final label = kind.isEmpty
      ? 'Document'
      : '${kind[0].toUpperCase()}${kind.substring(1).toLowerCase()}';
  var first = '';
  for (final word in customer.trim().split(RegExp(r'\s+'))) {
    final clean = word.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (clean.isEmpty || _nameTitles.contains(clean.toLowerCase())) continue;
    first = clean.length > 20 ? clean.substring(0, 20) : clean;
    break;
  }
  final safeNumber = number
      .replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final parts = [
    first.isEmpty ? label : first,
    if (safeNumber.isNotEmpty) safeNumber else if (first.isNotEmpty) label,
  ];
  return '${parts.join('_')}.pdf';
}

Future<void> sharePdfAttachment({
  required Uint8List bytes,
  required String number,
  required String subject,
  required String body,
  String kind = 'invoice',
  String customer = '',
  String target = 'share',
  String recipient = '',
  bool? android,
}) async {
  final filename = documentPdfFilename(kind, number, customer: customer);
  if (android ?? isAndroidDevice) {
    await const MethodChannel('simplek/document_share').invokeMethod('share', {
      'bytes': bytes,
      'filename': filename,
      'target': target,
      'recipient': recipient,
      'subject': subject,
      'body': body,
    });
  } else {
    final shared = await Printing.sharePdf(
      bytes: bytes,
      filename: filename,
      subject: subject,
      body: body,
    );
    if (!shared) throw StateError('No PDF sharing application is available.');
  }
}
