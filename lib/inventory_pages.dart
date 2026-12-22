part of 'main.dart';

// Round 2, R21 (20 Dec 2026): simple stock, with no purchase accounting.
// The Inventory tab on the Items page, an item's stock history, Add stock,
// Remove stock and Stock count. Stock is worked out from the movements and
// the invoices (lib/stock/stock_ledger.dart, over the Reports data, so it
// works the same offline from the phone's copy). Accountants only view.

/// The stock of every item that tracks it.
Future<StockLedger> loadStock({bool fresh = false}) async =>
    (await ReportSource.load(fresh: fresh)).stock;

Color stockStateColor(StockState state, bool dark) => switch (state) {
  StockState.ok => dark ? SimplekColors.sky : SimplekColors.skyText,
  StockState.low =>
    dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText,
  StockState.out || StockState.belowZero => SimplekColors.dangerFor(dark),
};

/// "12 KGS", or "12" for an item with no unit.
String stockWithUnit(num quantity, Map<String, dynamic>? product) {
  final unit = '${product?['uqc_code'] ?? ''}'.trim();
  return unit.isEmpty ? stockQty(quantity) : '${stockQty(quantity)} $unit';
}

/// "● Low", "● Out of stock", "● Below zero": coloured text with a dot,
/// like the invoice states.
class StockStateText extends StatelessWidget {
  const StockStateText(this.state, {super.key});
  final StockState state;

  @override
  Widget build(BuildContext context) {
    final color = stockStateColor(
      state,
      Theme.of(context).brightness == Brightness.dark,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '● ',
            style: TextStyle(fontSize: 10, color: color),
          ),
          TextSpan(text: stockStateLabel(state)),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      style: inter(12.5, FontWeight.w600, color),
    );
  }
}

/// Saves one stock row: online, or on the phone and uploaded later.
Future<void> saveStockMovement(
  Map<String, dynamic> row, {
  String? editingId,
}) async {
  final client = Supabase.instance.client;
  try {
    if (editingId != null) {
      await client.from('stock_movements').update(row).eq('id', editingId);
    } else {
      await client.from('stock_movements').insert(row);
    }
  } catch (error) {
    if (error is PostgrestException || error is AuthException) rethrow;
    final local = await OfflineWrites.saveRecord(
      'stock_movements',
      row,
      editingId: editingId,
    );
    if (local == null) throw const _NotSavedOffline();
  }
  invoiceChanges.value++;
}

/// A new stock row for [productId], with its own id (so phones offline
/// never overwrite each other).
Map<String, dynamic> newStockRow({
  required Object? productId,
  required String kind,
  required num quantity,
  required DateTime date,
}) => {
  'id': const Uuid().v4(),
  'user_id': Supabase.instance.client.auth.currentUser?.id,
  'product_id': '$productId',
  'kind': kind,
  'quantity': roundQty(quantity),
  'movement_date': DatePeriod.dbDate(date),
};

num? _typedQty(String text) {
  final value = num.tryParse(text.trim().replaceAll(',', ''));
  return value == null ? null : roundQty(value);
}

String? _positiveQty(String? text) {
  final value = _typedQty(text ?? '');
  if (value == null) return 'Enter the quantity';
  if (value <= 0) return 'Enter a quantity above 0';
  return null;
}

Future<DateTime?> _pickStockDate(BuildContext context, DateTime current) =>
    showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2017),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );

// ---------------------------------------------------------------------------
// The Inventory tab.

class InventoryView extends StatefulWidget {
  const InventoryView({super.key});

  @override
  State<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<InventoryView> {
  static const _filters = ['All', 'Low', 'Out of stock', 'Below zero'];
  final _search = TextEditingController();
  String _filter = 'All';
  StockLedger? _stock;
  Object? _error;

  @override
  void initState() {
    super.initState();
    invoiceChanges.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final stock = await loadStock();
      if (mounted) {
        setState(() {
          _stock = stock;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  bool _shown(StockLedger stock, Map<String, dynamic> product) {
    final term = _search.text.trim().toLowerCase();
    if (term.isNotEmpty &&
        !'${product['name'] ?? ''} ${product['uqc_code'] ?? ''}'
            .toLowerCase()
            .contains(term)) {
      return false;
    }
    final state = stock.state(product['id']);
    return switch (_filter) {
      'Low' => state == StockState.low,
      'Out of stock' => state == StockState.out,
      'Below zero' => state == StockState.belowZero,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final stock = _stock;
    if (stock == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: EmptyState(
                icon: Icons.cloud_off_outlined,
                message: 'Could not load the stock. ${stockError(_error!)}',
                actionLabel: 'Try again',
                onAction: _load,
              ),
            );
    }
    final products = stock.products;
    final shown = [
      for (final product in products)
        if (_shown(stock, product)) product,
    ];
    return RefreshIndicator(
      onRefresh: () async {
        await loadStock(fresh: true);
        await _load();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          _ListSearch(
            controller: _search,
            hint: 'Search items',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          _FilterChips(
            options: _filters,
            selected: _filter,
            onSelected: (value) => setState(() => _filter = value),
          ),
          const SizedBox(height: 12),
          if (!BusinessAccess.readOnly && products.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('inventory-add-stock'),
                  onPressed: () => openStockForm(context, 'stock_in'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add stock'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('inventory-remove-stock'),
                  onPressed: () => openStockForm(context, 'stock_out'),
                  icon: const Icon(Icons.remove),
                  label: const Text('Remove stock'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('inventory-count'),
                  onPressed: () => _openPage(context, const StockCountPage()),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Stock count'),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (products.isEmpty)
            const EmptyState(
              icon: Icons.inventory_outlined,
              message:
                  'No items track stock yet. Open a product, turn on Track '
                  'stock and enter its opening stock.',
            )
          else if (shown.isEmpty)
            const EmptyState(
              icon: Icons.inventory_outlined,
              message: 'No items match this search or filter.',
            )
          else
            RowGroup(
              children: [
                for (final product in shown)
                  () {
                    final state = stock.state(product['id']);
                    final low = num.tryParse(
                      '${product['low_stock_at'] ?? ''}',
                    );
                    return ListRowTile(
                      key: ValueKey('inventory-${product['id']}'),
                      title: '${product['name'] ?? 'Unnamed item'}',
                      subtitle: low == null
                          ? 'No low stock alert'
                          : 'Low stock alert at ${stockWithUnit(low, product)}',
                      trailingTop: Text(
                        stockWithUnit(stock.balance(product['id']), product),
                        style: inter(
                          15,
                          FontWeight.w700,
                          state == StockState.ok
                              ? Theme.of(context).colorScheme.onSurface
                              : stockStateColor(
                                  state,
                                  Theme.of(context).brightness ==
                                      Brightness.dark,
                                ),
                        ),
                      ),
                      trailingBottom: state == StockState.ok
                          ? null
                          : StockStateText(state),
                      showChevron: true,
                      onTap: () => _openPage(
                        context,
                        StockHistoryPage(productId: '${product['id']}'),
                      ),
                    );
                  }(),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One item's stock and history.

class StockHistoryPage extends StatefulWidget {
  const StockHistoryPage({super.key, required this.productId});
  final String productId;

  @override
  State<StockHistoryPage> createState() => _StockHistoryPageState();
}

class _StockHistoryPageState extends State<StockHistoryPage> {
  StockLedger? _stock;
  Object? _error;

  @override
  void initState() {
    super.initState();
    invoiceChanges.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final stock = await loadStock();
      if (mounted) setState(() => _stock = stock);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final stock = _stock;
    final product = stock?.product(widget.productId);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          product == null ? 'Stock' : '${product['name']}',
          maxLines: 2,
        ),
      ),
      body: stock == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(stockError(_error!)),
            )
          : product == null
          ? const Center(
              child: EmptyState(
                icon: Icons.inventory_outlined,
                message: 'This item no longer tracks stock.',
              ),
            )
          : () {
              final state = stock.state(product['id']);
              final history = stock.history(product['id']).reversed.toList();
              final low = num.tryParse('${product['low_stock_at'] ?? ''}');
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('In stock', style: theme.textTheme.bodyMedium),
                        const SizedBox(height: 4),
                        Text(
                          stockWithUnit(stock.balance(product['id']), product),
                          key: const ValueKey('stock-in-stock'),
                          style: inter(
                            28,
                            FontWeight.w800,
                            state == StockState.ok
                                ? theme.colorScheme.onSurface
                                : stockStateColor(state, dark),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            if (state != StockState.ok) StockStateText(state),
                            Text(
                              low == null
                                  ? 'No low stock alert'
                                  : 'Low stock alert at '
                                        '${stockWithUnit(low, product)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                        if (!BusinessAccess.readOnly) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                key: const ValueKey('stock-add'),
                                onPressed: () => openStockForm(
                                  context,
                                  'stock_in',
                                  productId: widget.productId,
                                ),
                                icon: const Icon(Icons.add),
                                label: const Text('Add stock'),
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey('stock-remove'),
                                onPressed: () => openStockForm(
                                  context,
                                  'stock_out',
                                  productId: widget.productId,
                                ),
                                icon: const Icon(Icons.remove),
                                label: const Text('Remove stock'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('History', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  RowGroup(
                    children: [
                      for (final line in history)
                        ListRowTile(
                          title: line.what,
                          subtitle: [
                            screenDate(line.date),
                            if (line.detail.isNotEmpty) line.detail,
                          ].join(' · '),
                          trailingTop: Text(
                            stockChange(line.change),
                            style: inter(
                              15,
                              FontWeight.w700,
                              line.change < 0
                                  ? (dark
                                        ? SimplekColors.orangeOnDark
                                        : SimplekColors.orangeText)
                                  : (dark
                                        ? SimplekColors.sky
                                        : SimplekColors.skyText),
                            ),
                          ),
                          trailingBottom: Text(
                            'Stock ${stockQty(line.balance)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          showChevron: line.invoiceId != null,
                          onTap: line.invoiceId == null
                              ? null
                              : () => _openPage(
                                  context,
                                  InvoiceViewPage(invoiceId: line.invoiceId!),
                                ),
                        ),
                    ],
                  ),
                ],
              );
            }(),
    );
  }
}

// ---------------------------------------------------------------------------
// Add stock and Remove stock.

/// Opens Add stock ('stock_in') or Remove stock ('stock_out'), for one item
/// or with an item to choose.
Future<void> openStockForm(
  BuildContext context,
  String kind, {
  String? productId,
}) async {
  if (BusinessAccess.readOnly) return;
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => StockFormPage(kind: kind, productId: productId),
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(kind == 'stock_in' ? 'Stock added.' : 'Stock removed.'),
      ),
    );
  }
}

class StockFormPage extends StatefulWidget {
  const StockFormPage({super.key, required this.kind, this.productId});

  /// 'stock_in' (Add stock) or 'stock_out' (Remove stock).
  final String kind;
  final String? productId;

  @override
  State<StockFormPage> createState() => _StockFormPageState();
}

class _StockFormPageState extends State<StockFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  final _supplier = TextEditingController();
  final _bill = TextEditingController();
  final _value = TextEditingController();
  late String? _productId = widget.productId;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  DateTime? _purchaseDate;
  String _reason = 'damaged';
  StockLedger? _stock;
  bool _saving = false;

  bool get _adding => widget.kind == 'stock_in';

  @override
  void initState() {
    super.initState();
    loadStock().then((stock) {
      if (mounted) setState(() => _stock = stock);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final controller in [_quantity, _note, _supplier, _bill, _value]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _snapshot() => [
    _productId,
    _quantity.text,
    _note.text,
    _supplier.text,
    _bill.text,
    _value.text,
    _reason,
  ].join('\u0001');

  late final String _baseline = _snapshot();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _productId == null) return;
    setState(() => _saving = true);
    final quantity = _typedQty(_quantity.text)!;
    final note = _note.text.trim();
    final row = newStockRow(
      productId: _productId,
      kind: widget.kind,
      quantity: _adding ? quantity : -quantity,
      date: _date,
    );
    if (note.isNotEmpty) row['note'] = note;
    if (_adding) {
      if (_purchaseDate != null) {
        row['purchase_date'] = DatePeriod.dbDate(_purchaseDate!);
      }
      if (_supplier.text.trim().isNotEmpty) {
        row['supplier_name'] = _supplier.text.trim();
      }
      if (_bill.text.trim().isNotEmpty) {
        row['purchase_bill_no'] = _bill.text.trim();
      }
      final value = num.tryParse(_value.text.trim().replaceAll(',', ''));
      if (value != null) row['purchase_value'] = value;
    } else {
      row['reason'] = _reason;
    }
    try {
      await saveStockMovement(row);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Not saved. ${stockError(error)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: () => !_saving && _snapshot() != _baseline,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    final stock = _stock;
    final product = stock?.product(_productId);
    final typed = _typedQty(_quantity.text);
    final after = product == null || typed == null
        ? null
        : stock!.balance(_productId) + (_adding ? typed : -typed);
    return Scaffold(
      appBar: AppBar(title: Text(_adding ? 'Add stock' : 'Remove stock')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.productId == null)
              LabeledField(
                label: 'Item',
                required: true,
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('stock-item'),
                  initialValue: _productId,
                  isExpanded: true,
                  hint: const Text('Choose an item'),
                  items: [
                    for (final item in stock?.products ?? const [])
                      DropdownMenuItem(
                        value: '${item['id']}',
                        child: Text(
                          '${item['name']}',
                          maxLines: 2,
                          overflow: TextOverflow.visible,
                        ),
                      ),
                  ],
                  validator: (value) => value == null ? 'Choose an item' : null,
                  onChanged: (value) => setState(() => _productId = value),
                ),
              )
            else
              Text(
                '${product?['name'] ?? ''}',
                style: theme.textTheme.titleMedium,
              ),
            if (product != null) ...[
              const SizedBox(height: 6),
              Text(
                'In stock now: '
                '${stockWithUnit(stock!.balance(_productId), product)}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 16),
            LabeledField(
              label: 'Quantity',
              required: true,
              child: TextFormField(
                key: const ValueKey('stock-quantity'),
                controller: _quantity,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  suffixText: '${product?['uqc_code'] ?? ''}'.trim(),
                ),
                validator: _positiveQty,
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (after != null) ...[
              const SizedBox(height: 6),
              Text(
                'Stock after this: ${stockWithUnit(after, product)}',
                style: inter(
                  13,
                  FontWeight.w600,
                  after < 0
                      ? (theme.brightness == Brightness.dark
                            ? SimplekColors.orangeOnDark
                            : SimplekColors.orangeText)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _DateField(
              label: 'Date',
              date: _date,
              onTap: _saving
                  ? null
                  : () async {
                      final picked = await _pickStockDate(context, _date);
                      if (picked != null) setState(() => _date = picked);
                    },
            ),
            if (!_adding) ...[
              const SizedBox(height: 16),
              LabeledField(
                label: 'Reason',
                required: true,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (value, label) in stockOutReasons)
                      ChoiceChip(
                        key: ValueKey('stock-reason-$value'),
                        label: Text(label),
                        selected: _reason == value,
                        onSelected: _saving
                            ? null
                            : (_) => setState(() => _reason = value),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            LabeledField(
              label: 'Note',
              required: !_adding && _reason == 'other',
              optional: _adding || _reason != 'other',
              child: TextFormField(
                key: const ValueKey('stock-note'),
                controller: _note,
                enabled: !_saving,
                maxLength: 500,
                validator: (value) =>
                    !_adding &&
                        _reason == 'other' &&
                        (value ?? '').trim().isEmpty
                    ? 'Say why the stock was removed'
                    : null,
              ),
            ),
            if (_adding) ...[
              const SizedBox(height: 8),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: const ValueKey('stock-purchase'),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Purchase details (optional)'),
                  subtitle: const Text(
                    'A record only: not a purchase in your accounts, GST '
                    'or Tally.',
                  ),
                  children: [
                    _DateField(
                      label: 'Purchase date',
                      date: _purchaseDate,
                      emptyText: 'Not given',
                      onTap: _saving
                          ? null
                          : () async {
                              final picked = await _pickStockDate(
                                context,
                                _purchaseDate ?? _date,
                              );
                              if (picked != null) {
                                setState(() => _purchaseDate = picked);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    LabeledField(
                      label: 'Supplier name',
                      optional: true,
                      child: TextFormField(
                        controller: _supplier,
                        enabled: !_saving,
                        maxLength: 200,
                      ),
                    ),
                    LabeledField(
                      label: 'Purchase bill number',
                      optional: true,
                      child: TextFormField(
                        controller: _bill,
                        enabled: !_saving,
                        maxLength: 100,
                      ),
                    ),
                    LabeledField(
                      label: 'Purchase value',
                      optional: true,
                      child: TextFormField(
                        controller: _value,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(prefixText: '₹ '),
                        validator: (value) {
                          final text = (value ?? '').trim();
                          if (text.isEmpty) return null;
                          final amount = num.tryParse(text.replaceAll(',', ''));
                          return amount == null || amount < 0
                              ? 'Enter a valid amount'
                              : null;
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('stock-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_adding ? 'Add stock' : 'Remove stock'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stock count.

class StockCountPage extends StatefulWidget {
  const StockCountPage({super.key});

  @override
  State<StockCountPage> createState() => _StockCountPageState();
}

class _StockCountPageState extends State<StockCountPage> {
  final _counted = <String, TextEditingController>{};
  final _note = TextEditingController();
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  StockLedger? _stock;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    loadStock().then((stock) {
      if (mounted) setState(() => _stock = stock);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final controller in _counted.values) {
      controller.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  TextEditingController _field(Object? id) =>
      _counted.putIfAbsent('$id', TextEditingController.new);

  /// (item, expected, counted) for every item whose count was entered.
  List<(Map<String, dynamic>, num, num)> _entered() => [
    for (final product in _stock?.products ?? const <Map<String, dynamic>>[])
      if (_typedQty(_field(product['id']).text) case final counted?)
        (product, _stock!.balance(product['id'], asOf: _date), counted),
  ];

  Future<void> _save() async {
    final entered = _entered();
    final changes = [
      for (final line in entered)
        if (roundQty(line.$3 - line.$2) != 0) line,
    ];
    if (entered.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the counted quantity of an item.')),
      );
      return;
    }
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Every count matches. Nothing changed.')),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Save the stock count?'),
        content: Text(
          '${changes.length} item${changes.length == 1 ? '' : 's'} will be '
          'adjusted to what you counted, as a stock count adjustment. '
          'The history keeps what Simplek expected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Save count'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final note = _note.text.trim();
      for (final (product, expected, counted) in changes) {
        await saveStockMovement({
          ...newStockRow(
            productId: product['id'],
            kind: 'count_adjustment',
            quantity: counted - expected,
            date: _date,
          ),
          'reason': 'count',
          'counted': counted,
          'expected': expected,
          if (note.isNotEmpty) 'note': note,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Stock count saved: ${changes.length} '
            'item${changes.length == 1 ? '' : 's'} adjusted.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Not saved. ${stockError(error)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: () => !_saving && _entered().isNotEmpty,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final stock = _stock;
    return Scaffold(
      appBar: AppBar(title: const Text('Stock count')),
      body: stock == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Count what is on your shelves and enter it below. Items '
                  'you leave empty stay as they are. Nothing is overwritten: '
                  'the difference is saved as a stock count adjustment.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                _DateField(
                  label: 'Count date',
                  date: _date,
                  onTap: _saving
                      ? null
                      : () async {
                          final picked = await _pickStockDate(context, _date);
                          if (picked != null) setState(() => _date = picked);
                        },
                ),
                const SizedBox(height: 16),
                for (final product in stock.products) ...[
                  () {
                    final expected = stock.balance(product['id'], asOf: _date);
                    final counted = _typedQty(_field(product['id']).text);
                    final difference = counted == null
                        ? null
                        : roundQty(counted - expected);
                    return SectionCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${product['name']}',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Expected ${stockWithUnit(expected, product)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            key: ValueKey('count-${product['id']}'),
                            controller: _field(product['id']),
                            enabled: !_saving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Counted',
                              suffixText: '${product['uqc_code'] ?? ''}'.trim(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          if (counted != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              stockCountText(expected, counted),
                              style: inter(
                                13,
                                FontWeight.w600,
                                difference == 0
                                    ? theme.colorScheme.onSurfaceVariant
                                    : (dark
                                          ? SimplekColors.orangeOnDark
                                          : SimplekColors.orangeText),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }(),
                  const SizedBox(height: 10),
                ],
                LabeledField(
                  label: 'Note',
                  optional: true,
                  child: TextField(
                    controller: _note,
                    enabled: !_saving,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'For example: month-end count',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('count-save'),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save count'),
                ),
              ],
            ),
    );
  }
}

/// A short reason a stock screen couldn't load or save.
String stockError(Object error) {
  if (error is _NotSavedOffline) return _NotSavedOffline.message;
  if (error is PostgrestException) return error.message;
  if (error is AuthException) return error.message;
  final text = '$error';
  if (text.contains('SocketException') ||
      text.contains('ClientException') ||
      text.contains('TimeoutException')) {
    return 'Check your internet connection and try again.';
  }
  return text;
}
