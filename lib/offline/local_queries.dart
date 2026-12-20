/// Part O3: lists, totals and reports worked out on the phone from its own
/// copy, with the same rules as the server (CR-25B B2: no deleted, draft or
/// cancelled invoices; B3: exact paise). The server's versions are
/// `counted_invoices`, `dashboard_totals`, `report_summary`,
/// `report_customers` and `report_items`; `test/local_totals_test.dart` and
/// `supabase/tests/20261216_local_totals_regressions.sql` check both give
/// the same numbers for the same invoices.
library;

import '../money.dart';

typedef LocalRow = Map<String, dynamic>;

/// "2026-12-14" for a date, as the server compares them.
String _day(Object? value) {
  final text = value?.toString() ?? '';
  return text.length >= 10 ? text.substring(0, 10) : text;
}

String? _dbDay(DateTime? date) => date == null
    ? null
    : '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';

/// The invoices every total counts (the server's `counted_invoices`).
List<LocalRow> countedInvoices(
  Iterable<LocalRow> invoices, {
  DateTime? from,
  DateTime? to,
}) {
  final start = _dbDay(from);
  final end = _dbDay(to);
  return [
    for (final invoice in invoices)
      if (invoice['deleted_at'] == null &&
          invoice['status'] != 'draft' &&
          invoice['status'] != 'cancelled' &&
          (start == null ||
              _day(invoice['invoice_date']).compareTo(start) >= 0) &&
          (end == null || _day(invoice['invoice_date']).compareTo(end) <= 0))
        invoice,
  ];
}

Paise _sum(Iterable<LocalRow> rows, String key) =>
    Paise.sum(rows.map((row) => Paise.parse(row[key])));

bool _taxInvoice(LocalRow invoice) => invoice['is_tax_invoice'] != false;
bool _hasGstin(LocalRow invoice) =>
    (invoice['customer_gstin']?.toString().trim() ?? '').isNotEmpty;

/// Home, the invoice list's tiles and a customer's history (the server's
/// `dashboard_totals`). Amounts are rupees, as the server returns them.
Map<String, dynamic> localDashboardTotals(
  Iterable<LocalRow> invoices, {
  DateTime? from,
  DateTime? to,
  String? customer,
}) {
  final counted = [
    for (final invoice in countedInvoices(invoices, from: from, to: to))
      if (customer == null || invoice['customer_name'] == customer) invoice,
  ];
  return {
    'total_sales': _sum(counted, 'total_amount').inRupees,
    'collected': _sum(counted, 'paid_amount').inRupees,
    'to_collect': _sum(counted, 'balance_amount').inRupees,
    'invoice_count': counted.length,
    'unpaid_count': counted
        .where((i) => Paise.parse(i['balance_amount']).value > 0)
        .length,
    'partly_paid_count': counted.where((i) => i['status'] == 'partial').length,
    'paid_count': counted.where((i) => i['status'] == 'paid').length,
  };
}

/// Reports' summary (the server's `report_summary`).
Map<String, dynamic> localReportSummary(
  Iterable<LocalRow> invoices, {
  DateTime? from,
  DateTime? to,
}) {
  final counted = countedInvoices(invoices, from: from, to: to);
  final tax = counted.where(_taxInvoice).toList();
  final b2b = tax.where(_hasGstin).toList();
  final b2c = tax.where((i) => !_hasGstin(i)).toList();
  final weeks = <Map<String, dynamic>>[];
  final days = [
    for (final invoice in counted)
      if (DateTime.tryParse(_day(invoice['invoice_date'])) != null)
        DateTime.parse(_day(invoice['invoice_date'])),
  ];
  if (days.isNotEmpty) {
    final latest = days.reduce((a, b) => a.isAfter(b) ? a : b);
    for (var w = 3; w >= 0; w--) {
      final starts = latest.subtract(Duration(days: w * 7 + 6));
      final ends = latest.subtract(Duration(days: w * 7));
      final inWeek = counted.where((i) {
        final day = _day(i['invoice_date']);
        return day.compareTo(_dbDay(starts)!) >= 0 &&
            day.compareTo(_dbDay(ends)!) <= 0;
      });
      weeks.add({
        'start': _dbDay(starts),
        'end': _dbDay(ends),
        'sales': _sum(inWeek, 'total_amount').inRupees,
      });
    }
  }
  return {
    'sales': _sum(counted, 'total_amount').inRupees,
    'collected': _sum(counted, 'paid_amount').inRupees,
    'outstanding': _sum(counted, 'balance_amount').inRupees,
    'invoice_count': counted.length,
    'paid_count': counted.where((i) => i['status'] == 'paid').length,
    'pending_count': counted
        .where(
          (i) => const {'sent', 'partial', 'overdue'}.contains(i['status']),
        )
        .length,
    'taxable': _sum(tax, 'subtotal').inRupees,
    'cgst': _sum(tax, 'cgst_amount').inRupees,
    'sgst': _sum(tax, 'sgst_amount').inRupees,
    'igst': _sum(tax, 'igst_amount').inRupees,
    'tax': _sum(tax, 'tax_amount').inRupees,
    'b2b_count': b2b.length,
    'b2b_total': _sum(b2b, 'total_amount').inRupees,
    'b2c_count': b2c.length,
    'b2c_total': _sum(b2c, 'total_amount').inRupees,
    'plain_count': counted.where((i) => !_taxInvoice(i)).length,
    'weeks': weeks,
  };
}

int _byAmountThenName(LocalRow a, LocalRow b, String amount, String name) {
  final byAmount = Paise.parse(
    b[amount],
  ).value.compareTo(Paise.parse(a[amount]).value);
  return byAmount != 0 ? byAmount : '${a[name]}'.compareTo('${b[name]}');
}

/// Customer-wise report (the server's `report_customers`).
List<LocalRow> localReportCustomers(
  Iterable<LocalRow> invoices, {
  DateTime? from,
  DateTime? to,
}) {
  final groups = <String, List<LocalRow>>{};
  for (final invoice in countedInvoices(invoices, from: from, to: to)) {
    final name = invoice['customer_name']?.toString().trim() ?? '';
    groups
        .putIfAbsent(name.isEmpty ? 'Unnamed customer' : name, () => [])
        .add(invoice);
  }
  return [
    for (final entry in groups.entries)
      {
        'customer': entry.key,
        'invoice_count': entry.value.length,
        'sales': _sum(entry.value, 'total_amount').inRupees,
        'tax': _sum(entry.value, 'tax_amount').inRupees,
        'outstanding': _sum(entry.value, 'balance_amount').inRupees,
      },
  ]..sort((a, b) => _byAmountThenName(a, b, 'sales', 'customer'));
}

/// Item-wise report (the server's `report_items`), from each invoice's
/// `items`.
List<LocalRow> localReportItems(
  Iterable<LocalRow> invoices, {
  DateTime? from,
  DateTime? to,
}) {
  final groups = <String, List<LocalRow>>{};
  for (final invoice in countedInvoices(invoices, from: from, to: to)) {
    for (final item in (invoice['items'] as List? ?? const [])) {
      final row = Map<String, dynamic>.from(item as Map);
      final name = row['item_name']?.toString().trim() ?? '';
      groups
          .putIfAbsent(name.isEmpty ? 'Unnamed item' : name, () => [])
          .add(row);
    }
  }
  return [
    for (final entry in groups.entries)
      {
        'item': entry.key,
        'quantity': entry.value.fold<num>(
          0,
          (sum, row) => sum + (num.tryParse('${row['quantity']}') ?? 0),
        ),
        'taxable': _sum(entry.value, 'taxable_amount').inRupees,
        'tax': _sum(entry.value, 'tax_amount').inRupees,
        'sales': _sum(entry.value, 'total_amount').inRupees,
      },
  ]..sort((a, b) => _byAmountThenName(a, b, 'sales', 'item'));
}

bool _matches(LocalRow row, List<String> fields, String term) {
  if (term.isEmpty) return true;
  final query = term.toLowerCase();
  return fields.any(
    (field) => (row[field]?.toString().toLowerCase() ?? '').contains(query),
  );
}

/// The invoice list on the phone: the same filters, search and order as the
/// server's list.
List<LocalRow> localInvoiceList(
  Iterable<LocalRow> invoices, {
  String filter = 'All',
  DateTime? from,
  DateTime? to,
  String term = '',
  bool gst = false,
  String sort = 'newest',
}) {
  final start = _dbDay(from);
  final end = _dbDay(to);
  final rows = invoices.where((invoice) {
    if (invoice['deleted_at'] != null) return false;
    final status = invoice['status'];
    final ok = switch (filter) {
      'Unpaid' =>
        Paise.parse(invoice['balance_amount']).value > 0 &&
            status != 'cancelled' &&
            status != 'draft',
      'Drafts' => status == 'draft',
      'Partial' => status == 'partial',
      'Paid' => status == 'paid',
      _ => true,
    };
    if (!ok) return false;
    final day = _day(invoice['invoice_date']);
    if (start != null && day.compareTo(start) < 0) return false;
    if (end != null && day.compareTo(end) > 0) return false;
    return _matches(invoice, [
      'invoice_number',
      'customer_name',
      if (gst) 'customer_gstin',
    ], term);
  }).toList();
  int byDateDesc(LocalRow a, LocalRow b) {
    final day = _day(b['invoice_date']).compareTo(_day(a['invoice_date']));
    return day != 0
        ? day
        : '${b['invoice_number'] ?? ''}'.compareTo(
            '${a['invoice_number'] ?? ''}',
          );
  }

  rows.sort(switch (sort) {
    'oldest' => (a, b) => byDateDesc(b, a),
    'amount' => (a, b) {
      final amount = Paise.parse(
        b['total_amount'],
      ).value.compareTo(Paise.parse(a['total_amount']).value);
      return amount != 0 ? amount : byDateDesc(a, b);
    },
    'due' => (a, b) {
      final due = Paise.parse(
        b['balance_amount'],
      ).value.compareTo(Paise.parse(a['balance_amount']).value);
      return due != 0 ? due : byDateDesc(a, b);
    },
    _ => byDateDesc,
  });
  return rows;
}

/// The quotation list on the phone: the same filters, search and order as
/// the server's list. A converted quotation shows under All only.
List<LocalRow> localQuotationList(
  Iterable<LocalRow> quotations, {
  String filter = 'All',
  String term = '',
  String sort = 'newest',
}) {
  final rows = [
    for (final row in quotations)
      if ((filter == 'All' ||
              (row['status'] == filter.toLowerCase() &&
                  row['converted_invoice_id'] == null)) &&
          _matches(row, ['quotation_number', 'customer_name'], term))
        row,
  ];
  int byDateDesc(LocalRow a, LocalRow b) {
    final day = _day(b['quotation_date']).compareTo(_day(a['quotation_date']));
    return day != 0
        ? day
        : '${b['quotation_number'] ?? ''}'.compareTo(
            '${a['quotation_number'] ?? ''}',
          );
  }

  rows.sort(switch (sort) {
    'oldest' => (a, b) => byDateDesc(b, a),
    'amount' => (a, b) {
      final amount = Paise.parse(
        b['total_amount'],
      ).value.compareTo(Paise.parse(a['total_amount']).value);
      return amount != 0 ? amount : byDateDesc(a, b);
    },
    _ => byDateDesc,
  });
  return rows;
}

DateTime? _parseDay(Object? value) => DateTime.tryParse(_day(value));

/// Whole days from [from] to [to], by calendar date.
int _daysFrom(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// R10: the new Home screen (the server's `home_summary`), from the phone's
/// copy. Payments count when their invoice is counted; quotations are
/// expiring when still open (draft or sent, not converted) and valid until
/// today or within 2 days.
Map<String, dynamic> localHomeSummary({
  required Iterable<LocalRow> invoices,
  required Iterable<LocalRow> payments,
  required Iterable<LocalRow> quotations,
  required Iterable<LocalRow> customers,
  required DateTime from,
  required DateTime to,
  required DateTime previousFrom,
  required DateTime previousTo,
  required DateTime today,
  int days = 7,
}) {
  final all = countedInvoices(invoices);
  final period = countedInvoices(invoices, from: from, to: to);
  final previous = countedInvoices(
    invoices,
    from: previousFrom,
    to: previousTo,
  );
  final start = _dbDay(from)!;
  final end = _dbDay(to)!;
  final todayText = _dbDay(today)!;
  bool inPeriod(Object? day) =>
      _day(day).compareTo(start) >= 0 && _day(day).compareTo(end) <= 0;

  final counted = {for (final invoice in all) '${invoice['id']}'};
  final received = [
    for (final payment in payments)
      if (counted.contains('${payment['invoice_id']}') &&
          inPeriod(payment['payment_date']))
        payment,
  ];
  String methodOf(LocalRow payment) {
    for (final key in ['payment_method', 'payment_mode']) {
      final value = payment[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'other';
  }

  final open = [
    for (final invoice in all)
      if (Paise.parse(invoice['balance_amount']).value > 0) invoice,
  ];
  bool overdue(LocalRow invoice) {
    final due = _day(invoice['due_date']);
    return due.isNotEmpty && due.compareTo(todayText) < 0;
  }

  final phones = <String, String>{};
  final activeFirst = [...customers]
    ..sort((a, b) {
      final active = (b['is_active'] != false ? 1 : 0).compareTo(
        a['is_active'] != false ? 1 : 0,
      );
      return active != 0
          ? active
          : '${a['created_at']}'.compareTo('${b['created_at']}');
    });
  for (final customer in activeFirst) {
    final phone = customer['phone']?.toString().trim() ?? '';
    final name = customer['name']?.toString().trim().toLowerCase() ?? '';
    if (phone.isNotEmpty) phones.putIfAbsent(name, () => phone);
  }
  String? phoneOf(Object? name) =>
      phones[name?.toString().trim().toLowerCase() ?? ''];

  final shown = days.clamp(1, 31);
  final dayRows = [
    for (var back = shown - 1; back >= 0; back--)
      _dbDay(DateTime(today.year, today.month, today.day - back))!,
  ];

  final overdueRows =
      [
        for (final invoice in open)
          if (overdue(invoice)) invoice,
      ]..sort((a, b) {
        final byDue = _day(a['due_date']).compareTo(_day(b['due_date']));
        return byDue != 0
            ? byDue
            : '${a['invoice_number']}'.compareTo('${b['invoice_number']}');
      });

  final lastDay = _dbDay(DateTime(today.year, today.month, today.day + 2))!;
  final expiring =
      [
        for (final quote in quotations)
          if ((quote['status'] == 'draft' || quote['status'] == 'sent') &&
              quote['converted_invoice_id'] == null &&
              quote['deleted_at'] == null &&
              _day(quote['valid_until']).compareTo(todayText) >= 0 &&
              _day(quote['valid_until']).compareTo(lastDay) <= 0)
            quote,
      ]..sort((a, b) {
        final byDay = _day(a['valid_until']).compareTo(_day(b['valid_until']));
        return byDay != 0
            ? byDay
            : '${a['quotation_number']}'.compareTo('${b['quotation_number']}');
      });

  final methods = <String, List<LocalRow>>{};
  for (final payment in received) {
    methods.putIfAbsent(methodOf(payment), () => []).add(payment);
  }
  final customerSales = <String, Paise>{};
  final itemQuantity = <String, num>{};
  for (final invoice in period) {
    final name = invoice['customer_name']?.toString().trim() ?? '';
    final key = name.isEmpty ? 'Unnamed customer' : name;
    customerSales[key] =
        (customerSales[key] ?? Paise.zero) +
        Paise.parse(invoice['total_amount']);
    for (final item in (invoice['items'] as List? ?? const [])) {
      final row = Map<String, dynamic>.from(item as Map);
      final itemName = row['item_name']?.toString().trim() ?? '';
      final itemKey = itemName.isEmpty ? 'Unnamed item' : itemName;
      itemQuantity[itemKey] =
          (itemQuantity[itemKey] ?? 0) +
          (num.tryParse('${row['quantity']}') ?? 0);
    }
  }
  int byValueThenName<T extends Comparable<Object>>(
    MapEntry<String, T> a,
    MapEntry<String, T> b,
  ) {
    final byValue = b.value.compareTo(a.value);
    return byValue != 0 ? byValue : a.key.compareTo(b.key);
  }

  return {
    'sales': _sum(period, 'total_amount').inRupees,
    'invoice_count': period.length,
    'prev_sales': _sum(previous, 'total_amount').inRupees,
    'collected': _sum(received, 'amount').inRupees,
    'payment_count': received.length,
    'quotation_count': quotations
        .where(
          (quote) =>
              quote['deleted_at'] == null && inPeriod(quote['quotation_date']),
        )
        .length,
    'to_collect': _sum(open, 'balance_amount').inRupees,
    'unpaid_count': open.length,
    'overdue': _sum(open.where(overdue), 'balance_amount').inRupees,
    'overdue_count': open.where(overdue).length,
    'days': [
      for (final day in dayRows)
        {
          'day': day,
          'sales': _sum(
            all.where((i) => _day(i['invoice_date']) == day),
            'total_amount',
          ).inRupees,
          'count': all.where((i) => _day(i['invoice_date']) == day).length,
        },
    ],
    'overdue_invoices': [
      for (final invoice in overdueRows.take(5))
        {
          'id': invoice['id'],
          'invoice_number': invoice['invoice_number'],
          'customer_name': invoice['customer_name'],
          'due_date': _day(invoice['due_date']),
          'total_amount': invoice['total_amount'],
          'paid_amount': invoice['paid_amount'],
          'balance_amount': invoice['balance_amount'],
          'days_overdue': _daysFrom(_parseDay(invoice['due_date'])!, today),
          'phone': phoneOf(invoice['customer_name']),
        },
    ],
    'expiring_quotations': [
      for (final quote in expiring.take(5))
        {
          'id': quote['id'],
          'quotation_number': quote['quotation_number'],
          'customer_name': quote['customer_name'],
          'quotation_date': _day(quote['quotation_date']),
          'valid_until': _day(quote['valid_until']),
          'total_amount': quote['total_amount'],
          'days_left': _daysFrom(today, _parseDay(quote['valid_until'])!),
          'phone': phoneOf(quote['customer_name']),
        },
    ],
    'methods': [
      for (final entry
          in methods.entries.toList()..sort(
            (a, b) => byValueThenName(
              MapEntry(a.key, _sum(a.value, 'amount').value),
              MapEntry(b.key, _sum(b.value, 'amount').value),
            ),
          ))
        {
          'method': entry.key,
          'amount': _sum(entry.value, 'amount').inRupees,
          'count': entry.value.length,
        },
    ],
    'top_customers': [
      for (final entry
          in (customerSales.entries.toList()..sort(
                (a, b) => byValueThenName(
                  MapEntry(a.key, a.value.value),
                  MapEntry(b.key, b.value.value),
                ),
              ))
              .take(3))
        {'customer': entry.key, 'sales': entry.value.inRupees},
    ],
    'best_sellers': [
      for (final entry
          in (itemQuantity.entries.toList()..sort(byValueThenName)).take(3))
        {'item': entry.key, 'quantity': entry.value},
    ],
  };
}

/// R12: an invoice's one state, as the server's `invoice_list` works it
/// out: draft, cancelled, paid, overdue (money still due after the due
/// date), part_paid or unpaid.
String invoiceListState(LocalRow invoice, DateTime today) {
  final status = invoice['status']?.toString() ?? '';
  if (status == 'draft') return 'draft';
  if (status == 'cancelled') return 'cancelled';
  if (status == 'paid' || Paise.parse(invoice['balance_amount']).value <= 0) {
    return 'paid';
  }
  final due = _day(invoice['due_date']);
  if (due.isNotEmpty && due.compareTo(_dbDay(today)!) < 0) return 'overdue';
  if (status == 'partial') return 'part_paid';
  return 'unpaid';
}

/// R13: the Invoices list on the phone, the same as the server's
/// `invoice_list` (supabase/migrations/20261221000002_invoice_list.sql):
/// a page of rows, the count of each state, and the chosen state's count,
/// total and money due.
Map<String, dynamic> localInvoicePage(
  Iterable<LocalRow> invoices, {
  String state = 'all',
  DateTime? from,
  DateTime? to,
  String customer = '',
  String term = '',
  bool gst = false,
  required DateTime today,
  String sort = 'newest',
  int offset = 0,
  int limit = 30,
}) {
  final start = _dbDay(from);
  final end = _dbDay(to);
  final who = customer.trim().toLowerCase();
  final base =
      [
        for (final invoice in invoices)
          if (invoice['deleted_at'] == null)
            {...invoice, 'state': invoiceListState(invoice, today)},
      ].where((invoice) {
        final day = _day(invoice['invoice_date']);
        if (start != null && day.compareTo(start) < 0) return false;
        if (end != null && day.compareTo(end) > 0) return false;
        if (who.isNotEmpty &&
            '${invoice['customer_name'] ?? ''}'.trim().toLowerCase() != who) {
          return false;
        }
        return _matches(invoice, [
          'invoice_number',
          'customer_name',
          if (gst) 'customer_gstin',
        ], term.trim());
      }).toList();
  final chosen = [
    for (final invoice in base)
      if (state == 'all' || invoice['state'] == state) invoice,
  ];
  int newest(LocalRow a, LocalRow b) {
    final day = _day(b['invoice_date']).compareTo(_day(a['invoice_date']));
    if (day != 0) return day;
    return '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}');
  }

  int money(LocalRow a, LocalRow b) => Paise.parse(
    a['total_amount'],
  ).value.compareTo(Paise.parse(b['total_amount']).value);
  chosen.sort((a, b) {
    final first = switch (sort) {
      'oldest' => -newest(a, b),
      'amount_desc' => money(b, a),
      'amount_asc' => money(a, b),
      'due' => () {
        final x = _day(a['due_date']);
        final y = _day(b['due_date']);
        if (x.isEmpty || y.isEmpty) {
          return x.isEmpty == y.isEmpty ? 0 : (x.isEmpty ? 1 : -1);
        }
        return x.compareTo(y);
      }(),
      'customer' =>
        '${a['customer_name'] ?? ''}'.trim().toLowerCase().compareTo(
          '${b['customer_name'] ?? ''}'.trim().toLowerCase(),
        ),
      _ => 0,
    };
    return first != 0 ? first : newest(a, b);
  });
  int count(String name) => base.where((i) => i['state'] == name).length;
  return {
    'rows': chosen.skip(offset).take(limit).toList(),
    'total': chosen.length,
    'amount': _sum(chosen, 'total_amount').inRupees,
    'due': _sum([
      for (final invoice in chosen)
        if (const {'unpaid', 'overdue', 'part_paid'}.contains(invoice['state']))
          invoice,
    ], 'balance_amount').inRupees,
    'counts': {
      'all': base.length,
      'unpaid': count('unpaid'),
      'overdue': count('overdue'),
      'part_paid': count('part_paid'),
      'paid': count('paid'),
      'draft': count('draft'),
    },
  };
}
