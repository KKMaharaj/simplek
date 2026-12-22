part of 'main.dart';

// Round 2, R14 (20 Dec 2026): Reports is a grouped list of reports with a
// search box, under a Summary card. Each report opens [ReportPage]: dates,
// search, summary tiles, a table (first column and totals fixed, sideways
// scrolling), rows that open the invoice or customer, and PDF / Excel /
// CSV export or Send to accountant. The numbers come from
// lib/reports/report_builders.dart over [ReportSource] (the server's
// `report_data`, or the phone's offline copy).

/// Loads [ReportData] once and keeps it until an invoice changes.
abstract final class ReportSource {
  static ReportData? _cached;
  static Future<ReportData>? _loading;
  static bool _listening = false;

  static Future<ReportData> load({bool fresh = false}) {
    if (!_listening) {
      _listening = true;
      invoiceChanges.addListener(() => _cached = null);
    }
    if (!fresh && _cached != null) return Future.value(_cached);
    return _loading ??= _fetch().whenComplete(() => _loading = null);
  }

  static Future<ReportData> _fetch() async {
    try {
      final result = await Supabase.instance.client
          .rpc('report_data')
          .timeout(const Duration(seconds: 40));
      OfflineSync.servedLocally.value = false;
      return _cached = ReportData.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      // Part O3: offline, the reports come from the phone's copy (deleted
      // invoices are not in it, so "Deleted invoices" shows none).
      final copy = OfflineSync.localFor(error);
      if (copy == null) rethrow;
      return ReportData(
        invoices: copy.rows('invoices').toList(),
        payments: copy.rows('payments').toList(),
        quotations: copy.rows('quotations').toList(),
        customers: copy.rows('customers').toList(),
        products: copy.rows('products').toList(),
        stockMovements: copy.rows('stock_movements').toList(),
      );
    }
  }
}

/// One report on the list.
class ReportDef {
  const ReportDef({
    required this.id,
    required this.group,
    required this.title,
    required this.description,
    this.build,
    this.gstOnly = false,
    this.needsCustomer = false,
    this.options = const [],
    this.open,
  });
  final String id;
  final String group;
  final String title;
  final String description;
  final ReportTable Function(ReportData data, ReportQuery query)? build;
  final bool gstOnly;

  /// The Customer statement asks for one customer.
  final bool needsCustomer;

  /// (value, label) of a switch such as Amount | Quantity.
  final List<(String, String)> options;

  /// A report with its own screen (GSTR-1, Tally, All data).
  final void Function(BuildContext context)? open;
}

List<ReportDef> reportDefs() => [
  const ReportDef(
    id: 'sale',
    group: 'Sales',
    title: 'Sale report',
    description: 'Every invoice: total sale and balance due',
    build: saleReport,
  ),
  const ReportDef(
    id: 'day-book',
    group: 'Sales',
    title: 'Day book',
    description: 'Each day: sales, money received and quotations',
    build: dayBook,
  ),
  const ReportDef(
    id: 'transactions',
    group: 'Sales',
    title: 'All transactions',
    description: 'Invoices, payments and quotations together',
    build: allTransactions,
  ),
  const ReportDef(
    id: 'payments-by-mode',
    group: 'Sales',
    title: 'Payments received by mode',
    description: 'Cash, UPI, Bank, Card, Cheque: amount, count and share',
    build: paymentsByMode,
  ),
  const ReportDef(
    id: 'dues',
    group: 'Sales',
    title: 'Dues with ageing',
    description: 'Who owes what: not yet due, 0–30, 31–60, 61–90, 90+ days',
    build: duesAgeing,
  ),
  const ReportDef(
    id: 'quotations',
    group: 'Sales',
    title: 'Quotations report',
    description: 'Open, accepted, expired and converted quotations',
    build: quotationsReport,
  ),
  const ReportDef(
    id: 'deleted',
    group: 'Sales',
    title: 'Deleted invoices',
    description: 'Invoices deleted, and when',
    build: deletedInvoices,
  ),
  const ReportDef(
    id: 'statement',
    group: 'Customers',
    title: 'Customer statement',
    description: 'Invoices, payments and running balance; share as a PDF',
    build: customerStatement,
    needsCustomer: true,
  ),
  const ReportDef(
    id: 'customers',
    group: 'Customers',
    title: 'All customers',
    description: 'Billed, paid, due now and last invoice',
    build: allCustomers,
  ),
  const ReportDef(
    id: 'sales-by-customer',
    group: 'Customers',
    title: 'Sales by customer',
    description: 'Invoices, taxable value, tax and total per customer',
    build: salesByCustomer,
  ),
  const ReportDef(
    id: 'items-by-customer',
    group: 'Customers',
    title: 'Items by customer',
    description: 'What each customer bought',
    build: itemsByCustomer,
  ),
  ReportDef(
    id: 'gstr1',
    group: 'GST',
    title: 'GSTR-1',
    description: 'B2B, B2C, HSN and documents issued; Excel, PDF and JSON',
    gstOnly: true,
    open: (context) => _openPage(context, const Gstr1Page()),
  ),
  const ReportDef(
    id: 'gstr3b',
    group: 'GST',
    title: 'GSTR-3B sales',
    description: '3.1 outward supplies; 3.2 inter-state to unregistered',
    build: gstr3bSales,
    gstOnly: true,
  ),
  const ReportDef(
    id: 'hsn',
    group: 'GST',
    title: 'HSN/SAC summary',
    description: 'B2B and B2C, by rate, with UQC and quantity',
    build: hsnSummary,
    gstOnly: true,
  ),
  const ReportDef(
    id: 'gst-rates',
    group: 'GST',
    title: 'GST rate-wise report',
    description: 'Taxable value and tax at each rate',
    build: gstRateWise,
    gstOnly: true,
  ),
  const ReportDef(
    id: 'documents',
    group: 'GST',
    title: 'Documents issued',
    description: 'Table 13: every invoice series, P1 and P2 included',
    build: documentsIssued,
    gstOnly: true,
  ),
  const ReportDef(
    id: 'states',
    group: 'GST',
    title: 'State-wise sales',
    description: 'Sales by place of supply',
    build: stateWiseSales,
    gstOnly: true,
  ),
  const ReportDef(
    id: 'items',
    group: 'Items',
    title: 'Item-wise sales',
    description: 'Quantity, taxable value, tax and total per item',
    build: itemWiseSales,
  ),
  const ReportDef(
    id: 'best-sellers',
    group: 'Items',
    title: 'Best sellers',
    description: 'Top 10 items by amount or by quantity',
    build: bestSellers,
    options: [('amount', 'By amount'), ('quantity', 'By quantity')],
  ),
  const ReportDef(
    id: 'items-by-customer-2',
    group: 'Items',
    title: 'Items by customer',
    description: 'What each customer bought',
    build: itemsByCustomer,
  ),
  // Round 2, R21: stock, in quantities only.
  const ReportDef(
    id: 'stock-summary',
    group: 'Stock',
    title: 'Stock summary',
    description: 'How much of each item is in stock',
    build: stockSummary,
  ),
  const ReportDef(
    id: 'stock-movement',
    group: 'Stock',
    title: 'Stock movement',
    description: 'Opening, added, sold, removed, count adjustments, closing',
    build: stockMovement,
  ),
  const ReportDef(
    id: 'low-stock',
    group: 'Stock',
    title: 'Low / out of stock',
    description: 'Items that are low, out of stock or below zero',
    build: lowStock,
  ),
  ReportDef(
    id: 'tally',
    group: 'Exports',
    title: 'Export for Tally',
    description: 'TallyPrime: sales and payments to import',
    open: (context) {
      if (!demoBlocked(context)) _openPage(context, const TallyExportPage());
    },
  ),
  ReportDef(
    id: 'all-data',
    group: 'Exports',
    title: 'All data to Excel',
    description: 'Invoices, items, payments, quotations, customers and items',
    open: (context) => exportAllData(context),
  ),
];

/// The Reports tab: a Summary card, a search box and the grouped list.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final _search = TextEditingController();
  Map<String, dynamic> _summary = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    invoiceChanges.addListener(_loadSummary);
    _loadSummary();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_loadSummary);
    _search.dispose();
    super.dispose();
  }

  /// This month's figures, as Home counts them.
  Future<void> _loadSummary() async {
    final now = DateTime.now();
    try {
      final totals = await _Totals.load(
        from: DateTime(now.year, now.month),
        to: DateTime(now.year, now.month + 1, 0),
      );
      final all = await _Totals.load();
      if (!mounted) return;
      setState(() {
        _summary = {
          'sales': totals.money('total_sales'),
          'collected': totals.money('collected'),
          'invoices': totals.values['invoice_count'] ?? 0,
          'to_collect': all.money('to_collect'),
        };
      });
    } catch (_) {
      // The list works without the summary.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gst = BusinessSettings.isGstRegistered.value;
    final term = _search.text.trim().toLowerCase();
    final defs = [
      for (final def in reportDefs())
        if ((!def.gstOnly || gst) &&
            (term.isEmpty ||
                def.title.toLowerCase().contains(term) ||
                def.description.toLowerCase().contains(term) ||
                def.group.toLowerCase().contains(term)))
          def,
    ];
    final groups = <String, List<ReportDef>>{};
    for (final def in defs) {
      groups.putIfAbsent(def.group, () => []).add(def);
    }
    Paise money(String key) =>
        _summary[key] is Paise ? _summary[key] as Paise : Paise.zero;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PageHeader(title: 'Reports'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionCard(
                            key: const ValueKey('reports-summary'),
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Summary, this month',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final (label, value) in [
                                      (
                                        'Sales',
                                        _loading
                                            ? '…'
                                            : rupees(money('sales').inRupees),
                                      ),
                                      (
                                        'Collected',
                                        _loading
                                            ? '…'
                                            : rupees(
                                                money('collected').inRupees,
                                              ),
                                      ),
                                      (
                                        'Invoices',
                                        _loading
                                            ? '…'
                                            : '${_summary['invoices']}',
                                      ),
                                      (
                                        'To collect (all)',
                                        _loading
                                            ? '…'
                                            : rupees(
                                                money('to_collect').inRupees,
                                              ),
                                      ),
                                    ])
                                      _SummaryFigure(
                                        label: label,
                                        value: value,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _ListSearch(
                            controller: _search,
                            hint: 'Search reports',
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          if (defs.isEmpty)
                            const EmptyState(
                              icon: Icons.search_off,
                              message: 'No report matches this search.',
                            ),
                          for (final MapEntry(key: group, value: list)
                              in groups.entries) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: SectionLabel(
                                group.toUpperCase(),
                                muted: true,
                              ),
                            ),
                            RowGroup(
                              children: [
                                for (final def in list)
                                  ListRowTile(
                                    key: ValueKey('report-${def.id}'),
                                    title: def.title,
                                    subtitle: def.description,
                                    showChevron: true,
                                    onTap: () => def.open != null
                                        ? def.open!(context)
                                        : _openPage(
                                            context,
                                            ReportPage(def: def),
                                          ),
                                  ),
                              ],
                            ),
                          ],
                          if (!gst && term.isEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'GST reports (GSTR-1, GSTR-3B, HSN) show once the '
                              'business is registered under GST.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryFigure extends StatelessWidget {
  const _SummaryFigure({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 140),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Text(
            value,
            style: inter(18, FontWeight.w800, theme.colorScheme.onSurface),
          ),
        ],
      ),
    );
  }
}

/// One report: dates, search, tiles, the table and exports.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.def, this.customer = ''});
  final ReportDef def;
  final String customer;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  static DatePeriod _lastPeriod = DatePeriod.of(DatePreset.thisMonth);

  late DatePeriod _period =
      widget.def.id == 'dues' ||
          widget.def.id == 'statement' ||
          widget.def.id == 'customers'
      ? DatePeriod.all
      : _lastPeriod;
  final _search = TextEditingController();
  late String _customer = widget.customer;
  late String _option = widget.def.options.isEmpty
      ? ''
      : widget.def.options.first.$1;
  ReportData? _data;
  Object? _error;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool fresh = false}) async {
    setState(() => _error = null);
    try {
      final data = await ReportSource.load(fresh: fresh);
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  ReportQuery get _query => ReportQuery(
    from: _period.from,
    to: _period.to,
    search: _search.text,
    customer: _customer,
    option: _option,
    today: DateUtils.dateOnly(DateTime.now()),
    businessState: BusinessSettings.profile.value['businessState'] ?? '',
  );

  ReportTable? get _table =>
      _data == null ? null : widget.def.build!(_data!, _query);

  Future<void> _chooseCustomer() async {
    final data = _data;
    if (data == null) return;
    final names =
        {
            for (final customer in data.customers)
              if (customer['is_active'] != false)
                '${customer['name'] ?? ''}'.trim(),
            for (final invoice in data.invoices)
              '${invoice['customer_name'] ?? ''}'.trim(),
          }.where((name) => name.isNotEmpty).toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CustomerFilterSheet(names: names),
    );
    if (chosen != null && mounted) setState(() => _customer = chosen);
  }

  Future<void> _export(String format) async {
    final table = _table;
    if (table == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final file = reportFile(
        table,
        format: format,
        period: _period,
        business: BusinessSettings.profile.value['name'] ?? '',
      );
      if (format == 'accountant') {
        await sendToAccountant(context, file, title: table.title);
      } else {
        await shareReportFile(file, text: '${table.title}: ${_period.label}.');
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export the report: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _open(ReportRow row) {
    if (row.invoiceId != null && row.invoiceId != 'null') {
      _openPage(context, InvoiceViewPage(invoiceId: row.invoiceId!));
    } else if (row.customer != null) {
      final customer = _data?.customers.firstWhere(
        (c) =>
            '${c['name'] ?? ''}'.trim().toLowerCase() ==
            row.customer!.trim().toLowerCase(),
        orElse: () => {'name': row.customer},
      );
      _openPage(context, CustomerHistoryPage(customer: customer!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final table = _table;
    return Scaffold(
      appBar: _simplekAppBar(
        context,
        widget.def.title,
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('report-export'),
            tooltip: 'Export',
            enabled: table != null && !_exporting,
            onSelected: _export,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pdf', child: Text('PDF')),
              PopupMenuItem(value: 'xlsx', child: Text('Excel (.xlsx)')),
              PopupMenuItem(value: 'csv', child: Text('CSV')),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'accountant',
                child: Text('Send to accountant (PDF)'),
              ),
            ],
            icon: _exporting
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.def.needsCustomer) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _ListFilterChip(
                        key: const ValueKey('report-customer'),
                        icon: Icons.person_outline,
                        label: _customer.isEmpty
                            ? 'Choose a customer'
                            : _customer,
                        active: _customer.isNotEmpty,
                        onTap: _chooseCustomer,
                        onClear: () => setState(() => _customer = ''),
                        clearTooltip: 'Clear the customer',
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _PeriodButton(
                    period: _period,
                    onChanged: (period) => setState(() {
                      _period = period;
                      _lastPeriod = period;
                    }),
                  ),
                  if (widget.def.options.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: [
                        for (final (value, label) in widget.def.options)
                          ButtonSegment(value: value, label: Text(label)),
                      ],
                      selected: {_option},
                      showSelectedIcon: false,
                      onSelectionChanged: (value) =>
                          setState(() => _option = value.first),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _ListSearch(
                    controller: _search,
                    hint: 'Search this report',
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
            if (_error != null && _data == null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: _loadError(
                  _connectionMessage(_error!, fallback: 'Unable to load.'),
                  () => _load(fresh: true),
                ),
              )
            else if (table == null)
              const Padding(padding: EdgeInsets.all(16), child: SkeletonRows())
            else ...[
              if (table.tiles.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (label, value) in table.tiles)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(label, style: theme.textTheme.bodySmall),
                              Text(value, style: theme.textTheme.titleSmall),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              for (final note in table.notes)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Text(note, style: theme.textTheme.bodySmall),
                ),
              Expanded(
                child: table.rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: EmptyState(
                          icon: Icons.insert_chart_outlined,
                          message: table.empty,
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(fresh: true),
                        child: ReportTableView(table: table, onTap: _open),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The text of one cell. Money is whole paise ([Paise] is an int at run
/// time), so the column's kind says how a number is shown.
String reportCellText(Object? value, ColumnKind kind) => switch (value) {
  null => '',
  DateTime date => screenDate(date),
  int paise when kind == ColumnKind.money => rupees(Paise(paise).inRupees),
  num number when kind == ColumnKind.percent => '${plainQuantity(number)}%',
  num number => plainQuantity(number),
  _ => '$value',
};

/// R14: a report table. The first column stays put and the rest scroll
/// sideways together (drag anywhere, or the bar under the header); the
/// header stays on top and the totals row at the bottom. Rows are as tall as
/// their tallest cell, so nothing is cut with "…".
class ReportTableView extends StatefulWidget {
  const ReportTableView({super.key, required this.table, this.onTap});
  final ReportTable table;
  final ValueChanged<ReportRow>? onTap;

  @override
  State<ReportTableView> createState() => _ReportTableViewState();
}

class _ReportTableViewState extends State<ReportTableView> {
  final _sideways = ScrollController();
  final _offset = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _sideways.addListener(() => _offset.value = _sideways.offset);
  }

  @override
  void dispose() {
    _sideways.dispose();
    _offset.dispose();
    super.dispose();
  }

  double _width(ReportColumn column) => switch (column.kind) {
    ColumnKind.money => 128,
    ColumnKind.number => 86,
    ColumnKind.percent => 76,
    ColumnKind.date => 112,
    ColumnKind.text => 170,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final table = widget.table;
    // Measured and drawn with the same style, line height included, so a
    // row is exactly as tall as its tallest cell.
    final base = DefaultTextStyle.of(context).style;
    final cellStyle = base.merge(
      inter(13.5, FontWeight.w500, theme.colorScheme.onSurface),
    );
    final boldStyle = base.merge(
      inter(13.5, FontWeight.w700, theme.colorScheme.onSurface),
    );
    final headStyle = base.merge(
      inter(12.5, FontWeight.w700, theme.colorScheme.onSurfaceVariant),
    );
    final scale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final firstWidth = constraints.maxWidth < 600 ? 136.0 : 230.0;
        final rest = table.columns.skip(1).toList();
        final widths = [for (final column in rest) _width(column)];
        final viewport = max(0.0, constraints.maxWidth - firstWidth - 1);
        // On a wide screen the columns share the free space (text columns
        // first), so nothing wraps that has room not to.
        final spare = viewport - widths.fold<double>(0, (a, b) => a + b);
        if (spare > 0 && widths.isNotEmpty) {
          final text = [
            for (var i = 0; i < rest.length; i++)
              if (!rest[i].numeric && rest[i].kind != ColumnKind.date) i,
          ];
          final share = text.isEmpty ? widths.length : text.length;
          for (var i = 0; i < widths.length; i++) {
            if (text.isEmpty || text.contains(i)) widths[i] += spare / share;
          }
        }
        final restWidth = widths.fold<double>(0, (a, b) => a + b);

        double heightOf(List<Object?> cells, TextStyle style) {
          var tallest = 0.0;
          for (var i = 0; i < table.columns.length; i++) {
            final text = reportCellText(
              i < cells.length ? cells[i] : null,
              table.columns[i].kind,
            );
            if (text.isEmpty) continue;
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scale,
            )..layout(maxWidth: (i == 0 ? firstWidth : widths[i - 1]) - 20);
            tallest = max(tallest, painter.height);
          }
          return max(44, (tallest + 20).ceilToDouble() + 1);
        }

        Widget cell(String text, double width, TextStyle style, bool numeric) =>
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              alignment: numeric ? Alignment.topRight : Alignment.topLeft,
              child: Text(
                text,
                textAlign: numeric ? TextAlign.right : TextAlign.left,
                style: style,
              ),
            );

        Widget line(
          List<Object?> cells,
          TextStyle style, {
          required double height,
          Color? color,
          VoidCallback? onTap,
          bool head = false,
          Key? key,
        }) {
          final first = cell(
            head
                ? table.columns.first.label
                : reportCellText(
                    cells.isEmpty ? null : cells.first,
                    table.columns.first.kind,
                  ),
            firstWidth,
            style,
            false,
          );
          final others = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < rest.length; i++)
                cell(
                  head
                      ? rest[i].label
                      : reportCellText(
                          i + 1 < cells.length ? cells[i + 1] : null,
                          rest[i].kind,
                        ),
                  widths[i],
                  style,
                  rest[i].numeric,
                ),
            ],
          );
          return Material(
            key: key,
            color: color ?? Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    first,
                    Container(
                      width: 1,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    Expanded(
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: 0,
                          maxWidth: double.infinity,
                          child: ValueListenableBuilder<double>(
                            valueListenable: _offset,
                            builder: (context, x, child) => Transform.translate(
                              offset: Offset(-x, 0),
                              child: child,
                            ),
                            child: others,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final headHeight = heightOf([
          for (final column in table.columns) column.label,
        ], headStyle);
        final heights = [
          for (final row in table.rows)
            heightOf(row.cells, row.bold ? boldStyle : cellStyle),
        ];
        final totals = table.totals;
        final headFill = dark ? SimplekColors.darkField : SimplekColors.page;
        return GestureDetector(
          onHorizontalDragUpdate: restWidth <= viewport
              ? null
              : (details) {
                  final next = (_sideways.offset - details.delta.dx).clamp(
                    0.0,
                    _sideways.position.maxScrollExtent,
                  );
                  _sideways.jumpTo(next);
                },
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                line(
                  const [],
                  headStyle,
                  height: headHeight,
                  color: headFill,
                  head: true,
                ),
                // The sideways bar: drag it (or the table) to see more.
                if (restWidth > viewport)
                  Row(
                    children: [
                      SizedBox(width: firstWidth + 1),
                      Expanded(
                        child: Scrollbar(
                          controller: _sideways,
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            controller: _sideways,
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(width: restWidth, height: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: table.rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final row = table.rows[index];
                      final opens =
                          (row.invoiceId != null && row.invoiceId != 'null') ||
                          row.customer != null;
                      return line(
                        row.cells,
                        row.bold ? boldStyle : cellStyle,
                        height: heights[index],
                        key: ValueKey('report-row-$index'),
                        onTap: opens && widget.onTap != null
                            ? () => widget.onTap!(row)
                            : null,
                      );
                    },
                  ),
                ),
                if (totals != null) ...[
                  const Divider(height: 1),
                  line(
                    totals,
                    boldStyle,
                    height: heightOf(totals, boldStyle),
                    color: headFill,
                    key: const ValueKey('report-totals'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A report as a file.
class ReportFile {
  const ReportFile(this.bytes, this.filename, this.mimeType);
  final List<int> bytes;
  final String filename;
  final String mimeType;
}

String _slug(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_|_$'), '');

/// The lines above every export: the report, business, dates and when.
List<String> reportHeading(
  ReportTable table,
  DatePeriod period,
  String business,
) {
  final now = DateTime.now();
  return [
    table.title,
    'Business: $business',
    'Dates: ${period.label}',
    'Made with Simplek on ${screenDate(now)}, '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
    ...table.notes,
  ];
}

/// A cell for Excel and CSV: numbers stay numbers (rupees, not paise).
Object? reportExportValue(Object? value, ColumnKind kind) => switch (value) {
  int paise when kind == ColumnKind.money => Paise(paise).inRupees,
  DateTime date => DatePeriod.dbDate(date),
  _ => value,
};

ReportFile reportFile(
  ReportTable table, {
  required String format,
  required DatePeriod period,
  required String business,
}) {
  final heading = reportHeading(table, period, business);
  final name = 'simplek_${_slug(table.title)}_${_slug(period.label)}';
  final headers = [for (final column in table.columns) column.label];
  final rows = [
    for (final row in table.rows) row.cells,
    if (table.totals != null) table.totals!,
  ];
  // Each row as export values, one per column.
  List<Object?> values(List<Object?> row) => [
    for (var i = 0; i < table.columns.length; i++)
      reportExportValue(i < row.length ? row[i] : null, table.columns[i].kind),
  ];
  switch (format) {
    case 'csv':
      String quote(Object? value) =>
          '"${'${value ?? ''}'.replaceAll('"', '""')}"';
      final lines = [
        for (final line in heading) quote(line),
        '',
        headers.map(quote).join(','),
        for (final row in rows) values(row).map(quote).join(','),
      ];
      return ReportFile(
        utf8.encode('﻿${lines.join('\r\n')}'),
        '$name.csv',
        'text/csv',
      );
    case 'xlsx':
      final workbook = xlsx.Excel.createExcel();
      final clean = table.title.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
      final sheetName = clean.length > 30 ? clean.substring(0, 30) : clean;
      final sheet = workbook[sheetName];
      for (final line in heading) {
        sheet.appendRow([xlsx.TextCellValue(line)]);
      }
      sheet.appendRow([xlsx.TextCellValue('')]);
      sheet.appendRow([for (final h in headers) xlsx.TextCellValue(h)]);
      for (final row in rows) {
        sheet.appendRow([
          for (final value in values(row))
            switch (value) {
              final num number => xlsx.DoubleCellValue(number.toDouble()),
              null => xlsx.TextCellValue(''),
              final other => xlsx.TextCellValue('$other'),
            },
        ]);
      }
      if (workbook.sheets.length > 1 && workbook.sheets.containsKey('Sheet1')) {
        workbook.delete('Sheet1');
      }
      final bytes = workbook.encode();
      if (bytes == null) throw StateError('Unable to create the Excel file.');
      return ReportFile(
        bytes,
        '$name.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
    default:
      final document = pw.Document();
      final wide = table.columns.length > 5;
      document.addPage(
        pw.MultiPage(
          pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
          build: (_) => [
            pw.Text(
              heading.first,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final line in heading.skip(1))
              pw.Text(line, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: [
                for (final row in rows)
                  [
                    for (var i = 0; i < table.columns.length; i++)
                      reportCellText(
                        i < row.length ? row[i] : null,
                        table.columns[i].kind,
                      ).replaceAll('₹', 'Rs. '),
                  ],
              ],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignments: {
                for (var i = 0; i < table.columns.length; i++)
                  i: table.columns[i].numeric
                      ? pw.Alignment.centerRight
                      : pw.Alignment.centerLeft,
              },
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
            ),
          ],
        ),
      );
      return ReportFile(
        // Saved later by the caller.
        const [],
        '$name.pdf',
        'application/pdf',
      ).._pdf = document;
  }
}

extension on ReportFile {
  static final _documents = Expando<pw.Document>();
  set _pdf(pw.Document document) => _documents[this] = document;
  pw.Document? get _pdf => _documents[this];
}

Future<List<int>> _bytesOf(ReportFile file) async =>
    file._pdf == null ? file.bytes : await file._pdf!.save();

Future<XFile> _xfileOf(ReportFile file) async {
  final bytes = await _bytesOf(file);
  return kIsWeb
      ? XFile.fromData(
          Uint8List.fromList(bytes),
          name: file.filename,
          mimeType: file.mimeType,
        )
      : XFile(
          await writeTempFile(file.filename, bytes),
          mimeType: file.mimeType,
        );
}

Future<void> shareReportFile(ReportFile file, {required String text}) async {
  await SharePlus.instance.share(
    ShareParams(
      subject: 'Simplek report',
      text: text,
      files: [await _xfileOf(file)],
    ),
  );
}

/// Send to accountant: the report as a PDF to share, addressed to the
/// accountants added in More → Accountant access (their email is copied, so
/// it can be pasted in the email app).
Future<void> sendToAccountant(
  BuildContext context,
  ReportFile file, {
  required String title,
}) async {
  if (demoBlocked(context)) return;
  var emails = <String>[];
  try {
    emails = [
      for (final row in await AccountantInvites.mine())
        if ('${row['accountant_email'] ?? ''}'.trim().isNotEmpty &&
            row['removed_at'] == null)
          '${row['accountant_email']}'.trim(),
    ];
  } catch (_) {
    // Shared without an address.
  }
  if (!context.mounted) return;
  if (emails.isNotEmpty) {
    await Clipboard.setData(ClipboardData(text: emails.join(', ')));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Your accountant\'s email (${emails.join(', ')}) is copied. Choose '
          'your email app and paste it in "To".',
        ),
      ),
    );
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No accountant added yet (More → Accountant access). Choose how to '
          'send the file.',
        ),
      ),
    );
  }
  await SharePlus.instance.share(
    ShareParams(
      subject:
          '$title from ${BusinessSettings.profile.value['name'] ?? 'Simplek'}',
      text: emails.isEmpty
          ? '$title, made with Simplek.'
          : 'For ${emails.join(', ')}: $title, made with Simplek.',
      files: [await _xfileOf(file)],
    ),
  );
}

/// All data to Excel: one workbook with every invoice, item, payment,
/// quotation, customer and item.
Future<void> exportAllData(BuildContext context) async {
  if (demoBlocked(context)) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(content: Text('Making the Excel file…')),
  );
  try {
    final data = await ReportSource.load(fresh: true);
    final workbook = xlsx.Excel.createExcel();
    void sheet(
      String name,
      List<Map<String, dynamic>> rows,
      List<String> keys,
    ) {
      final page = workbook[name];
      page.appendRow([for (final key in keys) xlsx.TextCellValue(key)]);
      for (final row in rows) {
        page.appendRow([
          for (final key in keys)
            switch (row[key]) {
              final num number => xlsx.DoubleCellValue(number.toDouble()),
              null => xlsx.TextCellValue(''),
              final other => xlsx.TextCellValue('$other'),
            },
        ]);
      }
    }

    final live = [
      for (final invoice in data.invoices)
        if (invoice['deleted_at'] == null) invoice,
    ];
    sheet('Invoices', live, const [
      'invoice_number',
      'invoice_date',
      'due_date',
      'customer_name',
      'customer_gstin',
      'place_of_supply',
      'status',
      'subtotal',
      'cgst_amount',
      'sgst_amount',
      'igst_amount',
      'tax_amount',
      'total_amount',
      'paid_amount',
      'balance_amount',
    ]);
    sheet(
      'Invoice items',
      [
        for (final invoice in live)
          for (final item in (invoice['items'] as List? ?? const []))
            {
              'invoice_number': invoice['invoice_number'],
              ...Map<String, dynamic>.from(item as Map),
            },
      ],
      const [
        'invoice_number',
        'item_name',
        'quantity',
        'uqc_code',
        'rate',
        'gst_rate',
        'taxable_amount',
        'tax_amount',
        'total_amount',
      ],
    );
    sheet(
      'Payments',
      [
        for (final payment in data.payments)
          {
            'invoice_number': data.invoiceOf(
              payment['invoice_id'],
            )?['invoice_number'],
            ...payment,
          },
      ],
      const [
        'invoice_number',
        'payment_date',
        'amount',
        'payment_method',
        'reference_number',
        'notes',
      ],
    );
    sheet('Quotations', data.quotations, const [
      'quotation_number',
      'quotation_date',
      'valid_until',
      'customer_name',
      'status',
      'subtotal',
      'tax_amount',
      'total_amount',
    ]);
    sheet('Customers', data.customers, const [
      'name',
      'phone',
      'email',
      'gstin',
      'address',
      'state',
    ]);
    sheet('Items', data.products, const [
      'name',
      'product_type',
      'hsn_sac_code',
      'uqc_code',
      'selling_price',
      'gst_rate',
    ]);
    if (workbook.sheets.containsKey('Sheet1')) workbook.delete('Sheet1');
    final bytes = workbook.encode();
    if (bytes == null) throw StateError('Unable to create the Excel file.');
    final now = DateTime.now();
    await shareReportFile(
      ReportFile(
        bytes,
        'simplek_all_data_${DatePeriod.dbDate(now)}.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ),
      text: 'All Simplek data, ${screenDate(now)}.',
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Unable to make the Excel file: $error')),
    );
  }
}

/// R15: GSTR-1 for a month or a quarter: the Sale and Credit notes tabs,
/// checks with Fix links, and Excel, PDF and (beta) JSON downloads for GST
/// portal → Returns → GSTR-1 → Prepare Offline → Upload.
class Gstr1Page extends StatefulWidget {
  const Gstr1Page({super.key});

  @override
  State<Gstr1Page> createState() => _Gstr1PageState();
}

class _Gstr1PageState extends State<Gstr1Page> {
  // The last month, the one usually being filed.
  static bool _quarterly = false;
  static DateTime _month = () {
    final now = DateTime.now();
    return DateTime(now.year, now.month - 1);
  }();
  static bool _exempt = false;
  static bool _sentInIff = false;

  final _search = TextEditingController();
  ReportData? _data;
  Object? _error;
  bool _exporting = false;
  bool _creditNotes = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool fresh = false}) async {
    setState(() => _error = null);
    try {
      final data = await ReportSource.load(fresh: fresh);
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// The quarter (1 = April to June) holding [_month], and its year.
  (int, int) get _quarter {
    final fy = _month.month >= 4 ? _month.year : _month.year - 1;
    final quarter = _month.month >= 4 ? (_month.month - 4) ~/ 3 + 1 : 4;
    return (fy, quarter);
  }

  Gstr1Period get _period {
    if (!_quarterly) return Gstr1Period.month(_month.year, _month.month);
    final (fy, quarter) = _quarter;
    return Gstr1Period.quarter(fy, quarter);
  }

  void _step(int by) => setState(() {
    _month = DateTime(_month.year, _month.month + (_quarterly ? 3 * by : by));
  });

  Gstr1? get _gstr1 => _data == null
      ? null
      : Gstr1(
          _data!,
          _period,
          Gstr1Options(
            gstin: BusinessSettings.profile.value['gstin'] ?? '',
            businessState:
                BusinessSettings.profile.value['businessState'] ?? '',
            nonGstAsExempt: _exempt,
            above5Crore: BusinessSettings.turnoverAbove5Crore.value,
            b2bSentInIff: _quarterly && _sentInIff,
          ),
        );

  Future<void> _fix(Gstr1Issue issue) async {
    if (issue.business) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const BusinessSettingsPage()),
      );
    } else if (issue.productId != null) {
      final product = _data?.products.firstWhere(
        (p) => '${p['id']}' == issue.productId,
        orElse: () => const {},
      );
      if (product == null || product.isEmpty) return;
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => AddProductPage(product: product),
        ),
      );
    } else if (issue.invoiceId != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => InvoiceViewPage(invoiceId: issue.invoiceId!),
        ),
      );
    }
    if (mounted) await _load(fresh: true);
  }

  void _showIssues(List<Gstr1Issue> issues) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                'Check before you download',
                style: Theme.of(sheet).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final (index, issue) in issues.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(issue.message)),
                      const SizedBox(width: 8),
                      TextButton(
                        key: ValueKey('gstr1-fix-$index'),
                        onPressed: () {
                          Navigator.pop(sheet);
                          _fix(issue);
                        },
                        child: const Text('Fix'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _download(String format) async {
    if (demoBlocked(context)) return;
    final gstr1 = _gstr1;
    if (gstr1 == null || _exporting) return;
    final json = format == 'json' || format == 'iff';
    if (json && gstr1.issues.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Some things need checking'),
          content: Text(
            '${gstr1.issues.length} thing${gstr1.issues.length == 1 ? '' : 's'} '
            'may make the GST portal reject the file. Download it anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Check first'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Download'),
            ),
          ],
        ),
      );
      if (go != true) {
        if (go == false && mounted) _showIssues(gstr1.issues);
        return;
      }
    }
    setState(() => _exporting = true);
    try {
      final period = DatePeriod.of(
        DatePreset.custom,
        custom: DateTimeRange(start: gstr1.period.from, end: gstr1.period.to),
      );
      if (json) {
        final iff = format == 'iff';
        final file = ReportFile(
          utf8.encode(jsonEncode(gstr1.json(iff: iff))),
          '${iff ? 'IFF' : 'GSTR1'}_${gstr1.options.gstin.toUpperCase()}_${gstr1.period.fp}.json',
          'application/json',
        );
        await shareReportFile(
          file,
          text:
              '${iff ? 'IFF' : 'GSTR-1'} ${gstr1.period.label} (beta). Upload: GST '
              'portal → Returns → GSTR-1 → Prepare Offline → Upload.',
        );
      } else {
        final table = gstr1.table();
        await shareReportFile(
          reportFile(
            table,
            format: format,
            period: period,
            business: BusinessSettings.profile.value['name'] ?? '',
          ),
          text: '${table.title}.',
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to make the file: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gstr1 = _gstr1;
    final period = _period;
    final table = gstr1?.table(search: _search.text);
    return Scaffold(
      appBar: _simplekAppBar(
        context,
        'GSTR-1',
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('gstr1-download'),
            tooltip: 'Download',
            enabled: gstr1 != null && !_exporting,
            onSelected: _download,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'json',
                child: Text('JSON for the GST portal (beta)'),
              ),
              if (period.iffAllowed)
                const PopupMenuItem(
                  value: 'iff',
                  child: Text('IFF JSON, B2B only (beta)'),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'xlsx', child: Text('Excel (.xlsx)')),
              const PopupMenuItem(value: 'pdf', child: Text('PDF')),
              const PopupMenuItem(value: 'csv', child: Text('CSV')),
            ],
            icon: _exporting
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            // A short screen scrolls as one page, so the table keeps room.
            final scroll = box.maxHeight < 900;
            Widget fill(Widget child) => scroll
                ? SizedBox(height: max(420.0, box.maxHeight - 80), child: child)
                : Expanded(child: child);
            final kids = <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      key: const ValueKey('gstr1-frequency'),
                      segments: const [
                        ButtonSegment(value: false, label: Text('Month')),
                        ButtonSegment(
                          value: true,
                          label: Text('Quarter (QRMP)'),
                        ),
                      ],
                      selected: {_quarterly},
                      showSelectedIcon: false,
                      onSelectionChanged: (value) =>
                          setState(() => _quarterly = value.first),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SquareIconButton(
                          icon: Icons.chevron_left,
                          tooltip: _quarterly
                              ? 'Previous quarter'
                              : 'Previous month',
                          onPressed: () => _step(-1),
                        ),
                        Expanded(
                          child: Text(
                            period.label,
                            key: const ValueKey('gstr1-period'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        SquareIconButton(
                          icon: Icons.chevron_right,
                          tooltip: _quarterly ? 'Next quarter' : 'Next month',
                          onPressed: () => _step(1),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      key: const ValueKey('gstr1-exempt'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Treat non-GST items as exempt'),
                      subtitle: const Text(
                        'Items at 0% go in as exempt, not as non-GST supplies.',
                      ),
                      value: _exempt,
                      onChanged: (value) => setState(() => _exempt = value),
                    ),
                    if (_quarterly)
                      SwitchListTile(
                        key: const ValueKey('gstr1-iff-sent'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'B2B of the first two months sent in IFF',
                        ),
                        subtitle: const Text(
                          'Leaves those invoices out of this file.',
                        ),
                        value: _sentInIff,
                        onChanged: (value) =>
                            setState(() => _sentInIff = value),
                      ),
                    Container(
                      key: const ValueKey('gstr1-beta'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'The JSON file is in beta until it has been tested on the '
                        'GST portal. Check it with your accountant before you file.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      key: const ValueKey('gstr1-tabs'),
                      segments: const [
                        ButtonSegment(value: false, label: Text('Sale')),
                        ButtonSegment(value: true, label: Text('Credit notes')),
                      ],
                      selected: {_creditNotes},
                      showSelectedIcon: false,
                      onSelectionChanged: (value) =>
                          setState(() => _creditNotes = value.first),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              if (_error != null && _data == null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: _loadError(
                    _connectionMessage(_error!, fallback: 'Unable to load.'),
                    () => _load(fresh: true),
                  ),
                )
              else if (gstr1 == null || table == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: SkeletonRows(),
                )
              else if (_creditNotes)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message:
                        'No credit notes. They will show here once Simplek can '
                        'make them.',
                  ),
                )
              else ...[
                if (gstr1.issues.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: OutlinedButton.icon(
                      key: const ValueKey('gstr1-issues'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SimplekColors.dangerFor(
                          theme.brightness == Brightness.dark,
                        ),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.all(12),
                      ),
                      onPressed: () => _showIssues(gstr1.issues),
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: Text(
                        '${gstr1.issues.length} thing${gstr1.issues.length == 1 ? '' : 's'} '
                        'to check before you download',
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _ListSearch(
                    controller: _search,
                    hint: 'Search GSTIN or name',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                fill(
                  table.rows.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: EmptyState(
                            icon: Icons.insert_chart_outlined,
                            message: table.empty,
                          ),
                        )
                      : ReportTableView(
                          table: table,
                          onTap: (row) => _openPage(
                            context,
                            InvoiceViewPage(invoiceId: row.invoiceId!),
                          ),
                        ),
                ),
              ],
            ];
            return scroll
                ? ListView(children: kids)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: kids,
                  );
          },
        ),
      ),
    );
  }
}
