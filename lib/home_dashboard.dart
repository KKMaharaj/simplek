part of 'main.dart';

// Round 2, R10 (20 Dec 2026): the new Home screen (mock-up
// docs/design/2026-12-20/33-home-redesign.png). Top to bottom: the header,
// the navy "To collect" card, Create new, the period chips and three tiles,
// the sales bars, Needs attention, Money in, Top customers and Best
// sellers, and Recent invoices. Figures follow the period chips, except the
// bars; totals use the Reports rules (server `home_summary`, offline
// `localHomeSummary`). Charts are plain widgets, each with a text
// alternative for screen readers.

/// The period chips on Home.
enum HomePeriod {
  today('Today'),
  week('Week'),
  month('Month'),
  year('Year'),
  custom('Custom');

  const HomePeriod(this.label);
  final String label;
}

/// The days a [HomePeriod] covers, and the days it is compared with.
class HomeRange {
  const HomeRange({
    required this.from,
    required this.to,
    required this.previousFrom,
    required this.previousTo,
    required this.title,
    required this.compared,
  });

  final DateTime from;
  final DateTime to;
  final DateTime previousFrom;
  final DateTime previousTo;

  /// "This month", the heading over the tiles.
  final String title;

  /// "vs Nov", after the Sales change.
  final String compared;

  /// Today: vs yesterday. Week: the last 7 days vs the 7 before. Month:
  /// the 1st to today vs the same days of last month. Year: the financial
  /// year to today vs the same days a year before. Custom: the days chosen
  /// vs as many days just before.
  static HomeRange of(
    HomePeriod period,
    DateTime now, {
    DateTimeRange? custom,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime day(int y, int m, int d) => DateTime(y, m, d);
    int daysIn(int y, int m) => DateTime(y, m + 1, 0).day;
    switch (period) {
      case HomePeriod.today:
        final yesterday = day(today.year, today.month, today.day - 1);
        return HomeRange(
          from: today,
          to: today,
          previousFrom: yesterday,
          previousTo: yesterday,
          title: 'Today',
          compared: 'vs yesterday',
        );
      case HomePeriod.week:
        return HomeRange(
          from: day(today.year, today.month, today.day - 6),
          to: today,
          previousFrom: day(today.year, today.month, today.day - 13),
          previousTo: day(today.year, today.month, today.day - 7),
          title: 'Last 7 days',
          compared: 'vs the 7 days before',
        );
      case HomePeriod.month:
        final last = day(today.year, today.month - 1, 1);
        return HomeRange(
          from: day(today.year, today.month, 1),
          to: today,
          previousFrom: last,
          previousTo: day(
            last.year,
            last.month,
            min(today.day, daysIn(last.year, last.month)),
          ),
          title: 'This month',
          compared: 'vs ${_monthNames[last.month - 1]}',
        );
      case HomePeriod.year:
        final startYear = today.month >= 4 ? today.year : today.year - 1;
        final sameDay = min(today.day, daysIn(today.year - 1, today.month));
        return HomeRange(
          from: day(startYear, 4, 1),
          to: today,
          previousFrom: day(startYear - 1, 4, 1),
          previousTo: day(today.year - 1, today.month, sameDay),
          title: 'This year',
          compared: 'vs last year',
        );
      case HomePeriod.custom:
        final range = custom ?? DateTimeRange(start: today, end: today);
        final start = DateUtils.dateOnly(range.start);
        final end = DateUtils.dateOnly(range.end);
        final length = end.difference(start).inDays + 1;
        return HomeRange(
          from: start,
          to: end,
          previousFrom: day(start.year, start.month, start.day - length),
          previousTo: day(start.year, start.month, start.day - 1),
          title: DatePeriod.of(DatePreset.custom, custom: range).rangeText,
          compared: 'vs the $length day${length == 1 ? '' : 's'} before',
        );
    }
  }
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Thu 17 Dec".
String _shortDay(DateTime day) =>
    '${_weekdayNames[day.weekday - 1]} ${day.day} ${_monthNames[day.month - 1]}';

/// What Home shows, from `home_summary` or the phone's copy.
class HomeSummary {
  HomeSummary(this.values);
  final Map<String, dynamic> values;

  static final empty = HomeSummary(const {});

  Paise money(String key) => Paise.parse(values[key]);
  int count(String key) => (values[key] as num?)?.toInt() ?? 0;
  List<Map<String, dynamic>> rows(String key) => [
    for (final row in (values[key] as List? ?? const []))
      Map<String, dynamic>.from(row as Map),
  ];

  Paise get sales => money('sales');
  Paise get previousSales => money('prev_sales');
  Paise get collected => money('collected');
  Paise get toCollect => money('to_collect');
  Paise get overdue => money('overdue');
  Paise get notDue => toCollect - overdue;
  int get overdueCount => count('overdue_count');
  int get notDueCount => count('unpaid_count') - overdueCount;

  /// The Sales change against the previous period, in whole percent; null
  /// when there were no sales before.
  int? get salesChange {
    if (previousSales.value <= 0) return null;
    return ((sales.value - previousSales.value) * 100 / previousSales.value)
        .round();
  }

  /// Collected as a share of sales, in whole percent; null without sales.
  int? get collectedShare =>
      sales.value <= 0 ? null : (collected.value * 100 / sales.value).round();

  static Future<HomeSummary> load(
    HomeRange range, {
    required DateTime today,
    int days = 7,
  }) async {
    try {
      final result = await Supabase.instance.client
          .rpc(
            'home_summary',
            params: {
              'p_from': DatePeriod.dbDate(range.from),
              'p_to': DatePeriod.dbDate(range.to),
              'p_prev_from': DatePeriod.dbDate(range.previousFrom),
              'p_prev_to': DatePeriod.dbDate(range.previousTo),
              'p_today': DatePeriod.dbDate(today),
              'p_days': days,
            },
          )
          .timeout(const Duration(seconds: 15));
      OfflineSync.servedLocally.value = false;
      final values = Map<String, dynamic>.from(result as Map);
      // R21: items that need stock, for Needs attention.
      try {
        values['stock_alerts'] = await Supabase.instance.client
            .rpc('stock_alerts')
            .timeout(const Duration(seconds: 15));
      } catch (_) {
        // Home shows without them.
      }
      return HomeSummary(values);
    } catch (error) {
      // Part O3: offline, worked out on the phone with the same rules.
      final copy = OfflineSync.localFor(error);
      if (copy == null) rethrow;
      return HomeSummary(
        localHomeSummary(
            invoices: copy.rows('invoices'),
            payments: copy.rows('payments'),
            quotations: copy.rows('quotations'),
            customers: copy.rows('customers'),
            from: range.from,
            to: range.to,
            previousFrom: range.previousFrom,
            previousTo: range.previousTo,
            today: today,
            days: days,
          )
          ..['stock_alerts'] = stockAlerts(
            StockLedger(
              products: copy.rows('products'),
              movements: copy.rows('stock_movements'),
              invoices: copy.rows('invoices'),
            ),
          ),
      );
    }
  }
}

/// What Home's buttons do; the page fills it in.
class HomeActions {
  const HomeActions({
    this.onNewInvoice,
    this.onNewQuotation,
    this.onNewCustomer,
    this.onRecordPayment,
    this.onNewItem,
    this.onSearch,
    this.onRefresh,
    this.onDues,
    this.onPaymentsReport,
    this.onCustomersReport,
    this.onItemsReport,
    this.onInvoices,
    this.onOpenInvoice,
    this.onOpenQuotation,
    this.onRemind,
    this.onFollowUp,
    this.onOpenStock,
    this.onAddStock,
  });

  final VoidCallback? onNewInvoice;
  final VoidCallback? onNewQuotation;
  final VoidCallback? onNewCustomer;
  final VoidCallback? onRecordPayment;
  final VoidCallback? onNewItem;
  final VoidCallback? onSearch;
  final VoidCallback? onRefresh;
  final VoidCallback? onDues;
  final VoidCallback? onPaymentsReport;
  final VoidCallback? onCustomersReport;
  final VoidCallback? onItemsReport;
  final VoidCallback? onInvoices;
  final ValueChanged<String>? onOpenInvoice;
  final ValueChanged<String>? onOpenQuotation;
  final ValueChanged<Map<String, dynamic>>? onRemind;
  final ValueChanged<Map<String, dynamic>>? onFollowUp;

  /// R21: an item that is low, out of stock or below zero: its stock
  /// history, and Add stock (null for an accountant, who only views).
  final ValueChanged<String>? onOpenStock;
  final ValueChanged<String>? onAddStock;
}

/// The Home screen's content: draws [summary]; the page loads it.
class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.profile,
    required this.summary,
    required this.recent,
    required this.period,
    required this.range,
    required this.today,
    required this.onPeriod,
    this.chartDays = 7,
    this.onChartDays,
    this.loading = false,
    this.error,
    this.readOnly = false,
    this.actions = const HomeActions(),
  });

  final Map<String, String> profile;
  final HomeSummary summary;
  final List<Map<String, dynamic>> recent;
  final HomePeriod period;
  final HomeRange range;
  final DateTime today;
  final ValueChanged<HomePeriod> onPeriod;
  final int chartDays;

  /// The web app's 7 / 30 days switch; null on phones.
  final ValueChanged<int>? onChartDays;
  final bool loading;
  final String? error;
  final bool readOnly;
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        final gap = const SizedBox(height: 20);
        final left = <Widget>[
          _CollectCard(
            summary: summary,
            readOnly: readOnly,
            actions: actions,
            loading: loading,
          ),
          if (!readOnly) ...[gap, _CreateNew(actions: actions)],
          gap,
          _PeriodSection(
            summary: summary,
            period: period,
            range: range,
            onPeriod: onPeriod,
          ),
          gap,
          _SalesBars(
            summary: summary,
            today: today,
            days: chartDays,
            onDays: onChartDays,
          ),
        ];
        final right = <Widget>[
          _NeedsAttention(summary: summary, actions: actions, today: today),
          gap,
          _MoneyIn(summary: summary, range: range, actions: actions),
          gap,
          _TopCards(summary: summary, actions: actions),
          gap,
          _RecentInvoices(recent: recent, actions: actions, today: today),
        ];
        return ListView(
          key: const ValueKey('home-list'),
          padding: EdgeInsets.fromLTRB(
            wide ? 32 : 16,
            wide ? 24 : 8,
            wide ? 32 : 16,
            32,
          ),
          children: [
            _HomeHeader(
              profile: profile,
              wide: constraints.maxWidth >= 720,
              loading: loading,
              readOnly: readOnly,
              actions: actions,
            ),
            const SizedBox(height: 16),
            if (error != null) ...[
              NoticeBox(
                tone: NoticeTone.error,
                message: "Couldn't refresh. The figures may be out of date.",
                action: TextButton(
                  onPressed: actions.onRefresh,
                  child: const Text('Retry'),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: left)),
                  const SizedBox(width: 24),
                  Expanded(child: Column(children: right)),
                ],
              )
            else
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(children: [...left, gap, ...right]),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A section heading with an optional link on the right.
class _HomeHeading extends StatelessWidget {
  const _HomeHeading(this.title, {this.link, this.onLink});
  final String title;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
          ),
          if (link != null && onLink != null)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: onLink,
              child: Text(link!),
            ),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.profile,
    required this.wide,
    required this.loading,
    required this.readOnly,
    required this.actions,
  });
  final Map<String, String> profile;
  final bool wide;
  final bool loading;
  final bool readOnly;
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (profile['name'] ?? '').trim();
    return Row(
      children: [
        BusinessLogo(profile: profile, size: 48, radius: 12, fontSize: 17),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TimeGreeting(style: theme.textTheme.bodySmall),
              Text(
                name.isEmpty ? 'Your business' : name,
                style: wide
                    ? theme.textTheme.headlineMedium
                    : theme.textTheme.headlineSmall,
              ),
            ],
          ),
        ),
        if (wide && actions.onSearch != null) ...[
          const SizedBox(width: 12),
          SizedBox(
            width: 280,
            child: Pressable(
              onTap: actions.onSearch,
              borderRadius: BorderRadius.circular(12),
              color: theme.colorScheme.surface,
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Text('Search everything', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ),
        ] else if (actions.onSearch != null) ...[
          const SizedBox(width: 8),
          SquareIconButton(
            icon: Icons.search,
            tooltip: 'Search everything',
            onPressed: actions.onSearch,
          ),
        ],
        const SizedBox(width: 8),
        SquareIconButton(
          icon: Icons.refresh,
          tooltip: 'Refresh',
          onPressed: loading ? null : actions.onRefresh,
        ),
      ],
    );
  }
}

/// The navy card: what is still to collect, split into overdue and not yet
/// due, and the New invoice button.
class _CollectCard extends StatelessWidget {
  const _CollectCard({
    required this.summary,
    required this.readOnly,
    required this.actions,
    required this.loading,
  });
  final HomeSummary summary;
  final bool readOnly;
  final HomeActions actions;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final unpaid = summary.count('unpaid_count');
    final overdueColor = SimplekColors.dangerOnDark;
    const notDueColor = SimplekColors.sky;
    final total = summary.toCollect.value;
    final split = Semantics(
      button: actions.onDues != null,
      label:
          'Overdue ${rupees(summary.overdue.inRupees)}, '
          '${summary.overdueCount} invoices. Not due yet '
          '${rupees(summary.notDue.inRupees)}, ${summary.notDueCount} '
          'invoices. Opens the dues report.',
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('home-dues-split'),
        borderRadius: BorderRadius.circular(10),
        onTap: actions.onDues,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (summary.overdue.value > 0)
                        Expanded(
                          flex: max(1, summary.overdue.value * 1000 ~/ total),
                          child: ColoredBox(color: overdueColor),
                        ),
                      if (summary.overdue.value > 0 && summary.notDue.value > 0)
                        const SizedBox(width: 2),
                      if (summary.notDue.value > 0)
                        Expanded(
                          flex: max(1, summary.notDue.value * 1000 ~/ total),
                          child: const ColoredBox(color: notDueColor),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  for (final (color, label, amount, count) in [
                    (
                      overdueColor,
                      'Overdue',
                      summary.overdue,
                      summary.overdueCount,
                    ),
                    (
                      notDueColor,
                      'Not due yet',
                      summary.notDue,
                      summary.notDueCount,
                    ),
                  ])
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '● ',
                            style: TextStyle(color: color),
                          ),
                          TextSpan(text: '$label '),
                          TextSpan(
                            text: wholeRupees(amount.inRupees),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: ' · $count'),
                        ],
                      ),
                      style: inter(13, FontWeight.w500, Colors.white),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      key: const ValueKey('home-collect-card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? SimplekColors.navyDeep : SimplekColors.navy,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'To collect',
            style: inter(14, FontWeight.w500, const Color(0xCCFFFFFF)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              rupees(summary.toCollect.inRupees),
              style: inter(32, FontWeight.w800, Colors.white),
            ),
          ),
          Text(
            unpaid == 0
                ? (loading ? ' ' : 'Nothing to collect. All invoices are paid.')
                : 'from $unpaid unpaid invoice${unpaid == 1 ? '' : 's'}',
            style: inter(14, FontWeight.w500, SimplekColors.sky),
          ),
          if (total > 0) ...[const SizedBox(height: 10), split],
          if (!readOnly && actions.onNewInvoice != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const ValueKey('home-new-invoice'),
              style: FilledButton.styleFrom(
                backgroundColor: SimplekColors.orange,
                foregroundColor: SimplekColors.navy,
                minimumSize: const Size.fromHeight(52),
                textStyle: inter(16, FontWeight.w700, SimplekColors.navy),
              ),
              onPressed: actions.onNewInvoice,
              icon: const Icon(Icons.add),
              label: const Text('New invoice'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Four tiles that open the "new" screens. The invoice has its own button.
class _CreateNew extends StatelessWidget {
  const _CreateNew({required this.actions});
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tiles = [
      (
        Icons.description_outlined,
        'Quotation',
        TileTone.sky,
        actions.onNewQuotation,
      ),
      (
        Icons.people_alt_outlined,
        'Customer',
        TileTone.navy,
        actions.onNewCustomer,
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Payment',
        TileTone.orange,
        actions.onRecordPayment,
      ),
      (Icons.inventory_2_outlined, 'Item', TileTone.sky, actions.onNewItem),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _HomeHeading('Create new'),
        Row(
          children: [
            for (final (index, (icon, label, tone, onTap))
                in tiles.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  button: true,
                  label: label == 'Payment'
                      ? 'Record payment'
                      : 'New ${label.toLowerCase()}',
                  excludeSemantics: true,
                  child: Pressable(
                    key: ValueKey('home-create-${label.toLowerCase()}'),
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(14),
                    color: theme.colorScheme.surface,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              IconTile(icon, tone: tone, size: 40),
                              Positioned(
                                right: -5,
                                bottom: -5,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: SimplekColors.orange,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: theme.colorScheme.surface,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.add,
                                    size: 12,
                                    color: SimplekColors.navy,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: inter(
                                13.5,
                                FontWeight.w600,
                                theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The period chips and the Sales, Collected and Invoices tiles.
class _PeriodSection extends StatelessWidget {
  const _PeriodSection({
    required this.summary,
    required this.period,
    required this.range,
    required this.onPeriod,
  });
  final HomeSummary summary;
  final HomePeriod period;
  final HomeRange range;
  final ValueChanged<HomePeriod> onPeriod;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final change = summary.salesChange;
    final share = summary.collectedShare;
    final quotes = summary.count('quotation_count');
    final up = dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final down = SimplekColors.dangerFor(dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(range.title),
        // One row of five chips, even on a 320 px phone.
        Row(
          children: [
            for (final (index, option) in HomePeriod.values.indexed) ...[
              if (index > 0) const SizedBox(width: 6),
              Expanded(
                flex: option == HomePeriod.custom ? 6 : 5,
                child: ChoiceChip(
                  key: ValueKey('home-period-${option.name}'),
                  label: SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(option.label),
                    ),
                  ),
                  labelPadding: EdgeInsets.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                  selected: option == period,
                  showCheckmark: false,
                  onSelected: (_) => onPeriod(option),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 6,
                child: _HomeTile(
                  label: 'Sales',
                  value: wholeRupees(summary.sales.inRupees),
                  note: change == null
                      ? null
                      : '${change >= 0 ? '▲' : '▼'} ${change.abs()}% '
                            '${range.compared}',
                  noteColor: change == null ? null : (change >= 0 ? up : down),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: _HomeTile(
                  label: 'Collected',
                  value: wholeRupees(summary.collected.inRupees),
                  note: share == null ? null : '$share% of sales',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: _HomeTile(
                  label: 'Invoices',
                  value: '${summary.count('invoice_count')}',
                  note: '$quotes quotation${quotes == 1 ? '' : 's'}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.label,
    required this.value,
    this.note,
    this.noteColor,
  });
  final String label;
  final String value;
  final String? note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: inter(20, FontWeight.w800, theme.colorScheme.onSurface),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(
              note!,
              style: inter(
                12,
                FontWeight.w600,
                noteColor ?? theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Sales by day, the last 7 (or 30) days; today in orange. Tap a bar for
/// its day, amount and number of invoices.
class _SalesBars extends StatefulWidget {
  const _SalesBars({
    required this.summary,
    required this.today,
    required this.days,
    this.onDays,
  });
  final HomeSummary summary;
  final DateTime today;
  final int days;
  final ValueChanged<int>? onDays;

  @override
  State<_SalesBars> createState() => _SalesBarsState();
}

class _SalesBarsState extends State<_SalesBars> {
  int? _selected;

  @override
  void didUpdateWidget(covariant _SalesBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.days != widget.days) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final rows = widget.summary.rows('days');
    final days = [
      for (final row in rows)
        (
          day: DateTime.tryParse('${row['day']}') ?? widget.today,
          sales: Paise.parse(row['sales']),
          count: (row['count'] as num?)?.toInt() ?? 0,
        ),
    ];
    final total = Paise.sum(days.map((d) => d.sales));
    final most = days.fold<int>(0, (m, d) => max(m, d.sales.value));
    String describe(({DateTime day, Paise sales, int count}) d) =>
        '${_shortDay(d.day)} · ${wholeRupees(d.sales.inRupees)} · '
        '${d.count} invoice${d.count == 1 ? '' : 's'}';
    final selected = _selected != null && _selected! < days.length
        ? days[_selected!]
        : null;
    bool isToday(DateTime day) => DateUtils.isSameDay(day, widget.today);
    final barColor = dark ? const Color(0x997CCBFF) : const Color(0xFFBFE6FF);
    final labelEvery = days.length > 10 ? 5 : 1;
    return SectionCard(
      key: const ValueKey('home-sales-bars'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Last ${widget.days} days',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                wholeRupees(total.inRupees),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (widget.onDays != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                key: const ValueKey('home-chart-days'),
                segments: const [
                  ButtonSegment(value: 7, label: Text('7 days')),
                  ButtonSegment(value: 30, label: Text('30 days')),
                ],
                selected: {widget.days},
                showSelectedIcon: false,
                onSelectionChanged: (value) => widget.onDays!(value.first),
              ),
            ),
          ],
          const SizedBox(height: 8),
          // The tapped bar's day, amount and invoices (or a hint).
          Container(
            alignment: Alignment.centerLeft,
            constraints: const BoxConstraints(minHeight: 30),
            child: selected == null
                ? Text(
                    days.isEmpty || total.isZero
                        ? 'No sales in these days yet.'
                        : 'Tap a bar to see its day.',
                    style: theme.textTheme.bodySmall,
                  )
                : Container(
                    key: const ValueKey('home-bar-tooltip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: dark ? Colors.white : SimplekColors.navy,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      describe(selected),
                      style: inter(
                        13,
                        FontWeight.w600,
                        dark ? SimplekColors.navy : Colors.white,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label:
                'Sales by day. '
                '${days.map((d) => '${_shortDay(d.day)}: ${wholeRupees(d.sales.inRupees)}, ${d.count} invoices').join('. ')}.',
            child: SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (index, d) in days.indexed)
                    Expanded(
                      child: GestureDetector(
                        key: ValueKey('home-bar-$index'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(
                          () => _selected = _selected == index ? null : index,
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: days.length > 10 ? 1.5 : 4,
                          ),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedContainer(
                              duration: Motion.base,
                              height: most == 0
                                  ? 3
                                  : max(3, 112 * d.sales.value / most),
                              decoration: BoxDecoration(
                                color: isToday(d.day)
                                    ? SimplekColors.orange
                                    : barColor,
                                borderRadius: BorderRadius.circular(6),
                                border: _selected == index
                                    ? Border.all(
                                        color: theme.colorScheme.onSurface,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final (index, d) in days.indexed)
                  Expanded(
                    child: Text(
                      isToday(d.day)
                          ? (days.length > 10 ? '' : 'Today')
                          : (index % labelEvery == 0
                                ? (days.length > 10
                                      ? '${d.day.day}'
                                      : _weekdayNames[d.day.weekday - 1])
                                : ''),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: inter(
                        11,
                        isToday(d.day) ? FontWeight.w700 : FontWeight.w500,
                        theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Overdue invoices with Remind, and quotations about to expire with
/// Follow up.
class _NeedsAttention extends StatelessWidget {
  const _NeedsAttention({
    required this.summary,
    required this.actions,
    required this.today,
  });
  final HomeSummary summary;
  final HomeActions actions;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final overdue = summary.rows('overdue_invoices');
    final quotes = summary.rows('expiring_quotations');
    final stock = summary.rows('stock_alerts');
    final rows = <Widget>[
      for (final item in stock)
        () {
          final inStock = num.tryParse('${item['in_stock']}') ?? 0;
          final unit = '${item['uqc_code'] ?? ''}'.trim();
          return _AttentionRow(
            key: ValueKey('home-stock-${item['id']}'),
            title: '${item['name'] ?? ''}',
            subtitle: inStock < 0
                ? 'Below zero'
                : inStock == 0
                ? 'Out of stock'
                : 'Low stock',
            subtitleColor: inStock <= 0
                ? SimplekColors.dangerFor(dark)
                : (dark
                      ? SimplekColors.orangeOnDark
                      : SimplekColors.orangeText),
            amount: unit.isEmpty
                ? stockQty(inStock)
                : '${stockQty(inStock)} $unit',
            button: 'Add stock',
            onTap: actions.onOpenStock == null
                ? null
                : () => actions.onOpenStock!('${item['id']}'),
            onButton: actions.onAddStock == null
                ? null
                : () => actions.onAddStock!('${item['id']}'),
          );
        }(),
      for (final invoice in overdue)
        _AttentionRow(
          key: ValueKey('home-overdue-${invoice['id']}'),
          title: '${invoice['customer_name'] ?? ''}',
          subtitle:
              '${invoice['invoice_number'] ?? ''} · '
              '${invoice['days_overdue']} day${invoice['days_overdue'] == 1 ? '' : 's'} overdue',
          subtitleColor: SimplekColors.dangerFor(dark),
          amount: wholeRupees(Paise.parse(invoice['balance_amount']).inRupees),
          button: 'Remind',
          onTap: actions.onOpenInvoice == null
              ? null
              : () => actions.onOpenInvoice!('${invoice['id']}'),
          onButton: actions.onRemind == null
              ? null
              : () => actions.onRemind!(invoice),
        ),
      for (final quote in quotes)
        _AttentionRow(
          key: ValueKey('home-expiring-${quote['id']}'),
          title: '${quote['customer_name'] ?? ''}',
          subtitle:
              'Quotation ${quote['quotation_number'] ?? ''} · '
              '${switch (quote['days_left']) {
                0 => 'expires today',
                1 => 'expires tomorrow',
                final days => 'expires in $days days',
              }}',
          amount: wholeRupees(Paise.parse(quote['total_amount']).inRupees),
          button: 'Follow up',
          onTap: actions.onOpenQuotation == null
              ? null
              : () => actions.onOpenQuotation!('${quote['id']}'),
          onButton: actions.onFollowUp == null
              ? null
              : () => actions.onFollowUp!(quote),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Needs attention',
          link: 'See all dues',
          onLink: actions.onDues,
        ),
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Nothing needs attention. No invoices are overdue, no '
                    'quotations expire in the next 2 days and no items are '
                    'low on stock.',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    for (final (index, row) in rows.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      row,
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.button,
    this.subtitleColor,
    this.onTap,
    this.onButton,
  });
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final String amount;
  final String button;
  final VoidCallback? onTap;
  final VoidCallback? onButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: inter(
                      15,
                      FontWeight.w700,
                      theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: inter(
                      13,
                      FontWeight.w500,
                      subtitleColor ?? theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amount,
                  style: inter(
                    15,
                    FontWeight.w700,
                    theme.colorScheme.onSurface,
                  ),
                ),
                if (onButton != null) ...[
                  const SizedBox(height: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onButton,
                    child: Text(button),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The payment methods' colours on "Money in".
Color _methodColor(String method, bool dark) => switch (method) {
  'upi' => dark ? const Color(0xFFA5B8E8) : SimplekColors.navy2,
  'cash' => SimplekColors.orange,
  'bank_transfer' || 'bank' => SimplekColors.sky,
  'card' => dark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E),
  'cheque' => dark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE),
  _ => dark ? SimplekColors.darkMuted : SimplekColors.slate,
};

String _methodName(String method) => switch (method) {
  'upi' => 'UPI',
  'cash' => 'Cash',
  'bank_transfer' || 'bank' => 'Bank',
  'card' => 'Card',
  'cheque' => 'Cheque',
  _ => 'Other',
};

/// One stacked bar of the money received in the period, by method.
class _MoneyIn extends StatelessWidget {
  const _MoneyIn({
    required this.summary,
    required this.range,
    required this.actions,
  });
  final HomeSummary summary;
  final HomeRange range;
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final methods = summary.rows('methods');
    final total = summary.collected;
    final payments = summary.count('payment_count');
    int share(Paise amount) =>
        total.value <= 0 ? 0 : (amount.value * 100 / total.value).round();
    final title = switch (range.title) {
      'Today' => 'Money in today',
      'This month' => 'Money in this month',
      'This year' => 'Money in this year',
      'Last 7 days' => 'Money in, last 7 days',
      _ => 'Money in',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(title, link: 'Report', onLink: actions.onPaymentsReport),
        SectionCard(
          padding: const EdgeInsets.all(16),
          child: methods.isEmpty
              ? Text(
                  'No money received in this period yet. Payments you record '
                  'will show here.',
                  style: theme.textTheme.bodyMedium,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(
                          '${wholeRupees(total.inRupees)} collected',
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          '$payments payment${payments == 1 ? '' : 's'}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: methods
                          .map(
                            (m) =>
                                '${_methodName('${m['method']}')} '
                                '${wholeRupees(Paise.parse(m['amount']).inRupees)}, '
                                '${share(Paise.parse(m['amount']))}%',
                          )
                          .join('. '),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 12,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final m in methods)
                                Expanded(
                                  flex: max(
                                    1,
                                    Paise.parse(m['amount']).value *
                                        1000 ~/
                                        max(1, total.value),
                                  ),
                                  child: ColoredBox(
                                    color: _methodColor('${m['method']}', dark),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ExcludeSemantics(
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 10,
                        children: [
                          for (final m in methods)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '● ',
                                        style: TextStyle(
                                          color: _methodColor(
                                            '${m['method']}',
                                            dark,
                                          ),
                                        ),
                                      ),
                                      TextSpan(
                                        text: _methodName('${m['method']}'),
                                      ),
                                    ],
                                  ),
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(
                                  wholeRupees(
                                    Paise.parse(m['amount']).inRupees,
                                  ),
                                  style: theme.textTheme.titleSmall,
                                ),
                                Text(
                                  '${share(Paise.parse(m['amount']))}%',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Top customers and Best sellers, side by side.
class _TopCards extends StatelessWidget {
  const _TopCards({required this.summary, required this.actions});
  final HomeSummary summary;
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final customers = summary.rows('top_customers');
    final items = summary.rows('best_sellers');
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _TopCard(
              key: const ValueKey('home-top-customers'),
              title: 'Top customers',
              empty: 'Your best customers will show here.',
              color: SimplekColors.sky,
              rows: [
                for (final row in customers)
                  (
                    '${row['customer']}',
                    Paise.parse(row['sales']).value.toDouble(),
                    shortRupees(Paise.parse(row['sales']).inRupees),
                  ),
              ],
              onTap: actions.onCustomersReport,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _TopCard(
              key: const ValueKey('home-best-sellers'),
              title: 'Best sellers',
              empty: 'Your best-selling items will show here.',
              color: dark ? SimplekColors.orangeOnDark : SimplekColors.orange,
              rows: [
                for (final row in items)
                  (
                    '${row['item']}',
                    (num.tryParse('${row['quantity']}') ?? 0).toDouble(),
                    plainQuantity(num.tryParse('${row['quantity']}') ?? 0),
                  ),
              ],
              onTap: actions.onItemsReport,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopCard extends StatelessWidget {
  const _TopCard({
    super.key,
    required this.title,
    required this.empty,
    required this.color,
    required this.rows,
    this.onTap,
  });
  final String title;
  final String empty;
  final Color color;
  final List<(String, double, String)> rows;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final most = rows.fold<double>(0, (m, r) => max(m, r.$2));
    return Semantics(
      button: onTap != null,
      label:
          '$title. ${rows.map((r) => '${r.$1}: ${r.$3}').join('. ')}'
          '${onTap == null ? '' : '. Opens the report.'}',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        color: theme.colorScheme.surface,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                Text(empty, style: theme.textTheme.bodySmall)
              else
                for (final (name, value, shown) in rows) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: inter(
                            13,
                            FontWeight.w500,
                            theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        shown,
                        style: inter(
                          13,
                          FontWeight.w700,
                          theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: most <= 0 ? 0 : value / most,
                      minHeight: 6,
                      color: color,
                      backgroundColor: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The five newest invoices: the name in full, the number, date and status
/// on the second line, the amount on the right (R11).
class _RecentInvoices extends StatelessWidget {
  const _RecentInvoices({
    required this.recent,
    required this.actions,
    required this.today,
  });
  final List<Map<String, dynamic>> recent;
  final HomeActions actions;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Recent invoices',
          link: 'View all',
          onLink: actions.onInvoices,
        ),
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Your first invoice will show here.',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    for (final (index, row) in recent.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      InvoiceListRow(
                        key: ValueKey('home-recent-${row['id']}'),
                        row: row,
                        today: today,
                        onTap: actions.onOpenInvoice == null
                            ? null
                            : () => actions.onOpenInvoice!('${row['id']}'),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// R11: one invoice in a list. The customer's name uses the full width and
/// wraps; the second line is the number, date, due date and status in full;
/// the amount is on the right.
class InvoiceListRow extends StatelessWidget {
  const InvoiceListRow({
    super.key,
    required this.row,
    required this.today,
    this.onTap,
    this.showDueDate = false,
    this.trailing,
  });
  final Map<String, dynamic> row;
  final DateTime today;
  final VoidCallback? onTap;
  final bool showDueDate;

  /// The ⋮ menu, where a list has actions.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = invoiceStateOf(row, today: today);
    final number = '${row['invoice_number'] ?? ''}'.trim();
    final date = parseStoredDate(row['invoice_date']);
    final due = parseStoredDate(row['due_date']);
    final name = '${row['customer_name'] ?? ''}'.trim();
    final parts = [
      number.isEmpty ? 'Draft' : number,
      if (date != null) screenDate(date).replaceAll(' ', '\u00A0'),
      if (showDueDate &&
          due != null &&
          state != InvoiceState.paid &&
          state != InvoiceState.overdue)
        'due\u00A0${screenDate(due).replaceAll(' ', '\u00A0')}',
    ];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'No customer' : name,
                    style: inter(
                      15,
                      FontWeight.w700,
                      theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        // The status's own dot separates it, so a wrapped line
                        // never starts with "·".
                        TextSpan(text: '${parts.join(' · ')}  '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: StatusText(
                            state,
                            days: state == InvoiceState.overdue
                                ? daysOverdue(row, today: today)
                                : 0,
                            size: 13,
                          ),
                        ),
                      ],
                    ),
                    style: inter(
                      13,
                      FontWeight.w500,
                      theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              rupees(Paise.parse(row['total_amount']).inRupees),
              style: inter(15, FontWeight.w700, theme.colorScheme.onSurface),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
