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
