import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';

/// An invoice colour theme (change request 13 Dec 2026, C9). The paper is
/// always white, so logos, signatures and QR codes look clean. Each theme
/// has three colours:
/// - [main]: business name, borders, table header and the "Total payable"
///   bar (white text on it);
/// - [accent]: the "TAX INVOICE" / "INVOICE" title and the invoice number;
/// - [tint]: every other item row and the amount-in-words box.
///
/// White on [main] and [accent] on white reach a contrast of at least 4.5:1
/// (checked in test/c9_invoice_themes_test.dart). Five accents from the
/// owner's sheet were darkened slightly to get there: orange E8590C →
/// C94C0A, sky 0284C7 → 027CBB, gold B7791F → A16A1B, coral E4572E →
/// CB4D29 and saffron D97706 → B26205.
class InvoicePalette {
  const InvoicePalette(
    this.id,
    this.label,
    this.main,
    this.accent,
    this.tint, {
    this.tag,
  });
  final String id;
  final String label;

  /// A small tag under the name on the colour picker (R9).
  final String? tag;
  final int main;
  final int accent;
  final int tint;

  /// The paper: always white.
  static const paper = 0xFFFFFFFF;

  Color get paperColor => const Color(paper);
  Color get mainColor => Color(main);
  Color get accentColor => Color(accent);
  Color get tintColor => Color(tint);

  /// The main colour (the name older code used).
  Color get inkColor => mainColor;
  PdfColor get pdfPaper => PdfColor.fromInt(paper);
  PdfColor get pdfInk => PdfColor.fromInt(main);
  PdfColor get pdfAccent => PdfColor.fromInt(accent);
  PdfColor get pdfTint => PdfColor.fromInt(tint);

  static const options = [
    InvoicePalette(
      'navy-orange',
      'Simplek Navy & Orange',
      0xFF0B1A33,
      0xFFC94C0A,
      0xFFFFF1E8,
    ),
    InvoicePalette(
      'royal-sky',
      'Royal Blue & Sky',
      0xFF1E3A8A,
      0xFF027CBB,
      0xFFEFF6FF,
    ),
    InvoicePalette(
      'maroon-gold',
      'Maroon & Gold',
      0xFF7F1D1D,
      0xFFA16A1B,
      0xFFFBF3E4,
    ),
    InvoicePalette(
      'forest-lime',
      'Forest Green & Lime',
      0xFF14532D,
      0xFF4D7C0F,
      0xFFF0FDF4,
    ),
    InvoicePalette(
      'teal-coral',
      'Teal & Coral',
      0xFF115E59,
      0xFFCB4D29,
      0xFFECFDF8,
    ),
    InvoicePalette(
      'purple-rose',
      'Purple & Rose',
      0xFF4C1D95,
      0xFFBE185D,
      0xFFF5F3FF,
    ),
    InvoicePalette(
      'charcoal-red',
      'Charcoal & Red',
      0xFF1F2937,
      0xFFDC2626,
      0xFFF3F4F6,
    ),
    InvoicePalette(
      'brown-saffron',
      'Brown & Saffron',
      0xFF5C3317,
      0xFFB26205,
      0xFFFFF8EB,
    ),
    InvoicePalette(
      'indigo-teal',
      'Indigo & Teal',
      0xFF312E81,
      0xFF0F766E,
      0xFFEEF2FF,
    ),
    InvoicePalette(
      'black-grey',
      'Black & Grey',
      0xFF111111,
      0xFF4B5563,
      0xFFF2F2F2,
      tag: 'Best for printing',
    ),
  ];

  /// The themes before 13 Dec 2026, and the new theme each one becomes.
  /// The tinted papers (cream, light yellow) move to Royal Blue & Sky, as the
  /// owner asked; the white ones to the theme with the same main colour.
  static const legacy = {
    'cream-blue': 'royal-sky',
    'yellow-blue': 'royal-sky',
    'white-blue': 'royal-sky',
    'white-green': 'forest-lime',
    'white-red': 'maroon-gold',
  };

  /// Royal Blue & Sky when nothing is chosen: the old default (white & blue)
  /// had the same main colour, so unchanged invoices keep their look.
  static const fallback = 'royal-sky';

  static InvoicePalette resolve(String? id) {
    final wanted = legacy[id] ?? id ?? fallback;
    return options.firstWhere(
      (option) => option.id == wanted,
      orElse: () => options.firstWhere((option) => option.id == fallback),
    );
  }
}
