// Round 2, R15: the GSTR-1 table, checks and JSON (lib/reports/gstr1.dart)
// on a Karnataka business in January 2095: a B2B sale within the state, a
// large and a small inter-state sale to unregistered buyers, a 0% line, a
// cancelled and a deleted invoice, and items with good, short and missing
// HSN codes.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/reports/gstr1.dart';
import 'package:simplek/reports/report_builders.dart';

const home = '29AABCU9603R1ZM'; // a valid Karnataka GSTIN
const buyer = '27AAPFU0939F1ZV'; // a valid Maharashtra GSTIN

Map<String, dynamic> item(
  String product,
  num taxable, {
  num rate = 18,
  bool igst = false,
  num quantity = 1,
  String uqc = 'NOS',
}) {
  final tax = taxable * rate / 100;
  return {
    'product_id': product,
    'item_name': 'Item $product',
    'quantity': quantity,
    'uqc_code': uqc,
    'gst_rate': rate,
    'taxable_amount': taxable,
    'tax_amount': tax,
    'igst_amount': igst ? tax : 0,
    'cgst_amount': igst ? 0 : tax / 2,
    'sgst_amount': igst ? 0 : tax / 2,
    'total_amount': taxable + tax,
  };
}

Map<String, dynamic> invoice(
  String id,
  String number,
  String date,
  List<Map<String, dynamic>> items, {
  String gstin = '',
  String pos = 'Karnataka',
  String status = 'sent',
  String? deleted,
  String customer = 'A customer',
}) {
  num sum(String key) => items.fold<num>(0, (n, i) => n + (i[key] as num));
  return {
    'id': id,
    'invoice_number': number,
    'invoice_date': date,
    'customer_name': customer,
    'customer_gstin': gstin,
    'status': status,
    'deleted_at': deleted,
    'is_tax_invoice': true,
    'place_of_supply': pos,
    'subtotal': sum('taxable_amount'),
    'tax_amount': sum('tax_amount'),
    'igst_amount': sum('igst_amount'),
    'cgst_amount': sum('cgst_amount'),
    'sgst_amount': sum('sgst_amount'),
    'total_amount': sum('total_amount'),
    'items': items,
  };
}

final data = ReportData(
  invoices: [
    // B2B to a Maharashtra GSTIN, but charged as within the state: a check.
    invoice(
      'a',
      'INV/1',
      '2095-01-05',
      [item('p1', 1000), item('p2', 500, rate: 5)],
      gstin: buyer,
      pos: 'Maharashtra',
      customer: 'Pune Traders',
    ),
    // B2C large: inter-state, above Rs 1 lakh.
    invoice('b', 'INV/2', '2095-01-10', [
      item('p1', 100000, igst: true),
    ], pos: 'Goa'),
    // B2C small: inter-state below Rs 1 lakh, and within the state.
    invoice('c', 'INV/3', '2095-01-11', [
      item('p1', 1000, igst: true),
    ], pos: 'Goa'),
    invoice('d', 'INV/4', '2095-01-12', [
      item('p1', 2000),
      item('p3', 300, rate: 0),
    ]),
    invoice('e', 'INV/5', '2095-01-13', [item('p1', 10)], status: 'cancelled'),
    invoice('f', 'INV/6', '2095-01-14', [
      item('p1', 10),
    ], deleted: '2095-01-15'),
    // Next month: not in January.
    invoice('g', 'INV/7', '2095-02-01', [item('p1', 999)]),
    // A draft in the period: a check.
    invoice('h', '', '2095-01-20', [item('p1', 50)], status: 'draft'),
  ],
  payments: const [],
  quotations: const [],
  customers: [
    {'name': 'A customer', 'gstin': ''},
  ],
  products: [
    {
      'id': 'p1',
      'name': 'Idli batter',
      'hsn_sac_code': '1106',
      'uqc_code': 'KGS',
    },
    {
      'id': 'p2',
      'name': 'Catering',
      'hsn_sac_code': '996334',
      'product_type': 'service',
    },
    {'id': 'p3', 'name': 'Fresh leaves', 'hsn_sac_code': ''},
  ],
);

Gstr1 january({bool exempt = false, bool big = false}) => Gstr1(
  data,
  Gstr1Period.month(2095, 1),
  Gstr1Options(
    gstin: home,
    businessState: 'Karnataka',
    nonGstAsExempt: exempt,
    above5Crore: big,
  ),
);

void main() {
  test('periods: month, quarter, IFF months and the B2CL limit', () {
    expect(Gstr1Period.month(2095, 1).fp, '012095');
    final q4 = Gstr1Period.quarter(2094, 4);
    expect(q4.from, DateTime(2095, 1));
    expect(q4.to, DateTime(2095, 3, 31));
    expect(q4.fp, '032095');
    final q1 = Gstr1Period.quarter(2094, 1);
    expect(q1.from, DateTime(2094, 4));
    expect(q1.to, DateTime(2094, 6, 30));
    expect(Gstr1Period.month(2095, 1).iffAllowed, isTrue);
    expect(Gstr1Period.month(2095, 3).iffAllowed, isFalse);
    expect(Gstr1Period.month(2024, 7).b2clLimit, 250000);
    expect(Gstr1Period.month(2024, 8).b2clLimit, 100000);
  });

  test('the table has every rate of every invoice in the period', () {
    final g = january();
    expect(g.invoices.map((i) => i['invoice_number']), [
      'INV/4',
      'INV/3',
      'INV/2',
      'INV/1',
    ]);
    final sections = {
      for (final line in g.lines) '${line.number} ${line.rate}': line.section,
    };
    expect(sections, {
      'INV/4 0': Gstr1Section.nil,
      'INV/4 18': Gstr1Section.b2cs,
      'INV/3 18': Gstr1Section.b2cs,
      'INV/2 18': Gstr1Section.b2cl,
      'INV/1 5': Gstr1Section.b2b,
      'INV/1 18': Gstr1Section.b2b,
    });
    final table = g.table();
    expect(table.totals![4], (1705 + 118000 + 1180 + 2660) * 100);
    expect(table.totals![6], (1000 + 500 + 100000 + 1000 + 2000 + 300) * 100);
  });

  test('the JSON follows the portal format', () {
    final file =
        jsonDecode(jsonEncode(january().json())) as Map<String, dynamic>;
    expect(file['gstin'], home);
    expect(file['fp'], '012095');
    expect(file['version'], offlineToolVersion);
    final b2b = file['b2b'] as List;
    expect(b2b.single['ctin'], buyer);
    final inv = b2b.single['inv'].single as Map;
    expect(inv['inum'], 'INV/1');
    expect(inv['idt'], '05-01-2095');
    expect(inv['pos'], '27');
    expect(inv['rchrg'], 'N');
    expect(inv['inv_typ'], 'R');
    expect(inv['val'], 1705.0);
    final items = inv['itms'] as List;
    expect(items.map((i) => i['num']), [1, 2]);
    expect(items.first['itm_det'], {
      'txval': 500.0,
      'rt': 5,
      'camt': 12.5,
      'samt': 12.5,
      'csamt': 0,
    });

    final b2cl = file['b2cl'] as List;
    expect(b2cl.single['pos'], '30');
    expect(b2cl.single['inv'].single['itms'].single['itm_det'], {
      'txval': 100000.0,
      'rt': 18,
      'iamt': 18000.0,
      'csamt': 0,
    });

    final b2cs = file['b2cs'] as List;
    expect(b2cs, hasLength(2));
    final inter = b2cs.firstWhere((l) => l['sply_ty'] == 'INTER');
    expect(inter, {
      'sply_ty': 'INTER',
      'rt': 18,
      'typ': 'OE',
      'pos': '30',
      'txval': 1000.0,
      'iamt': 180.0,
      'csamt': 0,
    });
    final intra = b2cs.firstWhere((l) => l['sply_ty'] == 'INTRA');
    expect(intra['pos'], '29');
    expect(intra['camt'], 180.0);
    expect(intra.containsKey('iamt'), isFalse);

    expect(file['nil'], {
      'inv': [
        {
          'sply_ty': 'INTRAB2C',
          'expt_amt': 0,
          'nil_amt': 0,
          'ngsup_amt': 300.0,
        },
      ],
    });
  });

  test('"Treat non-GST items as exempt" moves 0% lines to exempt', () {
    final nil = january(exempt: true).json()['nil']['inv'].single as Map;
    expect(nil['expt_amt'], 300.0);
    expect(nil['ngsup_amt'], 0);
  });

  test('HSN summary: B2B and B2C apart, services with NA and no quantity', () {
    final hsn = january().json()['hsn'] as Map;
    final b2b = hsn['hsn_b2b'] as List;
    expect(
      b2b.map((l) => '${l['hsn_sc']} ${l['uqc']} ${l['rt']} ${l['qty']}'),
      ['1106 NOS 18 1.0', '996334 NA 5 0.0'],
    );
    final b2c = hsn['hsn_b2c'] as List;
    final batter = b2c.firstWhere((l) => l['hsn_sc'] == '1106');
    expect(batter['qty'], 3.0);
    expect(batter['txval'], 103000.0);
    expect(batter['iamt'], 18180.0);
    expect(batter['camt'], 180.0);
    expect(b2c.map((l) => l['num']), [1, 2]);
  });

  test('documents issued counts cancelled and deleted invoices', () {
    final docs = january().json()['doc_issue']['doc_det'].single as Map;
    expect(docs['doc_num'], 1);
    expect(docs['docs'].single, {
      'num': 1,
      'from': 'INV/1',
      'to': 'INV/6',
      'totnum': 6,
      'cancel': 2,
      'net_issue': 4,
    });
  });

  test('IFF has only B2B', () {
    final iff = january().json(iff: true);
    expect(iff.keys.toSet(), {'gstin', 'fp', 'version', 'hash', 'b2b'});
  });

  test('a quarter can leave out B2B already sent in IFF', () {
    Map<String, dynamic> quarter(bool sent) => Gstr1(
      data,
      Gstr1Period.quarter(2094, 4),
      Gstr1Options(gstin: home, businessState: 'Karnataka', b2bSentInIff: sent),
    ).json();
    expect(quarter(false).containsKey('b2b'), isTrue);
    expect(quarter(true).containsKey('b2b'), isFalse);
    // The B2C tables still cover the whole quarter.
    expect(quarter(true)['b2cs'], isNotEmpty);
  });

  test('checks before download', () {
    final messages = january().issues.map((i) => i.message).toList();
    expect(messages, contains(contains('INV/1: CGST and SGST are charged')));
    expect(messages, contains(contains('"Item p3" has no HSN/SAC')));
    expect(messages, contains(contains('A draft for A customer')));
    expect(messages.where((m) => m.contains('digits')), isEmpty);
    // Above Rs 5 crore, 1106 is too short.
    final big = january(big: true).issues.map((i) => i.message);
    expect(big, contains(contains('HSN/SAC 1106 has 4 digits; at least 6')));
    final noGstin = Gstr1(
      data,
      Gstr1Period.month(2095, 1),
      const Gstr1Options(gstin: '', businessState: 'Karnataka'),
    );
    expect(noGstin.issues.first.business, isTrue);
  });
}
