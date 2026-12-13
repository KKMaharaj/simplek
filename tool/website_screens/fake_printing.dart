// ignore_for_file: invalid_use_of_visible_for_testing_member
// The PDF preview in the pictures: the app's real PDF, drawn by pdfium
// through tool/website_screens/pdf_pages.py (the print plugin doesn't exist
// in flutter test).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show Rect;
import 'package:pdf/pdf.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:printing/printing.dart';
// ignore: implementation_imports
import 'package:printing/src/interface.dart';

class FakePrinting extends PrintingPlatform with MockPlatformInterfaceMixin {
  FakePrinting(this.dir, this.python);

  final String dir;
  final String python;

  /// The last PDF the app made, for invoice-page-1 and the sample PDF.
  Uint8List? lastPdf;

  @override
  Future<PrintingInfo> info() async =>
      const PrintingInfo(canRaster: true, canPrint: true, canShare: true);

  @override
  Stream<PdfRaster> raster(
    Uint8List document,
    List<int>? pages,
    double dpi,
  ) async* {
    lastPdf = document;
    final pdf = File('$dir/preview.pdf')..writeAsBytesSync(document);
    final result = await Process.run(python, [
      'tool/website_screens/pdf_pages.py',
      pdf.path,
      '$dpi',
      '$dir/preview',
    ]);
    if (result.exitCode != 0) throw StateError('${result.stderr}');
    final sizes = (result.stdout as String).trim().split('\n');
    for (final (n, size) in sizes.indexed) {
      if (pages != null && !pages.contains(n)) continue;
      final [width, height] = size.trim().split(' ').map(int.parse).toList();
      yield PdfRaster(
        width,
        height,
        File('$dir/preview-$n.rgba').readAsBytesSync(),
      );
    }
  }

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async => true;

  @override
  Future<List<Printer>> listPrinters() async => const [];

  @override
  Future<Printer?> pickPrinter(Rect bounds) async => null;

  @override
  Future<bool> sharePdf(
    Uint8List bytes,
    String filename,
    Rect bounds,
    String? subject,
    String? body,
    List<String>? emails,
  ) async => true;

  @override
  Future<Uint8List> convertHtml(
    String html,
    String? baseUrl,
    PdfPageFormat format,
  ) async => Uint8List(0);
}
