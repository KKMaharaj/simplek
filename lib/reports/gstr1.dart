/// Round 2, R15 (21 Dec 2026): GSTR-1 for one month or one quarter, as a
/// table, as checks with Fix links, and as a JSON file for GST portal →
/// Returns → GSTR-1 → Prepare Offline → Upload. Pure Dart, tested in
/// test/round2_gstr1_test.dart.
///
/// Sources (read 21 Dec 2026; the JSON is labelled beta until the owner's
/// accountant has uploaded a real month):
/// * The JSON keys and their shapes: GST Developer Portal, Returns API
///   "GSTR1 - Save GSTR1 data", version 4.1 (published 4 Feb 2025),
///   request_payload.json: gstin, fp (MMYYYY), b2b[ctin, inv[inum, idt
///   (dd-mm-yyyy), val, pos (2-digit state code), rchrg, inv_typ, itms[num,
///   itm_det[rt, txval, iamt | camt + samt, csamt]]]], b2cl[pos, inv[...]],
///   b2cs[sply_ty, rt, typ, pos, txval, iamt | camt + samt, csamt],
///   nil.inv[sply_ty, expt_amt, nil_amt, ngsup_amt], hsn.hsn_b2b and
///   hsn.hsn_b2c [num, hsn_sc, desc, uqc, qty, rt, txval, iamt, camt, samt,
///   csamt], doc_issue.doc_det[doc_num, docs[num, from, to, totnum, cancel,
///   net_issue]].
/// * Its error list: CGST and SGST only within the state, IGST only between
///   states; one line per HSN + UQC + rate; HSN length by AATO; IFF takes
///   only the B2B tables.
/// * The GSTR-1 user manual (tutorial.gst.gov.in): Table 5 (B2CL) is an
///   inter-state sale to an unregistered buyer above Rs 1 lakh from the
///   August 2024 period (Rs 2.5 lakh before); the rest go to Table 7
///   (B2CS). HSN needs at least 6 digits above Rs 5 crore AATO, 4 up to it.
///   Table 13 (documents issued) is required when there are sales.
/// * The GST Offline Tool's current version is V3.2.4 (gst.gov.in/download
///   /returns), written into the file's "version".
library;

import '../form_fields.dart' show isValidGstin;
import '../money.dart';
import 'report_builders.dart';

/// The Offline Tool version the file says it comes from.
const offlineToolVersion = 'GST3.2.4';

/// A return period: one month, or a quarter (QRMP).
class Gstr1Period {
  Gstr1Period.month(int year, int month)
    : from = DateTime(year, month),
      to = DateTime(year, month + 1, 0),
      quarterly = false;

  /// [quarter] 1 is April to June of [fyStart]; 4 is January to March of
  /// the next year.
  Gstr1Period.quarter(int fyStart, int quarter)
    : from = DateTime(
        quarter == 4 ? fyStart + 1 : fyStart,
        quarter == 4 ? 1 : 1 + quarter * 3,
      ),
      to = DateTime(
        quarter == 4 ? fyStart + 1 : fyStart,
        (quarter == 4 ? 1 : 1 + quarter * 3) + 3,
        0,
      ),
      quarterly = true;

  final DateTime from;
  final DateTime to;
  final bool quarterly;

  /// "MMYYYY" of the period's last month, as the portal names it.
  String get fp =>
      '${to.month.toString().padLeft(2, '0')}${to.year.toString().padLeft(4, '0')}';

  /// IFF is for the first two months of a quarter.
  bool get iffAllowed => !quarterly && to.month % 3 != 0;

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String get label => quarterly
      ? '${_months[from.month - 1].substring(0, 3)}–'
            '${_months[to.month - 1].substring(0, 3)} ${to.year}'
      : '${_months[from.month - 1]} ${from.year}';

  /// B2CL above this invoice value (rupees): Rs 1 lakh from the August 2024
  /// period, Rs 2.5 lakh before.
  int get b2clLimit => from.isBefore(DateTime(2024, 8)) ? 250000 : 100000;

  bool contains(String day) {
    final d = DateTime.tryParse(day);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }
}

class Gstr1Options {
  const Gstr1Options({
    required this.gstin,
    required this.businessState,
    this.nonGstAsExempt = false,
    this.above5Crore = false,
    this.b2bSentInIff = false,
  });
  final String gstin;
  final String businessState;

  /// "Treat non-GST items as exempt": 0% lines go to exempt instead of
  /// non-GST supplies.
  final bool nonGstAsExempt;

  /// Last year's turnover above Rs 5 crore: HSN needs 6 digits.
  final bool above5Crore;

  /// A quarter whose first two months' B2B invoices went in IFF: those are
  /// left out of the quarter's B2B table.
  final bool b2bSentInIff;
}

enum Gstr1Section { b2b, b2cl, b2cs, nil }

/// One table line: an invoice at one GST rate.
class Gstr1Line {
  Gstr1Line({
    required this.invoice,
    required this.section,
    required this.rate,
    required this.taxable,
    required this.igst,
    required this.cgst,
    required this.sgst,
    required this.posCode,
  });
  final ReportRecord invoice;
  final Gstr1Section section;
  final num rate;
  Paise taxable;
  Paise igst;
  Paise cgst;
  Paise sgst;
  final String posCode;

  String get id => '${invoice['id']}';
  String get gstin => '${invoice['customer_gstin'] ?? ''}'.trim().toUpperCase();
  String get number => '${invoice['invoice_number'] ?? ''}';
  String get customer => '${invoice['customer_name'] ?? ''}'.trim();
  String get date => '${invoice['invoice_date'] ?? ''}'.substring(0, 10);
  Paise get value => Paise.parse(invoice['total_amount']);
}

/// A problem to fix before downloading.
class Gstr1Issue {
  const Gstr1Issue(
    this.message, {
    this.invoiceId,
    this.productId,
    this.business = false,
  });
  final String message;
  final String? invoiceId;
  final String? productId;

  /// Fixed in Business settings.
  final bool business;
}

String _day(Object? value) {
  final text = '${value ?? ''}';
  return text.length >= 10 ? text.substring(0, 10) : text;
}

num _rate(ReportRecord item) =>
    num.tryParse('${item['gst_rate'] ?? item['gst_percent'] ?? 0}') ?? 0;

List<ReportRecord> _items(ReportRecord invoice) => [
  for (final item in (invoice['items'] as List? ?? const []))
    Map<String, dynamic>.from(item as Map),
];

double _rs(Paise amount) => amount.value / 100;

/// "dd-mm-yyyy".
String portalDate(String day) =>
    '${day.substring(8, 10)}-${day.substring(5, 7)}-${day.substring(0, 4)}';

class Gstr1 {
  Gstr1(this.data, this.period, this.options) {
    _build();
  }

  final ReportData data;
  final Gstr1Period period;
  final Gstr1Options options;

  /// The tax invoices in the period, newest first.
  final invoices = <ReportRecord>[];
  final lines = <Gstr1Line>[];
  final issues = <Gstr1Issue>[];

  String get _home => gstStateCode(options.businessState) ?? '';

  bool interState(ReportRecord invoice) {
    if (Paise.parse(invoice['igst_amount']).value > 0) return true;
    if (Paise.parse(invoice['cgst_amount']).value > 0) return false;
    final pos = gstStateCode('${invoice['place_of_supply'] ?? ''}');
    return pos != null && _home.isNotEmpty && pos != _home;
  }

  String posOf(ReportRecord invoice) =>
      gstStateCode('${invoice['place_of_supply'] ?? ''}') ?? _home;

  Gstr1Section sectionOf(ReportRecord invoice) {
    if ('${invoice['customer_gstin'] ?? ''}'.trim().isNotEmpty) {
      return Gstr1Section.b2b;
    }
    final value = Paise.parse(invoice['total_amount']);
    return interState(invoice) && value.value > period.b2clLimit * 100
        ? Gstr1Section.b2cl
        : Gstr1Section.b2cs;
  }

  void _build() {
    invoices.addAll(
      taxInvoices(
        data,
        ReportQuery(from: period.from, to: period.to, today: period.to),
      )..sort(
        (a, b) => _day(b['invoice_date']).compareTo(_day(a['invoice_date'])),
      ),
    );
    for (final invoice in invoices) {
      final section = sectionOf(invoice);
      final byRate = <num, Gstr1Line>{};
      for (final item in _items(invoice)) {
        final rate = _rate(item);
        final money = itemTax(item, invoice);
        final line = byRate.putIfAbsent(
          rate,
          () => Gstr1Line(
            invoice: invoice,
            section: rate == 0 ? Gstr1Section.nil : section,
            rate: rate,
            taxable: Paise.zero,
            igst: Paise.zero,
            cgst: Paise.zero,
            sgst: Paise.zero,
            posCode: posOf(invoice),
          ),
        );
        line
          ..taxable = line.taxable + money.taxable
          ..igst = line.igst + money.igst
          ..cgst = line.cgst + money.cgst
          ..sgst = line.sgst + money.sgst;
      }
      final rates = byRate.keys.toList()..sort();
      lines.addAll([for (final rate in rates) byRate[rate]!]);
    }
    _check();
  }

  void _check() {
    if (!isValidGstin(options.gstin)) {
      issues.add(
        const Gstr1Issue(
          'Your GSTIN is missing or not valid. Add it in Business settings.',
          business: true,
        ),
      );
    }
    final customersWithGstin = {
      for (final customer in data.customers)
        if ('${customer['gstin'] ?? ''}'.trim().isNotEmpty)
          '${customer['name'] ?? ''}'.trim().toLowerCase(),
    };
    final digits = options.above5Crore ? 6 : 4;
    final productsSeen = <String>{};
    for (final invoice in invoices) {
      final id = '${invoice['id']}';
      final number = '${invoice['invoice_number'] ?? ''}';
      final gstin = '${invoice['customer_gstin'] ?? ''}'.trim();
      if (gstin.isNotEmpty && !isValidGstin(gstin)) {
        issues.add(
          Gstr1Issue(
            '$number: the customer GSTIN $gstin is not valid.',
            invoiceId: id,
          ),
        );
      } else if (gstin.isEmpty &&
          customersWithGstin.contains(
            '${invoice['customer_name'] ?? ''}'.trim().toLowerCase(),
          )) {
        issues.add(
          Gstr1Issue(
            '$number: the customer has a GSTIN, but the invoice has none, so it '
            'counts as a sale to an unregistered buyer (B2C).',
            invoiceId: id,
          ),
        );
      }
      final posName = '${invoice['place_of_supply'] ?? ''}'.trim();
      final pos = gstStateCode(posName);
      if (pos == null) {
        issues.add(
          Gstr1Issue(
            posName.isEmpty
                ? '$number: no place of supply.'
                : '$number: the place of supply "$posName" is not a state.',
            invoiceId: id,
          ),
        );
      } else if (_home.isNotEmpty) {
        final igst = Paise.parse(invoice['igst_amount']).value > 0;
        final local = Paise.parse(invoice['cgst_amount']).value > 0;
        if (igst && pos == _home) {
          issues.add(
            Gstr1Issue(
              '$number: IGST is charged, but the place of supply is your own state.',
              invoiceId: id,
            ),
          );
        } else if (local && pos != _home) {
          issues.add(
            Gstr1Issue(
              '$number: CGST and SGST are charged, but the place of supply is '
              'another state (IGST is due).',
              invoiceId: id,
            ),
          );
        }
        if (gstin.length >= 2 &&
            isValidGstin(gstin) &&
            gstin.substring(0, 2) != pos) {
          issues.add(
            Gstr1Issue(
              '$number: the place of supply is not the state of the customer\'s GSTIN.',
              invoiceId: id,
            ),
          );
        }
      }
      for (final item in _items(invoice)) {
        final product = data.productOf(item);
        final name =
            '${item['item_name'] ?? item['product_name'] ?? 'An item'}';
        final key = product == null ? '$id|$name' : '${product['id']}';
        if (!productsSeen.add(key)) continue;
        final hsn = '${product?['hsn_sac_code'] ?? ''}'.replaceAll(
          RegExp(r'\s'),
          '',
        );
        if (hsn.isEmpty) {
          issues.add(
            Gstr1Issue(
              product == null
                  ? '$number: "$name" was typed in, so it has no HSN/SAC.'
                  : '"$name" has no HSN/SAC code.',
              invoiceId: product == null ? id : null,
              productId: product == null ? null : '${product['id']}',
            ),
          );
        } else if (hsn.length < digits) {
          issues.add(
            Gstr1Issue(
              '"$name": HSN/SAC $hsn has ${hsn.length} digits; at least $digits '
              'are needed for your turnover.',
              productId: product == null ? null : '${product['id']}',
              invoiceId: product == null ? id : null,
            ),
          );
        }
      }
    }
    // Invoices in the wrong period: dated in the future, or drafts left in
    // the period (not in the return until saved as invoices).
    final today = DateTime.now();
    for (final invoice in data.invoices) {
      if (invoice['deleted_at'] != null ||
          !period.contains(_day(invoice['invoice_date']))) {
        continue;
      }
      final date = DateTime.parse(_day(invoice['invoice_date']));
      final number = '${invoice['invoice_number'] ?? ''}'.trim();
      if (invoice['status'] == 'draft') {
        issues.add(
          Gstr1Issue(
            'A draft for ${invoice['customer_name'] ?? 'a customer'} is dated in '
            'this period. It is not in the return until you save it as an invoice.',
            invoiceId: '${invoice['id']}',
          ),
        );
      } else if (date.isAfter(DateTime(today.year, today.month, today.day))) {
        issues.add(
          Gstr1Issue(
            '$number is dated in the future.',
            invoiceId: '${invoice['id']}',
          ),
        );
      }
    }
  }

  // ------------------------------------------------------------ JSON

  Map<String, dynamic> _tax(Paise igst, Paise cgst, Paise sgst, bool inter) =>
      inter ? {'iamt': _rs(igst)} : {'camt': _rs(cgst), 'samt': _rs(sgst)};

  /// B2B invoices that go in the file (a quarter after IFF leaves out the
  /// first two months).
  bool _b2bInFile(Gstr1Line line) =>
      !(period.quarterly &&
          options.b2bSentInIff &&
          DateTime.parse(line.date).month != period.to.month);

  /// The GSTR-1 file, or with [iff] the IFF file (B2B only).
  Map<String, dynamic> json({bool iff = false}) {
    final taxed = [
      for (final line in lines)
        if (line.section != Gstr1Section.nil) line,
    ];
    final file = <String, dynamic>{
      'gstin': options.gstin.trim().toUpperCase(),
      'fp': period.fp,
      'version': offlineToolVersion,
      'hash': 'hash',
    };

    // Table 4: B2B, by customer GSTIN, each invoice with its rates.
    final b2b = <String, Map<String, Map<String, dynamic>>>{};
    for (final line in taxed.where(
      (l) => l.section == Gstr1Section.b2b && _b2bInFile(l),
    )) {
      final invoice = b2b
          .putIfAbsent(line.gstin, () => {})
          .putIfAbsent(
            line.id,
            () => {
              'inum': line.number,
              'idt': portalDate(line.date),
              'val': _rs(line.value),
              'pos': line.posCode,
              'rchrg': 'N',
              'inv_typ': 'R',
              'itms': <Map<String, dynamic>>[],
            },
          );
      final items = invoice['itms'] as List;
      items.add({
        'num': items.length + 1,
        'itm_det': {
          'txval': _rs(line.taxable),
          'rt': line.rate,
          ..._tax(line.igst, line.cgst, line.sgst, interState(line.invoice)),
          'csamt': 0,
        },
      });
    }
    if (b2b.isNotEmpty) {
      file['b2b'] = [
        for (final MapEntry(key: ctin, value: invoices) in b2b.entries)
          {'ctin': ctin, 'inv': invoices.values.toList()},
      ];
    }
    if (iff) return file;

    // Table 5: B2CL, by place of supply.
    final b2cl = <String, Map<String, Map<String, dynamic>>>{};
    for (final line in taxed.where((l) => l.section == Gstr1Section.b2cl)) {
      final invoice = b2cl
          .putIfAbsent(line.posCode, () => {})
          .putIfAbsent(
            line.id,
            () => {
              'inum': line.number,
              'idt': portalDate(line.date),
              'val': _rs(line.value),
              'itms': <Map<String, dynamic>>[],
            },
          );
      final items = invoice['itms'] as List;
      items.add({
        'num': items.length + 1,
        'itm_det': {
          'txval': _rs(line.taxable),
          'rt': line.rate,
          'iamt': _rs(line.igst),
          'csamt': 0,
        },
      });
    }
    if (b2cl.isNotEmpty) {
      file['b2cl'] = [
        for (final MapEntry(key: pos, value: invoices) in b2cl.entries)
          {'pos': pos, 'inv': invoices.values.toList()},
      ];
    }

    // Table 7: B2CS, one line per supply type, place of supply and rate.
    final b2cs = <String, Gstr1Line>{};
    final b2csInter = <String, bool>{};
    for (final line in taxed.where((l) => l.section == Gstr1Section.b2cs)) {
      final inter = interState(line.invoice);
      final key = '$inter|${line.posCode}|${line.rate}';
      b2csInter[key] = inter;
      final sum = b2cs[key];
      if (sum == null) {
        b2cs[key] = Gstr1Line(
          invoice: line.invoice,
          section: line.section,
          rate: line.rate,
          taxable: line.taxable,
          igst: line.igst,
          cgst: line.cgst,
          sgst: line.sgst,
          posCode: line.posCode,
        );
      } else {
        sum
          ..taxable = sum.taxable + line.taxable
          ..igst = sum.igst + line.igst
          ..cgst = sum.cgst + line.cgst
          ..sgst = sum.sgst + line.sgst;
      }
    }
    if (b2cs.isNotEmpty) {
      file['b2cs'] = [
        for (final MapEntry(:key, value: sum) in b2cs.entries)
          {
            'sply_ty': b2csInter[key]! ? 'INTER' : 'INTRA',
            'rt': sum.rate,
            'typ': 'OE',
            'pos': sum.posCode,
            'txval': _rs(sum.taxable),
            ..._tax(sum.igst, sum.cgst, sum.sgst, b2csInter[key]!),
            'csamt': 0,
          },
      ];
    }

    // Table 8: 0% lines, as exempt or as non-GST supplies.
    final nil = <String, Paise>{};
    for (final line in lines.where((l) => l.section == Gstr1Section.nil)) {
      final type =
          '${interState(line.invoice) ? 'INTR' : 'INTRA'}${line.gstin.isEmpty ? 'B2C' : 'B2B'}';
      nil[type] = (nil[type] ?? Paise.zero) + line.taxable;
    }
    if (nil.isNotEmpty) {
      file['nil'] = {
        'inv': [
          for (final type in ['INTRB2B', 'INTRAB2B', 'INTRB2C', 'INTRAB2C'])
            if (nil[type] != null)
              {
                'sply_ty': type,
                'expt_amt': options.nonGstAsExempt ? _rs(nil[type]!) : 0,
                'nil_amt': 0,
                'ngsup_amt': options.nonGstAsExempt ? 0 : _rs(nil[type]!),
              },
        ],
      };
    }

    // Table 12: HSN summary, B2B and B2C apart.
    final hsn = hsnLines();
    if (hsn.values.any((list) => list.isNotEmpty)) {
      file['hsn'] = {
        for (final MapEntry(:key, :value) in hsn.entries)
          if (value.isNotEmpty) key: value,
      };
    }

    // Table 13: documents issued, one line per series.
    final docs = documentLines();
    if (docs.isNotEmpty) {
      file['doc_issue'] = {
        'doc_det': [
          {
            'doc_num': 1,
            'docs': [
              for (final (index, doc) in docs.indexed)
                {
                  'num': index + 1,
                  'from': doc.from,
                  'to': doc.to,
                  'totnum': doc.total,
                  'cancel': doc.cancelled,
                  'net_issue': doc.total - doc.cancelled,
                },
            ],
          },
        ],
      };
    }
    return file;
  }

  /// Table 12 lines: hsn_b2b and hsn_b2c, one per HSN + UQC + rate.
  Map<String, List<Map<String, dynamic>>> hsnLines() {
    final out = <String, Map<String, Map<String, dynamic>>>{
      'hsn_b2b': {},
      'hsn_b2c': {},
    };
    for (final invoice in invoices) {
      final tab = '${invoice['customer_gstin'] ?? ''}'.trim().isEmpty
          ? 'hsn_b2c'
          : 'hsn_b2b';
      for (final item in _items(invoice)) {
        final product = data.productOf(item);
        final code = '${product?['hsn_sac_code'] ?? ''}'.replaceAll(
          RegExp(r'\s'),
          '',
        );
        final service =
            code.startsWith('99') || product?['product_type'] == 'service';
        final uqc = service
            ? 'NA'
            : '${item['uqc_code'] ?? product?['uqc_code'] ?? 'OTH'}'
                  .trim()
                  .toUpperCase();
        final rate = _rate(item);
        final key = '$code|$uqc|$rate';
        final money = itemTax(item, invoice);
        final description =
            '${product?['hsn_sac_description'] ?? item['item_name'] ?? product?['name'] ?? ''}'
                .trim();
        final line = out[tab]!.putIfAbsent(
          key,
          () => {
            'hsn_sc': code,
            'desc': description.length > 30
                ? description.substring(0, 30)
                : description,
            'uqc': uqc,
            'qty': 0.0,
            'rt': rate,
            'txval': 0,
            'iamt': 0,
            'camt': 0,
            'samt': 0,
            'csamt': 0,
            '_tx': Paise.zero,
            '_i': Paise.zero,
            '_c': Paise.zero,
            '_s': Paise.zero,
          },
        );
        if (!service) {
          line['qty'] =
              (line['qty'] as double) +
              (num.tryParse('${item['quantity']}') ?? 0);
        }
        line['_tx'] = (line['_tx'] as Paise) + money.taxable;
        line['_i'] = (line['_i'] as Paise) + money.igst;
        line['_c'] = (line['_c'] as Paise) + money.cgst;
        line['_s'] = (line['_s'] as Paise) + money.sgst;
      }
    }
    return {
      for (final MapEntry(key: tab, value: lines) in out.entries)
        tab: [
          for (final (index, line) in lines.values.indexed)
            {
              'num': index + 1,
              'hsn_sc': line['hsn_sc'],
              'desc': line['desc'],
              'uqc': line['uqc'],
              'qty': double.parse((line['qty'] as double).toStringAsFixed(3)),
              'rt': line['rt'],
              'txval': _rs(line['_tx'] as Paise),
              'iamt': _rs(line['_i'] as Paise),
              'camt': _rs(line['_c'] as Paise),
              'samt': _rs(line['_s'] as Paise),
              'csamt': 0,
            },
        ],
    };
  }

  /// Table 13: each series with its first and last number, the count and
  /// the cancelled or deleted ones. The rule of "Documents issued".
  List<({String from, String to, int total, int cancelled})> documentLines() {
    final table = documentsIssued(
      data,
      ReportQuery(from: period.from, to: period.to, today: period.to),
    );
    return [
      for (final row in table.rows)
        (
          from: '${row.cells[1]}',
          to: '${row.cells[2]}',
          total: row.cells[3] as int,
          cancelled: row.cells[4] as int,
        ),
    ];
  }

  // ---------------------------------------------------------- the table

  static const sectionNames = {
    Gstr1Section.b2b: 'B2B',
    Gstr1Section.b2cl: 'B2C Large',
    Gstr1Section.b2cs: 'B2C Small',
    Gstr1Section.nil: 'Nil / exempt',
  };

  /// The Sale tab: one row per invoice and rate, with totals.
  ReportTable table({String search = ''}) {
    final rows = <ReportRow>[
      for (final line in lines)
        ReportRow([
          line.gstin.isEmpty ? 'Unregistered' : line.gstin,
          line.customer,
          line.number,
          DateTime.parse(line.date),
          line.value,
          line.rate,
          line.taxable,
          line.igst,
          line.cgst,
          line.sgst,
          Paise.zero,
          stateWithCode('${line.invoice['place_of_supply'] ?? ''}'),
          sectionNames[line.section],
        ], invoiceId: line.id),
    ];
    final term = search.trim().toLowerCase();
    final shown = term.isEmpty
        ? rows
        : [
            for (final row in rows)
              if (row.cells.any(
                (c) => '${c ?? ''}'.toLowerCase().contains(term),
              ))
                row,
          ];
    Paise column(int i) => Paise.sum(shown.map((r) => r.cells[i] as Paise));
    // Each invoice's value once, however many rates it has.
    final values = <String, Paise>{
      for (final row in shown) row.invoiceId!: row.cells[4] as Paise,
    };
    return ReportTable(
      title: 'GSTR-1 ${period.label}',
      columns: const [
        ReportColumn('GSTIN'),
        ReportColumn('Customer'),
        ReportColumn('Invoice'),
        ReportColumn('Date', ColumnKind.date),
        ReportColumn('Invoice value', ColumnKind.money),
        ReportColumn('Rate', ColumnKind.percent),
        ReportColumn('Taxable value', ColumnKind.money),
        ReportColumn('IGST', ColumnKind.money),
        ReportColumn('CGST', ColumnKind.money),
        ReportColumn('SGST', ColumnKind.money),
        ReportColumn('Cess', ColumnKind.money),
        ReportColumn('Place of supply'),
        ReportColumn('Table'),
      ],
      rows: shown,
      totals: [
        'Total',
        '${values.length} invoice${values.length == 1 ? '' : 's'}',
        '',
        null,
        Paise.sum(values.values),
        null,
        column(6),
        column(7),
        column(8),
        column(9),
        column(10),
        '',
        '',
      ],
      tiles: [
        ('Invoices', '${values.length}'),
        ('Taxable value', rupees(column(6).inRupees)),
        ('Tax', rupees((column(7) + column(8) + column(9)).inRupees)),
      ],
      empty: 'No tax invoices in ${period.label}.',
    );
  }
}
