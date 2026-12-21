// The one sample-data file for the website pictures (website change request
// 29 Nov 2026, D1): Malnad Kitchen, the owner's own business, with made-up
// customers and a masked bank account number. Never the live database.
import 'dart:convert';
import 'dart:typed_data';

import 'package:simplek/offline/local_queries.dart';

abstract final class Sample {
  static const _terms =
      '1. Payment due within 7 days of the invoice date.\n'
      '2. Please quote the invoice number when you pay.\n'
      '3. Subject to Shivamogga jurisdiction.';
  static const _description =
      'Wedding reception at Sahyadri Hall on 12 Dec: veg lunch for 120 guests, '
      'outdoor service, and filter coffee in the evening.';

  static const unknown = Object();

  /// "Today" in every picture, so they don't change when remade.
  static final today = DateTime(2026, 12, 13);

  static const userId = '00000000-0000-4000-8000-00000000a11c';
  static const email = 'orders@malnadkitchen.in';
  static const exp = 4102444800; // 2100

  static String _b64(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

  static final accessToken = [
    _b64({'alg': 'HS256', 'typ': 'JWT'}),
    _b64({
      'sub': userId,
      'email': email,
      'role': 'authenticated',
      'aud': 'authenticated',
      'aal': 'aal1',
      'exp': exp,
      'session_id': '00000000-0000-4000-8000-0000000005e5',
    }),
    'sample',
  ].join('.');

  static final userJson = {
    'id': userId,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': email,
    'email_confirmed_at': '2026-04-01T10:00:00Z',
    'created_at': '2026-04-01T10:00:00Z',
    'app_metadata': {'provider': 'email'},
    'user_metadata': {
      'full_name': 'Akshay',
      'business_name': 'Malnad Kitchen',
      'mobile': '9036426630',
      'password_set': true,
    },
  };

  static final sessionJson = {
    'access_token': accessToken,
    'expires_in': 3600,
    'expires_at': exp,
    'refresh_token': 'sample',
    'token_type': 'bearer',
    'user': userJson,
  };

  // Pictures drawn by the harness (logo, signature).
  static final images = <String, Uint8List>{};
  static Uint8List? image(String path) {
    for (final entry in images.entries) {
      if (path.endsWith(entry.key)) return entry.value;
    }
    return null;
  }

  static final profile = {
    'user_id': userId,
    'business_name': 'Malnad Kitchen',
    'owner_name': 'Akshay',
    'address': 'Ratnamma Madhava Rao Road, Durgigudi',
    'address_line1': 'Ratnamma Madhava Rao Road',
    'address_line2': 'Durgigudi',
    'landmark': '',
    'city': 'Shivamogga',
    'district': 'Shivamogga',
    'pincode': '577201',
    'business_state': 'Karnataka',
    'gst_registered': true,
    'gst_registration_type': 'Regular',
    'gstin': '29EMLPS9051L1Z1',
    'pan': 'EMLPS9051L',
    'phone': '9036426630',
    'email': email,
    'bank_name': 'State Bank of India',
    'bank_branch': 'Durgigudi, Shivamogga',
    // Masked on public pictures (change request D1).
    'bank_account': 'XXXXXXXX6049',
    'ifsc': 'SBIN0040291',
    // Not a real UPI handle, so the QR in public pictures can't take money.
    'upi_id': 'malnadkitchen@sample',
    'invoice_prefix': 'INV',
    'quotation_prefix': 'QTN',
    'logo_object_path': '$userId/logo.png',
    'signature_object_path': '$userId/signature.png',
    'qr_object_path': '',
    'default_due_day': 7,
    'quote_valid_days': 6,
    'quotation_terms': null,
    'invoice_terms': _terms,
  };

  // --- Customers (made up) ------------------------------------------------

  static Map<String, dynamic> _customer(
    int n,
    String name,
    String phone,
    String gstin,
    String line1,
    String city,
    String pincode, {
    String email = '',
  }) => {
    'id': '00000000-0000-4000-8000-0000000c000$n',
    'user_id': userId,
    'name': name,
    'phone': phone,
    'email': email,
    'gstin': gstin,
    'address': '$line1, $city - $pincode',
    'address_line1': line1,
    'address_line2': '',
    'landmark': '',
    'city': city,
    'district': city == 'Bhadravathi' ? 'Shivamogga' : city,
    'pincode': pincode,
    'state': 'Karnataka',
    'is_active': true,
    'created_at': '2026-04-0${n}T10:00:00Z',
  };

  static final customers = [
    _customer(
      1,
      'Hotel Sahyadri',
      '9845012345',
      '29AAFCH4821K1Z6',
      'B H Road',
      'Shivamogga',
      '577201',
      email: 'accounts@hotelsahyadri.in',
    ),
    _customer(
      2,
      'Sri Lakshmi Stores',
      '9741023456',
      '29ABKPL7314M1Z2',
      'Gandhi Bazaar',
      'Shivamogga',
      '577202',
    ),
    _customer(
      3,
      'Ravi Kumar',
      '9900134567',
      '',
      'Vinoba Nagar',
      'Shivamogga',
      '577204',
    ),
    _customer(
      4,
      'Green Leaf Caterers',
      '9448045678',
      '29AAHFG2265Q1Z9',
      'Kuvempu Road',
      'Bhadravathi',
      '577301',
    ),
    _customer(
      5,
      'Nandi Electricals',
      '9880156789',
      '29AECPN5530R1Z4',
      'Sagar Road',
      'Shivamogga',
      '577203',
    ),
  ];

  // --- Products and services ---------------------------------------------

  static Map<String, dynamic> _product(
    int n,
    String name,
    String description,
    String unit,
    num price,
    String sac,
  ) => {
    'id': '00000000-0000-4000-8000-0000000d000$n',
    'user_id': userId,
    'name': name,
    'description': description,
    'unit': unit,
    'uqc_code': switch (unit) {
      'Box' => 'BOX',
      'Event' => 'OTH',
      _ => 'NOS',
    },
    'price': price,
    'selling_price': price,
    'purchase_price': null,
    'gst_percent': 5,
    'gst_rate': 5,
    'cgst_rate': 2.5,
    'sgst_rate': 2.5,
    'igst_rate': 5,
    'cess_rate': 0,
    'tax_inclusive': false,
    'product_type': 'service',
    'hsn_sac_code': sac,
    'hsn_sac_id': null,
    'hsn_sac_description': sac == '996334'
        ? 'Outdoor catering services'
        : 'Restaurant and food services',
    'sku': '',
    'is_active': true,
    'created_at': '2026-04-01T10:00:00Z',
    'updated_at': '2026-04-01T10:00:00Z',
  };

  static final products = [
    _product(
      1,
      'Wedding catering, veg',
      'Full Malnad meal on banana leaf, per plate',
      'Plate',
      350,
      '996334',
    ),
    _product(
      2,
      'South Indian meals',
      'Rice, sambar, rasam and two palyas',
      'Plate',
      120,
      '996331',
    ),
    _product(
      3,
      'Evening snacks box',
      'Kodubale, nippattu and a sweet',
      'Box',
      60,
      '996331',
    ),
    _product(
      4,
      'Outdoor catering service',
      'Staff, counters and serving',
      'Event',
      2500,
      '996334',
    ),
    _product(5, 'Filter coffee', 'Per cup', 'Cup', 20, '996331'),
  ];

  // --- Invoices -----------------------------------------------------------

  static final invoices = <Map<String, dynamic>>[];
  static final invoiceItems = <Map<String, dynamic>>[];
  static final payments = <Map<String, dynamic>>[];

  static String date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static double _r(num value) => (value * 100).round() / 100;

  static String invoiceId(int number) =>
      '00000000-0000-4000-8000-${(100000000000 + number).toString()}';

  static void _invoice(
    int number,
    DateTime day,
    int customer,
    List<(int, num)> lines, {
    required String status,
    num? paid,
    String method = 'upi',
  }) {
    final c = customers[customer - 1];
    final id = invoiceId(number);
    var subtotal = 0.0;
    var tax = 0.0;
    for (final (i, (product, quantity)) in lines.indexed) {
      final p = products[product - 1];
      final taxable = _r(quantity * (p['price'] as num));
      final lineTax = _r(taxable * 0.05);
      subtotal += taxable;
      tax += lineTax;
      invoiceItems.add({
        'id': '00000000-0000-4000-8000-${(200000000000 + number * 10 + i)}',
        'invoice_id': id,
        'product_id': p['id'],
        'product_name': p['name'],
        'item_name': p['name'],
        'description': p['description'],
        'hsn_sac_code': p['hsn_sac_code'],
        'quantity': quantity,
        'unit': p['unit'],
        'uqc_code': p['uqc_code'],
        'rate': p['price'],
        'unit_price': p['price'],
        'gst_percent': 5,
        'gst_rate': 5,
        'discount_amount': 0,
        'taxable_amount': taxable,
        'tax_amount': lineTax,
        'cgst_amount': _r(lineTax / 2),
        'sgst_amount': _r(lineTax / 2),
        'igst_amount': 0,
        'amount': _r(taxable + lineTax),
        'total_amount': _r(taxable + lineTax),
        'sort_order': i,
        'created_at': '${date(day)}T10:00:00Z',
      });
    }
    subtotal = _r(subtotal);
    tax = _r(tax);
    final total = (subtotal + tax).roundToDouble();
    final paidAmount = _r(paid ?? (status == 'paid' ? total : 0));
    invoices.add({
      'id': id,
      'user_id': userId,
      'invoice_number': 'INV/2026-27/$number',
      'customer_id': c['id'],
      'customer_name': c['name'],
      'customer_gstin': c['gstin'],
      'customer_phone': c['phone'],
      'customer_email': c['email'],
      'customer_address': c['address'],
      'customer_state': c['state'],
      'invoice_date': date(day),
      'due_date': date(day.add(const Duration(days: 7))),
      'status': status,
      'place_of_supply': 'Karnataka',
      'tax_type': 'cgst_sgst',
      'subtotal': subtotal,
      'discount': 0,
      'discount_amount': 0,
      'gst_amount': tax,
      'tax_amount': tax,
      'cgst_amount': _r(tax / 2),
      'sgst_amount': _r(tax / 2),
      'igst_amount': 0,
      'round_off': _r(total - subtotal - tax),
      'total_amount': total,
      'paid_amount': paidAmount,
      'balance_amount': _r(total - paidAmount),
      'notes': '',
      'description': number == 24 ? _description : '',
      'terms': _terms,
      'deleted_at': null,
      'created_at': '${date(day)}T10:00:00Z',
      'updated_at': '${date(day)}T10:00:00Z',
    });
    if (paidAmount > 0) {
      payments.add({
        'id': '00000000-0000-4000-8000-${(300000000000 + number)}',
        'invoice_id': id,
        'amount': paidAmount,
        'payment_mode': method,
        'payment_method': method,
        'payment_date': date(day.add(const Duration(days: 2))),
        'reference_number': method == 'upi' ? '6123${number}0987' : '',
        'notes': '',
        'created_at': '${date(day)}T12:00:00Z',
      });
    }
  }

  static bool _built = false;
  static void build() {
    if (_built) return;
    _built = true;
    // Older invoices in the financial year, all paid.
    final older = [
      (DateTime(2026, 4, 18), 2, [(2, 40), (5, 40)]),
      (DateTime(2026, 5, 9), 1, [(1, 120), (4, 1)]),
      (DateTime(2026, 5, 27), 3, [(3, 50)]),
      (DateTime(2026, 6, 14), 4, [(1, 80), (5, 100)]),
      (DateTime(2026, 7, 2), 5, [(2, 25), (3, 25)]),
      (DateTime(2026, 7, 21), 1, [(2, 60), (5, 60)]),
      (DateTime(2026, 8, 8), 2, [(3, 120)]),
      (DateTime(2026, 8, 29), 4, [(1, 150), (4, 1)]),
      (DateTime(2026, 9, 12), 3, [(2, 15)]),
      (DateTime(2026, 9, 30), 5, [(3, 40), (5, 40)]),
      (DateTime(2026, 10, 10), 1, [(1, 200), (4, 1), (5, 200)]),
      (DateTime(2026, 10, 24), 2, [(2, 50)]),
      (DateTime(2026, 11, 3), 4, [(3, 80), (5, 80)]),
      (DateTime(2026, 11, 18), 5, [(2, 30)]),
      (DateTime(2026, 11, 22), 3, [(1, 60)]),
      (DateTime(2026, 11, 28), 1, [(2, 45), (3, 45)]),
    ];
    for (final (i, (day, customer, lines)) in older.indexed) {
      _invoice(
        i + 1,
        day,
        customer,
        lines,
        status: 'paid',
        method: i.isEven ? 'upi' : 'bank_transfer',
      );
    }
    _invoice(17, DateTime(2026, 11, 30), 2, [(3, 60)], status: 'overdue');
    _invoice(18, DateTime(2026, 12, 2), 4, [(2, 70), (5, 70)], status: 'paid');
    _invoice(
      19,
      DateTime(2026, 12, 3),
      5,
      [(1, 90), (4, 1)],
      status: 'partial',
      paid: 20000,
    );
    _invoice(
      20,
      DateTime(2026, 12, 5),
      3,
      [(3, 30)],
      status: 'paid',
      method: 'cash',
    );
    _invoice(21, DateTime(2026, 12, 4), 2, [(2, 40)], status: 'overdue');
    _invoice(
      22,
      DateTime(2026, 12, 9),
      1,
      [(2, 80), (3, 80)],
      status: 'partial',
      paid: 10000,
    );
    _invoice(23, DateTime(2026, 12, 11), 4, [
      (5, 150),
      (3, 50),
    ], status: 'paid');
    _invoice(24, DateTime(2026, 12, 12), 1, [
      (1, 120),
      (4, 1),
      (5, 120),
    ], status: 'sent');
  }

  static List<Map<String, dynamic>> get counted => invoices
      .where((i) => i['status'] != 'draft' && i['status'] != 'cancelled')
      .toList();

  static Object? table(String name) {
    build();
    return switch (name) {
      'business_profiles' => [profile],
      'customers' => customers,
      'products' => products,
      'invoices' => invoices,
      'invoice_items' => invoiceItems,
      'payments' => payments,
      'quotations' || 'quotation_items' || 'business_access' => <Object>[],
      'privacy_nominees' || 'privacy_requests' => <Object>[],
      _ => unknown,
    };
  }

  static num _sum(Iterable<Map<String, dynamic>> rows, String key) =>
      _r(rows.fold<num>(0, (a, r) => a + (r[key] as num)));

  static List<Map<String, dynamic>> _inRange(Map<String, dynamic> params) {
    final from = params['p_from'] as String?;
    final to = params['p_to'] as String?;
    return counted.where((i) {
      final d = i['invoice_date'] as String;
      return (from == null || d.compareTo(from) >= 0) &&
          (to == null || d.compareTo(to) <= 0);
    }).toList();
  }

  static Object? rpc(String name, Map<String, dynamic> params) {
    build();
    switch (name) {
      case 'is_super_admin_member' || 'is_super_admin' || 'consent_needed':
        return false;
      case 'home_summary':
        // R10: worked out with the phone's own rules (the same as the
        // server's), from the sample data.
        DateTime day(String key) => DateTime.parse(params[key] as String);
        return localHomeSummary(
          invoices: [
            for (final invoice in invoices)
              {
                ...invoice,
                'items': invoiceItems
                    .where((i) => i['invoice_id'] == invoice['id'])
                    .toList(),
              },
          ],
          payments: payments,
          quotations: const [],
          customers: customers,
          from: day('p_from'),
          to: day('p_to'),
          previousFrom: day('p_prev_from'),
          previousTo: day('p_prev_to'),
          today: day('p_today'),
          days: (params['p_days'] as num?)?.toInt() ?? 7,
        );
      case 'report_data':
        // R14: everything the reports work from, as the server sends it.
        return {
          'invoices': [
            for (final invoice in invoices)
              {
                ...invoice,
                'items': invoiceItems
                    .where((i) => i['invoice_id'] == invoice['id'])
                    .toList(),
              },
          ],
          'payments': payments,
          'quotations': const [],
          'customers': customers,
          'products': products,
        };
      case 'invoice_list':
        // R13: the phone's own version of the list, on the sample data.
        DateTime? date(String key) =>
            params[key] == null ? null : DateTime.parse(params[key] as String);
        return localInvoicePage(
          invoices,
          state: params['p_state'] as String? ?? 'all',
          from: date('p_from'),
          to: date('p_to'),
          customer: params['p_customer'] as String? ?? '',
          term: params['p_term'] as String? ?? '',
          gst: params['p_with_gstin'] == true,
          today: date('p_today') ?? today,
          sort: params['p_sort'] as String? ?? 'newest',
          offset: (params['p_offset'] as num?)?.toInt() ?? 0,
          limit: (params['p_limit'] as num?)?.toInt() ?? 30,
        );
      case 'dashboard_totals':
        var rows = _inRange(params);
        final customer = params['p_customer'] as String?;
        if (customer != null) {
          rows = rows
              .where(
                (r) =>
                    (r['customer_name'] as String).toLowerCase() ==
                    customer.toLowerCase(),
              )
              .toList();
        }
        return {
          'total_sales': _sum(rows, 'total_amount'),
          'collected': _sum(rows, 'paid_amount'),
          'to_collect': _sum(rows, 'balance_amount'),
          'invoice_count': rows.length,
          'paid_count': rows.where((r) => r['status'] == 'paid').length,
          'unpaid_count': rows
              .where((r) => (r['balance_amount'] as num) > 0)
              .length,
          'partly_paid_count': rows
              .where((r) => r['status'] == 'partial')
              .length,
        };
      case 'customer_balances':
        final due = <String, num>{};
        for (final r in counted) {
          final key = (r['customer_name'] as String).toLowerCase();
          due[key] = (due[key] ?? 0) + (r['balance_amount'] as num);
        }
        return [
          for (final e in due.entries)
            {'customer_name': e.key, 'due': _r(e.value)},
        ];
      case 'report_summary':
        final rows = _inRange(params);
        final b2b = rows.where((r) => r['customer_gstin'] != '');
        final b2c = rows.where((r) => r['customer_gstin'] == '');
        final last = rows.isEmpty
            ? today
            : DateTime.parse(
                rows
                    .map((r) => r['invoice_date'] as String)
                    .reduce((a, b) => a.compareTo(b) > 0 ? a : b),
              );
        return {
          'sales': _sum(rows, 'total_amount'),
          'collected': _sum(rows, 'paid_amount'),
          'outstanding': _sum(rows, 'balance_amount'),
          'invoice_count': rows.length,
          'paid_count': rows.where((r) => r['status'] == 'paid').length,
          'pending_count': rows.where((r) => r['status'] != 'paid').length,
          'taxable': _sum(rows, 'subtotal'),
          'cgst': _sum(rows, 'cgst_amount'),
          'sgst': _sum(rows, 'sgst_amount'),
          'igst': _sum(rows, 'igst_amount'),
          'tax': _sum(rows, 'tax_amount'),
          'b2b_count': b2b.length,
          'b2b_total': _sum(b2b, 'total_amount'),
          'b2c_count': b2c.length,
          'b2c_total': _sum(b2c, 'total_amount'),
          'weeks': [
            for (var w = 3; w >= 0; w--)
              () {
                final ends = last.subtract(Duration(days: w * 7));
                final starts = ends.subtract(const Duration(days: 6));
                final inWeek = rows.where((r) {
                  final d = r['invoice_date'] as String;
                  return d.compareTo(date(starts)) >= 0 &&
                      d.compareTo(date(ends)) <= 0;
                });
                return {
                  'start': date(starts),
                  'end': date(ends),
                  'sales': _sum(inWeek, 'total_amount'),
                };
              }(),
          ],
        };
      case 'report_customers':
        final rows = _inRange(params);
        final names = {for (final r in rows) r['customer_name'] as String};
        return [
          for (final n in names)
            () {
              final mine = rows.where((r) => r['customer_name'] == n);
              return {
                'customer': n,
                'invoice_count': mine.length,
                'sales': _sum(mine, 'total_amount'),
                'tax': _sum(mine, 'tax_amount'),
                'outstanding': _sum(mine, 'balance_amount'),
              };
            }(),
        ]..sort((a, b) => (b['sales'] as num).compareTo(a['sales'] as num));
      case 'report_items':
        final ids = {for (final r in _inRange(params)) r['id']};
        final lines = invoiceItems.where((l) => ids.contains(l['invoice_id']));
        final names = {for (final l in lines) l['item_name'] as String};
        return [
          for (final n in names)
            () {
              final mine = lines.where((l) => l['item_name'] == n);
              return {
                'item': n,
                'quantity': _sum(mine, 'quantity'),
                'taxable': _sum(mine, 'taxable_amount'),
                'tax': _sum(mine, 'tax_amount'),
                'sales': _sum(mine, 'total_amount'),
              };
            }(),
        ]..sort((a, b) => (b['sales'] as num).compareTo(a['sales'] as num));
      case 'report_gstr1_issues' ||
          'my_accountants' ||
          'shared_businesses' ||
          'item_documents':
        return <Object>[];
      case 'my_plan':
        return {
          'plan_code': 'unlimited',
          'plan': 'Unlimited',
          'enforced': false,
          // Unlimited: the server sends no limit.
          'allowed': null,
          'used': counted.length,
        };
      case 'platform_public_settings' || 'tally_settings_get':
        return <String, dynamic>{};
      case 'preview_document_number':
        return 'INV/2026-27/25';
      case 'my_account_status':
        return {'status': 'active'};
      case 'pan_available':
        return true;
      default:
        return unknown;
    }
  }
}
