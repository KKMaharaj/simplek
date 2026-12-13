part of 'main.dart';

// C11 (change request 13 Dec 2026): "View invoices for this item". Every
// invoice (or quotation) with the item, newest first, with a summary for the
// chosen filters: "12 invoices · 340 NOS sold · ₹61,200.00 from this item".
// The server (`item_documents`) pages, filters and adds up; deleted, draft
// and cancelled invoices are left out.

/// "12 invoices · 340 NOS sold · ₹61,200.00 from this item".
String itemDocumentsSummary({
  required String kind,
  required int count,
  required num quantity,
  required List<String> units,
  required Paise amount,
}) {
  final noun = kind == 'quotation' ? 'quotation' : 'invoice';
  final unit = units.length == 1 ? ' ${units.single}' : '';
  final verb = kind == 'quotation' ? 'quoted' : 'sold';
  return [
    '$count $noun${count == 1 ? '' : 's'}',
    '${plainQuantity(quantity)}$unit $verb',
    '${rupees(amount.inRupees)} ${kind == 'quotation' ? 'quoted for' : 'from'} '
        'this item',
  ].join(' · ');
}

class ItemDocumentsPage extends StatefulWidget {
  const ItemDocumentsPage({super.key, required this.product});

  /// The item: at least `id` and `name`.
  final Map<String, dynamic> product;

  @override
  State<ItemDocumentsPage> createState() => _ItemDocumentsPageState();
}

class _ItemDocumentsPageState extends State<ItemDocumentsPage> {
  static const _statuses = ['All', 'Unpaid', 'Partial', 'Paid'];

  late final PagedRows _rows = PagedRows(_fetch)..appending = true;
  final _search = TextEditingController();
  Timer? _searchTimer;
  String _kind = 'invoice';
  DatePeriod _period = DatePeriod.all;
  String? _customer;
  String _status = 'All';
  Map<String, dynamic> _summary = const {};

  @override
  void initState() {
    super.initState();
    _rows.addListener(_changed);
    invoiceChanges.addListener(_rows.restart);
    _rows.restart();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    invoiceChanges.removeListener(_rows.restart);
    _rows
      ..removeListener(_changed)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<PageResult> _fetch(int from, int to) async {
    final result = await Supabase.instance.client.rpc(
      'item_documents',
      params: {
        'p_product_id': widget.product['id'],
        'p_kind': _kind,
        'p_from': _period.fromDb,
        'p_to': _period.toDb,
        'p_customer': _customer,
        'p_status': _kind == 'invoice' && _status != 'All'
            ? _status.toLowerCase()
            : null,
        'p_search': _search.text.trim().isEmpty ? null : _search.text.trim(),
        'p_limit': to - from + 1,
        'p_offset': from,
      },
    );
    final map = Map<String, dynamic>.from(result as Map);
    _summary = map;
    return PageResult([
      for (final row in map['rows'] as List? ?? const [])
        Map<String, dynamic>.from(row as Map),
    ], (map['total'] as num?)?.toInt() ?? 0);
  }

  void _filtersChanged() => _rows.restart();

  Future<void> _open(Map<String, dynamic> row) async {
    final id = row['document_id']?.toString();
    if (id == null) return;
    if (_kind == 'invoice') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => InvoiceViewPage(invoiceId: id)),
      );
    } else {
      try {
        final quotation = await Supabase.instance.client
            .from('quotations')
            .select(
              'id, quotation_number, customer_name, quotation_date, valid_until, status, subtotal, tax_amount, total_amount, cgst_amount, sgst_amount, igst_amount, converted_invoice_id, terms, place_of_supply, description',
            )
            .eq('id', id)
            .single();
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => QuotationPreviewPage(quotation: quotation),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _connectionMessage(e, fallback: 'Unable to open the quotation.'),
            ),
          ),
        );
      }
    }
    if (mounted) await _rows.refresh();
  }

  Future<void> _pickCustomer() async {
    final names = [
      for (final name in _summary['customers'] as List? ?? const [])
        name.toString(),
    ];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: const Text('All customers'),
                trailing: _customer == null ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, ''),
              ),
              for (final name in names)
                ListTile(
                  title: Text(name),
                  trailing: _customer == name ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(sheet, name),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _customer = chosen.isEmpty ? null : chosen);
    _filtersChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = widget.product['name']?.toString() ?? 'Item';
    final list = _rows.rows;
    final loadingFirst = _rows.loading && list.isEmpty && _rows.error == null;
    final filtered =
        _period.preset != DatePreset.all ||
        _customer != null ||
        _status != 'All' ||
        _search.text.trim().isNotEmpty;
    final noun = _kind == 'invoice' ? 'invoices' : 'quotations';
    return Scaffold(
      appBar: _simplekAppBar(context, name),
      body: FormWidth(
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.extentAfter < 600) _rows.loadMore();
            return false;
          },
          child: RefreshIndicator(
            onRefresh: _rows.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'invoice', label: Text('Invoices')),
                    ButtonSegment(
                      value: 'quotation',
                      label: Text('Quotations'),
                    ),
                  ],
                  selected: {_kind},
                  showSelectedIcon: false,
                  onSelectionChanged: (choice) {
                    setState(() {
                      _kind = choice.single;
                      _summary = const {};
                    });
                    _filtersChanged();
                  },
                ),
                const SizedBox(height: 12),
                _ListSearch(
                  controller: _search,
                  hint: 'Search by number or customer',
                  onChanged: (_) {
                    _searchTimer?.cancel();
                    _searchTimer = Timer(
                      const Duration(milliseconds: 350),
                      _filtersChanged,
                    );
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                _PeriodButton(
                  period: _period,
                  onChanged: (period) {
                    setState(() => _period = period);
                    _filtersChanged();
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('item-documents-customer'),
                        onPressed: _pickCustomer,
                        icon: const Icon(Icons.person_outline),
                        label: Text(
                          _customer ?? 'All customers',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_customer != null) ...[
                      const SizedBox(width: 8),
                      SquareIconButton(
                        icon: Icons.close,
                        tooltip: 'Show all customers',
                        onPressed: () {
                          setState(() => _customer = null);
                          _filtersChanged();
                        },
                      ),
                    ],
                  ],
                ),
                if (_kind == 'invoice') ...[
                  const SizedBox(height: 10),
                  _FilterChips(
                    options: _statuses,
                    selected: _status,
                    onSelected: (status) {
                      setState(() => _status = status);
                      _filtersChanged();
                    },
                  ),
                ],
                const SizedBox(height: 12),
                if (_summary.isNotEmpty)
                  SectionCard(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      itemDocumentsSummary(
                        kind: _kind,
                        count: (_summary['total'] as num?)?.toInt() ?? 0,
                        quantity: (_summary['quantity'] as num?) ?? 0,
                        units: [
                          for (final unit
                              in _summary['units'] as List? ?? const [])
                            unit.toString(),
                        ],
                        amount: Paise.parse(_summary['amount']),
                      ),
                      key: const ValueKey('item-documents-summary'),
                      style: inter(
                        15,
                        FontWeight.w700,
                        theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (_rows.error != null && list.isEmpty)
                  _loadError(
                    _connectionMessage(
                      _rows.error!,
                      fallback: 'Unable to load.',
                    ),
                    _rows.refresh,
                  )
                else if (loadingFirst)
                  const SkeletonRows()
                else if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      filtered
                          ? 'No $noun with $name match these filters.'
                          : 'No $noun with $name yet.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                else ...[
                  RowGroup(children: [for (final row in list) _row(row)]),
                  if (_rows.hasMore)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: _rows.loading
                            ? const SizedBox.square(
                                dimension: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : TextButton(
                                onPressed: _rows.loadMore,
                                child: const Text('Show more'),
                              ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> row) {
    final unit = row['uqc_code']?.toString() ?? '';
    final quantity = [
      plainQuantity((row['quantity'] as num?) ?? 0),
      if (unit.isNotEmpty) unit,
    ].join(' ');
    final number = row['number']?.toString() ?? '-';
    final total = rupees(Paise.parse(row['document_total']).inRupees);
    return ListRowTile(
      leading: IconTile(
        _kind == 'invoice'
            ? Icons.receipt_long_outlined
            : Icons.request_quote_outlined,
        size: 40,
      ),
      title: '$number · ${row['customer_name'] ?? '-'}',
      subtitle:
          '${screenDate(parseStoredDate(row['document_date']))} · $quantity · '
          '${_kind == 'invoice' ? 'Invoice' : 'Quotation'} $total',
      trailingTop: Text(
        rupees(Paise.parse(row['line_amount']).inRupees),
        style: inter(
          15,
          FontWeight.w700,
          Theme.of(context).colorScheme.onSurface,
        ),
      ),
      trailingBottom: StatusChip(row['status']?.toString() ?? ''),
      onTap: () => _open(row),
    );
  }
}
