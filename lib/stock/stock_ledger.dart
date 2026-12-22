/// Round 2, R21 (20 Dec 2026): simple stock, worked out from the
/// movements, never stored as one number.
///
/// An item's stock = its opening stock + stock added − stock removed ±
/// stock count adjustments − what its invoices sold. An invoice sells when
/// it is not a draft, cancelled or deleted, and is dated on or after the
/// item's opening stock date: the same rule the server books sales by
/// (`sync_invoice_stock`, supabase/migrations/20261226000000_stock.sql).
/// Sales come from the invoices themselves, so a phone billing offline
/// sees its own sales at once and two phones never overwrite each other.
///
/// Pure Dart (no Flutter), so `test/round2_stock_test.dart` checks it.
library;

typedef StockRecord = Map<String, dynamic>;

/// What an item's stock needs.
enum StockState { ok, low, out, belowZero }

String stockStateLabel(StockState state) => switch (state) {
  StockState.ok => 'In stock',
  StockState.low => 'Low',
  StockState.out => 'Out of stock',
  StockState.belowZero => 'Below zero',
};

/// The reasons for Remove stock, as stored and as shown.
const stockOutReasons = [
  ('damaged', 'Damaged / expired'),
  ('sample', 'Sample'),
  ('promotion', 'Promotion / free gift'),
  ('own_use', 'Own use'),
  ('lost', 'Lost / stolen'),
  ('other', 'Other'),
];

String stockOutReasonLabel(Object? reason) => stockOutReasons
    .firstWhere((r) => r.$1 == '$reason', orElse: () => ('other', 'Other'))
    .$2;

/// A quantity with no trailing zeros and a real minus sign: "−2", "12.5".
String stockQty(num value) {
  final rounded = roundQty(value);
  var text = rounded.abs().toStringAsFixed(3);
  text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return rounded < 0 ? '\u2212$text' : text;
}

/// A change with its sign: "+100", "−30".
String stockChange(num value) =>
    roundQty(value) > 0 ? '+${stockQty(value)}' : stockQty(value);

num roundQty(num value) {
  final rounded = (value * 1000).round() / 1000;
  return rounded == rounded.roundToDouble() ? rounded.round() : rounded;
}

/// "Expected 120, counted 114: 6 short".
String stockCountText(num expected, num counted) {
  final difference = roundQty(counted - expected);
  final result = difference == 0
      ? 'matches'
      : difference < 0
      ? '${stockQty(-difference)} short'
      : '${stockQty(difference)} extra';
  return 'Expected ${stockQty(expected)}, counted ${stockQty(counted)}: '
      '$result';
}

/// One line of an item's stock history.
class StockEntry {
  const StockEntry({
    required this.date,
    required this.kind,
    required this.change,
    required this.balance,
    required this.what,
    this.detail = '',
    this.invoiceId,
  });

  final DateTime date;

  /// opening, sale, stock_in, stock_out or count_adjustment.
  final String kind;
  final num change;

  /// The stock after this line.
  final num balance;

  /// "Opening stock", "Sold · INV/2026-27/5", "Stock added · bill B-17",
  /// "Sample given", "Stock count adjustment".
  final String what;

  /// The customer, supplier, note or count.
  final String detail;

  /// The invoice a sale opens.
  final String? invoiceId;
}

/// An item's stock movements over some dates, for the Stock movement report.
class StockPeriod {
  StockPeriod(this.product);
  final StockRecord product;
  num opening = 0;
  num added = 0;
  num sold = 0;
  final Map<String, num> removed = {};
  num adjusted = 0;
  num get removedTotal => removed.values.fold<num>(0, (a, b) => a + b);
  num get closing => roundQty(opening + added - sold - removedTotal + adjusted);
}

class StockLedger {
  StockLedger({
    required Iterable<StockRecord> products,
    required Iterable<StockRecord> movements,
    required Iterable<StockRecord> invoices,
  }) : _products = [
         for (final product in products)
           if (tracks(product)) product,
       ] {
    final ids = {for (final product in _products) '${product['id']}'};
    for (final movement in movements) {
      final id = '${movement['product_id']}';
      if (!ids.contains(id)) continue;
      final kind = '${movement['kind']}';
      // Sales are worked out from the invoices below.
      if (kind == 'sale' || kind == 'sale_reversal') continue;
      (_movements[id] ??= []).add(movement);
      if (kind == 'opening') _opening[id] = movement;
    }
    for (final invoice in invoices) {
      if (invoice['deleted_at'] != null ||
          invoice['status'] == 'draft' ||
          invoice['status'] == 'cancelled') {
        continue;
      }
      final date = stockDay(invoice['invoice_date']);
      if (date == null) continue;
      final sold = <String, num>{};
      for (final item in (invoice['items'] as List? ?? const [])) {
        final row = item as Map;
        final id = '${row['product_id']}';
        if (!ids.contains(id)) continue;
        sold[id] = (sold[id] ?? 0) + _qty(row['quantity']);
      }
      sold.forEach((id, quantity) {
        final from = stockDay(_opening[id]?['movement_date']);
        if (from == null || date.isBefore(from) || quantity == 0) return;
        (_sales[id] ??= []).add((invoice, roundQty(quantity)));
      });
    }
  }

  /// True for an item that tracks stock: a product (never a service) with
  /// Track stock on, not removed.
  static bool tracks(StockRecord product) =>
      product['track_stock'] == true &&
      product['product_type'] != 'service' &&
      product['is_active'] != false;

  final List<StockRecord> _products;
  final Map<String, List<StockRecord>> _movements = {};
  final Map<String, StockRecord> _opening = {};
  final Map<String, List<(StockRecord, num)>> _sales = {};

  /// Every item that tracks stock, A–Z.
  List<StockRecord> get products => [..._products]
    ..sort(
      (a, b) =>
          '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()),
    );

  StockRecord? product(Object? id) {
    for (final product in _products) {
      if ('${product['id']}' == '$id') return product;
    }
    return null;
  }

  bool isTracked(Object? id) => product(id) != null;

  StockRecord? opening(Object? id) => _opening['$id'];

  /// The stock now, or at the end of [asOf]; [leaveOut] leaves one invoice
  /// out (the one being edited).
  num balance(Object? id, {DateTime? asOf, String? leaveOut}) {
    num total = 0;
    for (final movement in _movements['$id'] ?? const <StockRecord>[]) {
      final day = stockDay(movement['movement_date']);
      if (asOf != null && day != null && day.isAfter(asOf)) continue;
      total += _qty(movement['quantity']);
    }
    for (final (invoice, quantity)
        in _sales['$id'] ?? const <(StockRecord, num)>[]) {
      if (leaveOut != null && '${invoice['id']}' == leaveOut) continue;
      final day = stockDay(invoice['invoice_date'])!;
      if (asOf != null && day.isAfter(asOf)) continue;
      total -= quantity;
    }
    return roundQty(total);
  }

  StockState state(Object? id) {
    final now = balance(id);
    final low = num.tryParse('${product(id)?['low_stock_at'] ?? ''}');
    if (now < 0) return StockState.belowZero;
    if (now == 0) return StockState.out;
    if (low != null && now <= low) return StockState.low;
    return StockState.ok;
  }

  /// Items that are low, out of stock or below zero, the emptiest first.
  List<StockRecord> needingAttention() =>
      [
        for (final product in _products)
          if (state(product['id']) != StockState.ok) product,
      ]..sort((a, b) {
        final byStock = balance(a['id']).compareTo(balance(b['id']));
        return byStock != 0
            ? byStock
            : '${a['name']}'.toLowerCase().compareTo(
                '${b['name']}'.toLowerCase(),
              );
      });

  /// The item's history, oldest first, each line with the stock after it.
  List<StockEntry> history(Object? id) {
    final lines = <(DateTime, int, String, StockEntry Function(num))>[];
    for (final movement in _movements['$id'] ?? const <StockRecord>[]) {
      final day = stockDay(movement['movement_date']);
      if (day == null) continue;
      final kind = '${movement['kind']}';
      final change = roundQty(_qty(movement['quantity']));
      final (what, detail) = _describe(movement);
      lines.add((
        day,
        kind == 'opening' ? 0 : 1,
        '${movement['created_at'] ?? ''}',
        (balance) => StockEntry(
          date: day,
          kind: kind,
          change: change,
          balance: balance,
          what: what,
          detail: detail,
        ),
      ));
    }
    for (final (invoice, quantity)
        in _sales['$id'] ?? const <(StockRecord, num)>[]) {
      final day = stockDay(invoice['invoice_date'])!;
      final number = '${invoice['invoice_number'] ?? ''}'.trim();
      lines.add((
        day,
        1,
        '${invoice['created_at'] ?? ''}',
        (balance) => StockEntry(
          date: day,
          kind: 'sale',
          change: -quantity,
          balance: balance,
          what: number.isEmpty ? 'Sold' : 'Sold · $number',
          detail: '${invoice['customer_name'] ?? ''}'.trim(),
          invoiceId: '${invoice['id']}',
        ),
      ));
    }
    lines.sort((a, b) {
      final byDay = a.$1.compareTo(b.$1);
      if (byDay != 0) return byDay;
      final byRank = a.$2.compareTo(b.$2);
      return byRank != 0 ? byRank : a.$3.compareTo(b.$3);
    });
    num running = 0;
    return [
      for (final line in lines)
        () {
          final entry = line.$4(0);
          running = roundQty(running + entry.change);
          return line.$4(running);
        }(),
    ];
  }

  /// Each item's opening, added, sold, removed (by reason), adjusted and
  /// closing stock between [from] and [to] (either may be open).
  List<StockPeriod> period({DateTime? from, DateTime? to}) {
    final before = from?.subtract(const Duration(days: 1));
    bool inside(DateTime day) =>
        (from == null || !day.isBefore(from)) &&
        (to == null || !day.isAfter(to));
    return [
      for (final product in products)
        () {
          final id = '${product['id']}';
          final period = StockPeriod(product);
          period.opening = before == null ? 0 : balance(id, asOf: before);
          for (final movement in _movements[id] ?? const <StockRecord>[]) {
            final day = stockDay(movement['movement_date']);
            if (day == null || !inside(day)) continue;
            final quantity = _qty(movement['quantity']);
            switch ('${movement['kind']}') {
              // Opening stock set inside the dates starts the item off.
              case 'opening':
                period.opening = roundQty(period.opening + quantity);
              case 'stock_in':
                period.added = roundQty(period.added + quantity);
              case 'stock_out':
                final reason = stockOutReasonLabel(movement['reason']);
                period.removed[reason] = roundQty(
                  (period.removed[reason] ?? 0) - quantity,
                );
              default:
                period.adjusted = roundQty(period.adjusted + quantity);
            }
          }
          for (final (invoice, quantity)
              in _sales[id] ?? const <(StockRecord, num)>[]) {
            if (inside(stockDay(invoice['invoice_date'])!)) {
              period.sold = roundQty(period.sold + quantity);
            }
          }
          return period;
        }(),
    ];
  }

  static (String, String) _describe(StockRecord movement) {
    final note = '${movement['note'] ?? ''}'.trim();
    switch ('${movement['kind']}') {
      case 'opening':
        return ('Opening stock', note);
      case 'stock_in':
        final bill = '${movement['purchase_bill_no'] ?? ''}'.trim();
        final supplier = '${movement['supplier_name'] ?? ''}'.trim();
        return (
          bill.isEmpty ? 'Stock added' : 'Stock added · bill $bill',
          [supplier, note].where((part) => part.isNotEmpty).join(' · '),
        );
      case 'stock_out':
        final reason = '${movement['reason']}';
        final what = switch (reason) {
          'sample' => 'Sample given',
          'other' => 'Removed',
          _ => stockOutReasonLabel(reason),
        };
        return (what, note);
      default:
        final expected = num.tryParse('${movement['expected'] ?? ''}');
        final counted = num.tryParse('${movement['counted'] ?? ''}');
        return (
          'Stock count adjustment',
          [
            if (expected != null && counted != null)
              stockCountText(expected, counted),
            if (note.isNotEmpty) note,
          ].join(' · '),
        );
    }
  }
}

num _qty(Object? value) => num.tryParse('${value ?? ''}') ?? 0;

/// A stored date ("2026-12-20" or a timestamp) as a day.
DateTime? stockDay(Object? value) {
  final text = '${value ?? ''}';
  if (text.length < 10) return null;
  final day = DateTime.tryParse(text.substring(0, 10));
  return day == null ? null : DateTime(day.year, day.month, day.day);
}

/// Home's Needs attention, offline: what the server's `stock_alerts` gives.
List<Map<String, dynamic>> stockAlerts(StockLedger ledger) => [
  for (final product in ledger.needingAttention())
    {
      'id': product['id'],
      'name': product['name'],
      'uqc_code': product['uqc_code'],
      'low_stock_at': product['low_stock_at'],
      'in_stock': ledger.balance(product['id']),
    },
];
