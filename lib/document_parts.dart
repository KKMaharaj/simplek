part of 'main.dart';

// Pieces shared by the invoice and quotation builders (UI-25, NewInvoice.png):
// the top bar, date fields, item cards with a quantity stepper, and the
// totals card.

/// A top bar with a square back button and a Fraunces title.
PreferredSizeWidget _simplekAppBar(
  BuildContext context,
  String title, {
  String? subtitle,
  List<Widget> actions = const [],
}) {
  final theme = Theme.of(context);
  final canPop = Navigator.of(context).canPop();
  return AppBar(
    automaticallyImplyLeading: false,
    toolbarHeight: subtitle == null ? 68 : 76,
    titleSpacing: 16,
    title: Row(
      children: [
        if (canPop) ...[
          SquareIconButton(
            icon: Icons.arrow_back,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall,
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ],
    ),
    actions: [
      for (final action in actions) ...[action, const SizedBox(width: 8)],
      const SizedBox(width: 8),
    ],
  );
}

/// A rate as typed into the Rate box: always 2 decimals ("110.00", C15 c).
/// Empty stays empty.
String rateText(Object? amount) {
  if (amount == null || '$amount'.trim().isEmpty) return '';
  final paise = Paise.parse(amount).value;
  final whole = paise.abs() ~/ 100;
  final cents = (paise.abs() % 100).toString().padLeft(2, '0');
  return '${paise < 0 ? '-' : ''}$whole.$cents';
}

/// A labelled date box that opens the date picker: a calendar icon and the
/// date in full ("13 Dec 2026"), no chevron (C15 f).
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
    this.emptyText = 'No date',
  });
  final String label;
  final DateTime? date;
  final VoidCallback? onTap;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LabeledField(
      label: label,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        color: theme.inputDecorationTheme.fillColor,
        semanticLabel: '$label: ${date == null ? emptyText : screenDate(date)}',
        child: InputDecorator(
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  date == null ? emptyText : screenDate(date),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(fontSize: 15.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two date boxes side by side, or one above the other when there isn't
/// room for both dates in full (C15 f).
class _DatePair extends StatelessWidget {
  const _DatePair({required this.first, required this.second});
  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth >= 300
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 12), second],
          ),
  );
}

/// The height shared by the Qty, Rate and GST boxes, so they line up.
const double _lineFieldHeight = 48;

/// − [qty] + : whole steps, the field still accepts decimals.
class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onChanged;

  /// Width of the whole stepper: two 34 px buttons and a 46 px number.
  static const double width = 116;

  void _step(int by) {
    final current = double.tryParse(controller.text.trim()) ?? 0;
    final next = (current + by).clamp(1, 1e9);
    controller.text = plainQuantity(next);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget button(IconData icon, String tooltip, VoidCallback onTap) => Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 34,
          height: _lineFieldHeight - 2,
          child: Icon(icon, size: 18, color: theme.colorScheme.onSurface),
        ),
      ),
    );
    return Container(
      width: width,
      height: _lineFieldHeight,
      decoration: BoxDecoration(
        color: dark ? SimplekColors.darkField : SimplekColors.skyTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? SimplekColors.darkLine : SimplekColors.skyLine,
        ),
      ),
      child: Row(
        children: [
          button(Icons.remove, 'Less', () => _step(-1)),
          Expanded(
            child: TextFormField(
              controller: controller,
              focusNode: focusNode,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: inter(16, FontWeight.w700, theme.colorScheme.onSurface),
              onChanged: (_) => onChanged(),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: theme.colorScheme.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: SimplekColors.orange,
                    width: 2,
                  ),
                ),
                errorStyle: const TextStyle(height: 0, fontSize: 0),
              ),
              validator: (value) {
                final quantity = double.tryParse(value?.trim() ?? '');
                return quantity == null || quantity <= 0 ? '' : null;
              },
            ),
          ),
          button(Icons.add, 'More', () => _step(1)),
        ],
      ),
    );
  }
}

/// One item on a document (C15): a number badge, the product or service
/// tile and its full name (tap to change), a small trash icon, then one
/// aligned row of Qty | Rate | GST % and the line amount. Every other card
/// has a light background so the items are easy to tell apart.
class _LineItemCard extends StatelessWidget {
  const _LineItemCard({
    required this.item,
    required this.index,
    required this.usesGst,
    required this.onPick,
    required this.onChanged,
    this.onRemove,
  });
  final InvoiceLineItem item;

  /// 0-based; the badge shows index + 1.
  final int index;
  final bool usesGst;
  final VoidCallback onPick;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget numberField(
      TextEditingController controller,
      String label, {
      FocusNode? focusNode,
      String? prefix,
      required String? Function(double? value) check,
    }) => LabeledField(
      label: label,
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 15.5),
        onChanged: (_) => onChanged(),
        decoration: InputDecoration(
          prefixText: prefix,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 14,
          ),
          errorMaxLines: 2,
        ),
        validator: (value) => check(double.tryParse(value?.trim() ?? '')),
      ),
    );
    final service = item.productType == 'service';
    final badge = Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: dark ? SimplekColors.darkLine : SimplekColors.navyTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        '${index + 1}',
        style: inter(
          13,
          FontWeight.w700,
          dark ? Colors.white : SimplekColors.navy2,
        ),
      ),
    );
    final rate = numberField(
      item.rateController,
      'Rate',
      focusNode: item.rateFocus,
      prefix: '₹ ',
      check: (value) => value == null || value < 0 ? 'Enter the rate' : null,
    );
    final gst = numberField(
      item.gstRateController,
      'GST %',
      check: (value) =>
          value == null || value < 0 || value > 100 ? 'Enter 0 to 100' : null,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        color: index.isOdd
            ? (dark ? SimplekColors.darkField : SimplekColors.page)
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                badge,
                const SizedBox(width: 10),
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: FieldLabel('Product or service', required: true),
                  ),
                ),
                if (onRemove != null)
                  Transform.translate(
                    offset: const Offset(6, 0),
                    child: IconButton(
                      onPressed: onRemove,
                      tooltip: 'Remove this item',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            _PickedRecordField(
              label: 'Product or service',
              showLabel: false,
              showChange: false,
              placeholder: 'Choose a product or service',
              title: item.productController.text,
              subtitle: item.summary,
              emptyError: 'Choose a product or service',
              leading: IconTile(
                service ? Icons.sell_outlined : Icons.inventory_2_outlined,
                tone: service ? TileTone.sky : TileTone.orange,
                size: 36,
              ),
              onPick: onPick,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _QuantityStepper.width,
                  child: LabeledField(
                    label: 'Qty',
                    child: _QuantityStepper(
                      controller: item.quantityController,
                      focusNode: item.quantityFocus,
                      onChanged: onChanged,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: rate),
                if (usesGst) ...[
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: gst),
                ],
              ],
            ),
            // Owner's request of 14 Dec 2026: the rate may include GST.
            if (usesGst) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('Rate is', style: theme.textTheme.bodySmall),
                  const SizedBox(width: 8),
                  Flexible(
                    child: SegmentedButton<bool>(
                      key: ValueKey('rate-includes-gst-$index'),
                      segments: const [
                        ButtonSegment(value: false, label: Text('Excl. GST')),
                        ButtonSegment(value: true, label: Text('Incl. GST')),
                      ],
                      selected: {item.priceIncludesGst},
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onSelectionChanged: (choice) {
                        item.priceIncludesGst = choice.first;
                        onChanged();
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    usesGst ? 'Amount incl. GST' : 'Amount',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  rupees(item.total.inRupees),
                  textAlign: TextAlign.right,
                  style: inter(
                    17,
                    FontWeight.w700,
                    theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            if (item.includesGst && !item.taxAmount.isZero)
              Text(
                'Taxable ${rupees(item.taxableAmount.inRupees)} + GST '
                '${rupees(item.taxAmount.inRupees)}',
                textAlign: TextAlign.right,
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

/// Taxable value, CGST/SGST or IGST, round off and the orange total.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard({
    required this.taxable,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.usesGst,
    required this.intraState,
    required this.exactTotal,
    required this.total,
    required this.totalLabel,
  });
  final Paise taxable, cgst, sgst, igst, exactTotal, total;
  final bool usesGst, intraState;
  final String totalLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final roundOff = total - exactTotal;
    Widget line(String label, Paise amount) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(
            label == 'Round off' && amount > Paise.zero
                ? '+ ${rupees(amount.inRupees)}'
                : rupees(amount.inRupees),
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
    return SectionCard(
      child: Column(
        children: [
          line(usesGst ? 'Taxable value' : 'Subtotal', taxable),
          if (usesGst)
            if (intraState) ...[
              line('CGST', cgst),
              line('SGST', sgst),
            ] else
              line('IGST', igst),
          if (!roundOff.isZero) line('Round off', roundOff),
          const SizedBox(height: 6),
          Divider(color: dark ? SimplekColors.darkLine : SimplekColors.skyLine),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  totalLabel,
                  style: inter(
                    17,
                    FontWeight.w700,
                    dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText,
                  ),
                ),
              ),
              Text(
                rupees(total.inRupees),
                style: inter(
                  19,
                  FontWeight.w700,
                  dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// List padding that keeps a long form at most 760 px wide and centred,
/// beside the sidebar on wide screens.
EdgeInsets _formPadding(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final available = width >= 1024
      ? (width - 248).clamp(0, 1160).toDouble()
      : width;
  final side = ((available - 760) / 2).clamp(16, double.infinity).toDouble();
  return EdgeInsets.fromLTRB(side, 8, side, 32);
}

/// Sales by week for the period on screen: sky bars, the latest week in
/// orange (Reports.png). Uses the invoices already loaded.
class _WeeklySalesChart extends StatelessWidget {
  const _WeeklySalesChart({required this.weeks});

  /// Four weeks ending on the latest invoice date, oldest first, as
  /// report_summary returns them: {start, end, sales}.
  final List<Map<String, dynamic>> weeks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (weeks.length != 4) return const SizedBox.shrink();
    final spans = [
      for (final week in weeks)
        (
          start: parseStoredDate(week['start']) ?? DateTime.now(),
          end: parseStoredDate(week['end']) ?? DateTime.now(),
        ),
    ];
    final totals = [
      for (final week in weeks) Paise.parse(week['sales']).inRupees,
    ];
    final highest = totals.reduce((a, b) => a > b ? a : b);
    String label(({DateTime start, DateTime end}) week) =>
        '${week.start.day}–${week.end.day} ${screenDate(week.end).split(' ')[1]}';
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sales by week',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text('last 4 weeks', style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Tooltip(
                          message: rupees(totals[i]),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: highest == 0
                                ? 4
                                : (100 * totals[i] / highest).clamp(4, 100),
                            decoration: BoxDecoration(
                              color: i == 3
                                  ? SimplekColors.orange
                                  : (totals[i] == highest
                                        ? SimplekColors.sky
                                        : SimplekColors.skyTint),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label(spans[i]),
                            maxLines: 1,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// C13: the number the next save of this kind will take ("INV/2026-27/10"),
/// without using it up. Null when it can't be fetched (offline): the box
/// then stays empty and the save numbers it automatically, as before.
///
/// Part O2: on the owner's phone, the next number of the phone's own series
/// (INV/2026-27/P1-07), worked out on the phone, online or offline.
Future<String?> previewDocumentNumber(
  String kind,
  String prefix,
  DateTime date,
) async =>
    await DeviceSeries.next(kind, prefix, date) ??
    await documentNumberLookup(kind, prefix, date);

/// Where [previewDocumentNumber] asks; tests put a stand-in here.
@visibleForTesting
Future<String?> Function(String kind, String prefix, DateTime date)
documentNumberLookup = _serverDocumentNumber;

Future<String?> _serverDocumentNumber(
  String kind,
  String prefix,
  DateTime date,
) async {
  try {
    final result = await Supabase.instance.client.rpc(
      'preview_document_number',
      params: {
        'p_kind': kind,
        'p_prefix': prefix,
        'p_date': date.toIso8601String().substring(0, 10),
      },
    );
    final number = result?.toString().trim() ?? '';
    return number.isEmpty ? null : number;
  } catch (_) {
    return null;
  }
}

/// C13: said when the suggested number was taken by another save first.
String numberTakenMessage(String suggested, String saved, String noun) =>
    '$suggested was just used, so this $noun is $saved.';

/// C14: an invoice's number, or "Draft" (with its age once it's over 30
/// days old, as a reminder) for a draft that has none yet. Drafts are
/// never deleted automatically.
String invoiceNumberOrDraft(Map<String, dynamic> invoice, {DateTime? today}) {
  final number = invoice['invoice_number']?.toString().trim() ?? '';
  if (number.isNotEmpty) return number;
  if (invoice['status']?.toString() != 'draft') return 'Invoice';
  final made = parseStoredDate(invoice['created_at']);
  if (made == null) return 'Draft';
  final now = today ?? DateTime.now();
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(made.year, made.month, made.day)).inDays;
  return days > 30 ? 'Draft, $days days old: finish or delete it' : 'Draft';
}

/// C14 a: what to do with unsaved changes.
enum LeaveChoice { saveDraft, discard, keepEditing }

/// "Leave without saving?" with Save as draft (invoices and quotations),
/// Discard and Keep editing, the default. Tapping outside keeps editing.
Future<LeaveChoice> askLeaveWithoutSaving(
  BuildContext context, {
  bool offerDraft = false,
}) async {
  final choice = await showDialog<LeaveChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Leave without saving?'),
      content: const Text('What you entered here is not saved yet.'),
      actions: [
        if (offerDraft)
          TextButton(
            onPressed: () => Navigator.of(context).pop(LeaveChoice.saveDraft),
            child: const Text('Save as draft'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(LeaveChoice.discard),
          child: const Text('Discard'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(LeaveChoice.keepEditing),
          child: const Text('Keep editing'),
        ),
      ],
    ),
  );
  return choice ?? LeaveChoice.keepEditing;
}

/// C14 a: back, swipe back, the back arrow or Cancel ask "Leave without
/// saving?" when [isDirty] says something was entered or changed; with
/// nothing entered it leaves without asking. [onSaveDraft] saves a draft
/// and leaves the screen itself.
///
/// On iPhone the system's back swipe can't run behind this guard, so a swipe
/// from the left edge goes through the same question (owner's answer of
/// 14 Dec 2026, Part 6).
class UnsavedChangesGuard extends StatelessWidget {
  const UnsavedChangesGuard({
    super.key,
    required this.isDirty,
    required this.child,
    this.onSaveDraft,
    this.onDiscard,
  });
  final bool Function() isDirty;
  final Future<void> Function()? onSaveDraft;

  /// Runs when the user chooses Discard (forgets the copy on the device).
  final Future<void> Function()? onDiscard;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop) return;
      final navigator = Navigator.of(context);
      if (!isDirty()) {
        navigator.pop(result);
        return;
      }
      final choice = await askLeaveWithoutSaving(
        context,
        offerDraft: onSaveDraft != null,
      );
      switch (choice) {
        case LeaveChoice.discard:
          await onDiscard?.call();
          navigator.pop(result);
        case LeaveChoice.saveDraft:
          await onSaveDraft?.call();
        case LeaveChoice.keepEditing:
          break;
      }
    },
    child: defaultTargetPlatform == TargetPlatform.iOS
        ? EdgeSwipeBack(
            onSwipe: () => Navigator.of(context).maybePop(),
            child: child,
          )
        : child,
  );
}

/// A swipe from the left edge to the right, as the iPhone's back swipe.
/// Taps and vertical scrolls near the edge still reach the screen.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({super.key, required this.onSwipe, required this.child});
  final VoidCallback onSwipe;
  final Widget child;

  /// How wide the edge is, as on iOS.
  static const edgeWidth = 20.0;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> {
  double _dragged = 0;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      PositionedDirectional(
        start: 0,
        top: 0,
        bottom: 0,
        width: EdgeSwipeBack.edgeWidth,
        child: GestureDetector(
          key: const ValueKey('edge-swipe-back'),
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _dragged = 0,
          onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
          onHorizontalDragEnd: (details) {
            final fast = (details.primaryVelocity ?? 0) > 400;
            if (_dragged > 60 || (fast && _dragged > 10)) widget.onSwipe();
            _dragged = 0;
          },
        ),
      ),
    ],
  );
}

/// C14 c: the new invoice being made, kept on this device every few
/// seconds so a crash or a closed app doesn't lose it. One per account.
abstract final class UnfinishedInvoice {
  static String _key() {
    String? user;
    try {
      user = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      user = null; // tests, or before start-up
    }
    return 'unfinished_invoice_${user ?? 'signed-out'}';
  }

  static Future<Map<String, dynamic>?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key());
    if (text == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(text) as Map);
    } catch (_) {
      await prefs.remove(_key());
      return null;
    }
  }

  static Future<void> save(Map<String, dynamic> form) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(), jsonEncode(form));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key());
  }

  /// "You have an unfinished invoice for Kiran Stores (3 items)." for the
  /// offer and the log-out warning.
  static String sentence(Map<String, dynamic> form) {
    final customer = form['customer']?.toString().trim() ?? '';
    final items = (form['items'] as List? ?? const [])
        .where((item) => '${(item as Map)['name'] ?? ''}'.trim().isNotEmpty)
        .length;
    return [
      'You have an unfinished invoice',
      if (customer.isNotEmpty) ' for $customer',
      if (items > 0) ' ($items item${items == 1 ? '' : 's'})',
      '.',
    ].join();
  }
}

/// C1: "Payment of ₹5,600.00 recorded for INV/2026-27/24", shown for 2
/// seconds on the screen the user goes back to.
String paymentRecordedMessage(Paise amount, String invoiceNumber) =>
    invoiceNumber.trim().isEmpty
    ? 'Payment of ${rupees(amount.inRupees)} recorded'
    : 'Payment of ${rupees(amount.inRupees)} recorded for ${invoiceNumber.trim()}';

/// The business name, phone and email used at the end of a message (C2).
MessageSender businessMessageSender() {
  final profile = BusinessSettings.profile.value;
  return MessageSender(
    name: profile['name'] ?? '',
    phone: profile['phone'] ?? '',
    email: profile['email'] ?? '',
  );
}
