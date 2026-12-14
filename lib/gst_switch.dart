part of 'main.dart';

// Part G (change request 29 Nov 2026): "My business is now registered under
// GST". A business that started without GST switches to tax invoices from
// Settings → Tax and numbering: a note to tick, the GSTIN verified online
// (it must be Active), the registration type and date, then the switch.
// Old invoices keep their own flag and stay plain (supabase migration
// 20261216000000_gst_switch.sql). Switching back is done by support.

const gstSupportEmail = 'support.simplek@gmail.com';

/// The note's points (Step 1), in the owner's words.
const gstSwitchNotePoints = [
  'Every new invoice will be titled TAX INVOICE, with your GSTIN, and GST '
      'added to each item.',
  "You're responsible for collecting this GST and paying it to the "
      'government, and for filing your GST returns.',
  "Invoices you've already made stay as they are: plain invoices without GST.",
  'If your GST registration started before today, ask your accountant about '
      'invoices made since then.',
];

/// True when the GSTIN lookup's status is "Active".
bool gstinStatusIsActive(Object? status) =>
    (status?.toString().trim().toLowerCase() ?? '') == 'active';

/// The date of registration from the GSTIN lookup, when the provider gives
/// one ("12/04/2021" or "2021-04-12").
DateTime? gstRegistrationDateFrom(Map<String, dynamic> data) {
  for (final key in const [
    'registration_date',
    'date_of_registration',
    'rgdt',
    'effective_date',
  ]) {
    final text = data[key]?.toString().trim() ?? '';
    if (text.isEmpty) continue;
    final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(text);
    if (dmy != null) {
      final day = int.parse(dmy.group(1)!);
      final month = int.parse(dmy.group(2)!);
      final year = int.parse(dmy.group(3)!);
      final date = DateTime(year, month, day);
      if (date.day == day && date.month == month) return date;
      continue;
    }
    final iso = DateTime.tryParse(text);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
  }
  return null;
}

Future<void> _emailSupportAboutGst() => launchUrl(
  Uri(
    scheme: 'mailto',
    path: gstSupportEmail,
    queryParameters: {'subject': 'Turn GST off for my business'},
  ),
);

/// Settings → Tax and numbering, for a business that isn't registered.
class GstSwitchCard extends StatelessWidget {
  const GstSwitchCard({super.key, required this.onSwitched});

  /// Runs after a finished switch.
  final VoidCallback onSwitched;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.receipt_long_outlined, tone: TileTone.sky),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Registered under GST now?',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Your invoices are plain invoices without GST. If your business '
            'has registered for GST, switch to tax invoices. Invoices you '
            'already made stay as they are.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          if (BusinessAccess.readOnly)
            Text(
              'Only the business owner can switch to GST invoices.',
              style: theme.textTheme.bodySmall,
            )
          else ...[
            FilledButton.icon(
              key: const ValueKey('gst-switch-start'),
              onPressed: () async {
                final switched = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => const GstSwitchPage()),
                );
                if (switched == true) onSwitched();
              },
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Switch to GST invoices'),
            ),
            const SizedBox(height: 6),
            Text(
              'Needs internet: your GSTIN is checked online.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Settings → Tax and numbering, for a registered business. Before the
/// first invoice the owner may turn GST off here (owner's answer of 14 Dec
/// 2026); after it, switching back is done by support (G3).
class GstRegisteredNote extends StatefulWidget {
  const GstRegisteredNote({
    super.key,
    this.onTurnedOff,
    this.allowed,
    this.turnOff,
  });

  /// Runs after GST was turned off here.
  final VoidCallback? onTurnedOff;

  /// Whether the owner may turn GST off; the `gst_off_allowed` function by
  /// default (tests swap it).
  final Future<bool> Function()? allowed;

  /// Turns GST off; the `turn_gst_off` function by default.
  final Future<void> Function()? turnOff;

  @override
  State<GstRegisteredNote> createState() => _GstRegisteredNoteState();
}

/// True when changes made on this phone include an invoice not uploaded yet,
/// so the server doesn't know about it.
bool invoiceWaitingOnPhone(Iterable<OutboxItem> outbox) =>
    outbox.any((item) => item.kind == 'invoice');

class _GstRegisteredNoteState extends State<GstRegisteredNote> {
  bool _canTurnOff = false;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (BusinessAccess.readOnly ||
        invoiceWaitingOnPhone(OfflineSync.outbox.value)) {
      return;
    }
    try {
      final allowed = widget.allowed != null
          ? await widget.allowed!()
          : await Supabase.instance.client
                    .rpc('gst_off_allowed')
                    .timeout(const Duration(seconds: 15)) ==
                true;
      if (mounted) setState(() => _canTurnOff = allowed);
    } catch (_) {
      // Offline or a slow line: the support line stays.
    }
  }

  Future<void> _turnOff() async {
    final go = await showInvoiceWarning(
      context,
      title: 'Turn GST off?',
      body:
          'Your invoices will be plain invoices without GST, and your GSTIN '
          'is removed from your profile. You can switch to GST again later in '
          'Settings.',
      confirmLabel: 'Turn GST off',
    );
    if (!go || !mounted) return;
    setState(() => _working = true);
    try {
      if (widget.turnOff != null) {
        await widget.turnOff!();
      } else {
        await Supabase.instance.client
            .rpc('turn_gst_off')
            .timeout(const Duration(seconds: 30));
        await BusinessSettings.syncFromCloud();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('GST turned off. Your invoices are plain invoices.'),
        ),
      );
      widget.onTurnedOff?.call();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() => _canTurnOff = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _connectionMessage(
              error,
              fallback: 'Could not turn GST off. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_canTurnOff) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified,
                color: SimplekColors.skyText,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Registered under GST. Your invoices are tax invoices.',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "Chose GST by mistake? You haven't made an invoice yet, so you can "
            'turn it off yourself.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('gst-turn-off'),
            onPressed: _working ? null : _turnOff,
            icon: const Icon(Icons.undo),
            label: Text(_working ? 'Turning GST off…' : 'Turn GST off'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.verified, color: SimplekColors.skyText, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Registered under GST. Your invoices are tax invoices.',
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Need to turn GST off? Email ',
              style: theme.textTheme.bodySmall,
            ),
            InkWell(
              onTap: _emailSupportAboutGst,
              child: Text(
                gstSupportEmail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: SimplekColors.skyText,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// On Edit invoice, for an old plain invoice of a business that has since
/// registered for GST (G2).
class PlainInvoiceNote extends StatelessWidget {
  const PlainInvoiceNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: SimplekColors.skyTint,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, color: SimplekColors.skyText, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'This invoice was made before your business registered for GST, '
            'so it stays a plain invoice without GST.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
}

/// The switch: the note, the GST details, a check, then done (with the
/// items that still need an HSN/SAC code or GST rate).
class GstSwitchPage extends StatefulWidget {
  const GstSwitchPage({super.key, this.lookup, this.switcher});

  /// The GSTIN lookup; the `gstin-lookup` function by default (tests swap it).
  final Future<Map<String, dynamic>> Function(String gstin)? lookup;

  /// Saves the switch; the `switch_to_gst` function by default.
  final Future<void> Function(Map<String, dynamic> params)? switcher;

  @override
  State<GstSwitchPage> createState() => _GstSwitchPageState();
}

class _GstSwitchPageState extends State<GstSwitchPage> {
  static const _types = ['Regular', 'Composition', 'Casual', 'Non-resident'];

  int _step = 0;
  bool _understood = false;
  final _detailsKey = GlobalKey<FormState>();
  final _gstinController = TextEditingController();
  String _type = 'Regular';
  DateTime? _registeredOn;
  bool _dateFromLookup = false;
  bool _verifying = false;
  Map<String, dynamic>? _lookup;
  String? _lookupError;
  bool _switching = false;
  List<Map<String, dynamic>>? _itemsToCheck;

  String get _gstin => _gstinController.text.trim().toUpperCase();
  bool get _verified => _lookup != null;
  bool get _active => _verified && gstinStatusIsActive(_lookup!['status']);

  @override
  void dispose() {
    _gstinController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final problem = gstinError(_gstin, required: true);
    if (problem != null) {
      setState(() => _lookupError = problem);
      return;
    }
    setState(() {
      _verifying = true;
      _lookupError = null;
    });
    try {
      final data = await (widget.lookup ?? _lookupGstin)(_gstin);
      if (!mounted) return;
      final date = gstRegistrationDateFrom(data);
      setState(() {
        _lookup = data;
        if (date != null) {
          _registeredOn = date;
          _dateFromLookup = true;
        }
        final type = data['registration_type']?.toString().trim() ?? '';
        final match = _types.where(
          (t) => type.toLowerCase().startsWith(t.toLowerCase()),
        );
        if (match.isNotEmpty) _type = match.first;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _lookupError = error is StateError
              ? error.message
              : 'GSTIN lookup failed. Check your internet and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _registeredOn ?? today,
      firstDate: DateTime(2017, 7, 1),
      lastDate: today,
      helpText: 'Date of GST registration',
    );
    if (picked != null && mounted) {
      setState(() {
        _registeredOn = picked;
        _dateFromLookup = false;
      });
    }
  }

  String? get _detailsProblem {
    if (gstinError(_gstin, required: true) case final problem?) return problem;
    if (!_verified) return 'Verify the GSTIN to continue.';
    if (!_active) {
      final status = _lookup!['status']?.toString().trim() ?? '';
      return status.isEmpty
          ? 'The GST portal did not say this GSTIN is Active. Only an Active '
                'GSTIN can be used.'
          : 'This GSTIN is "$status". Only an Active GSTIN can be used.';
    }
    if (_registeredOn == null) return 'Enter the date of registration.';
    return null;
  }

  Future<void> _switch() async {
    setState(() => _switching = true);
    final params = {
      'p_gstin': _gstin,
      'p_registration_type': _type,
      'p_registered_on': _registeredOn!.toIso8601String().substring(0, 10),
      'p_business_state': _gstinState(_gstin) ?? '',
    };
    try {
      if (widget.switcher != null) {
        await widget.switcher!(params);
      } else {
        await Supabase.instance.client
            .rpc('switch_to_gst', params: params)
            .timeout(const Duration(seconds: 30));
        await BusinessSettings.syncFromCloud();
      }
      if (!mounted) return;
      setState(() => _step = 3);
      unawaited(_loadItemsToCheck());
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.hint == 'PAN_TAKEN') {
        await showPanTaken(context);
      } else {
        _snack(error.message);
      }
    } catch (error) {
      if (mounted) {
        _snack(
          _connectionMessage(
            error,
            fallback: 'Could not switch. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Products and services with no HSN/SAC code or GST rate.
  Future<void> _loadItemsToCheck() async {
    if (widget.switcher != null) {
      setState(() => _itemsToCheck = const []);
      return;
    }
    try {
      final rows = await Supabase.instance.client
          .from('products')
          .select(_ProductsPageState._columns)
          .eq('is_active', true)
          .or('hsn_sac_code.is.null,hsn_sac_code.eq.,gst_rate.is.null')
          .order('name')
          .limit(200);
      if (mounted) {
        setState(() => _itemsToCheck = List<Map<String, dynamic>>.from(rows));
      }
    } catch (_) {
      if (mounted) setState(() => _itemsToCheck = const []);
    }
  }

  Future<void> _editItem(Map<String, dynamic> item) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddProductPage(product: item)),
    );
    if (mounted) await _loadItemsToCheck();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step != 3,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _step == 3) Navigator.of(context).pop(true);
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Switch to GST invoices'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_step + 1) / 4),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: switch (_step) {
            0 => _note(context),
            1 => _details(context),
            2 => _confirm(context),
            _ => _done(context),
          },
        ),
      ),
    ),
  );

  List<Widget> _note(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Text('Step 1 of 3', style: theme.textTheme.labelMedium),
      const SizedBox(height: 6),
      Text(
        'From now on, your invoices will be tax invoices',
        style: theme.textTheme.headlineSmall,
      ),
      const SizedBox(height: 16),
      for (final point in gstSwitchNotePoints)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 7, right: 10),
                child: Icon(Icons.circle, size: 7),
              ),
              Expanded(
                child: Text(
                  point,
                  style: point.startsWith("You're responsible")
                      ? theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        )
                      : theme.textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      CheckboxListTile(
        key: const ValueKey('gst-switch-understood'),
        value: _understood,
        onChanged: (value) => setState(() => _understood = value ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text('I understand. My business is registered under GST.'),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _understood ? () => setState(() => _step = 1) : null,
        child: const Text('Continue'),
      ),
    ];
  }

  List<Widget> _details(BuildContext context) {
    final theme = Theme.of(context);
    final state = _gstinState(_gstin);
    final status = _lookup?['status']?.toString().trim() ?? '';
    final legalName = _lookup?['legal_name']?.toString().trim() ?? '';
    final problem = _detailsProblem;
    return [
      Text('Step 2 of 3', style: theme.textTheme.labelMedium),
      const SizedBox(height: 6),
      Text('Your GST details', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      Form(
        key: _detailsKey,
        child: LabeledField(
          label: 'GSTIN',
          required: true,
          child: TextFormField(
            key: const ValueKey('gst-switch-gstin'),
            controller: _gstinController,
            inputFormatters: upperCaseCodeFormatters(15),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (value) => gstinError(value, required: true),
            onChanged: (_) => setState(() {
              _lookup = null;
              _lookupError = null;
              if (_dateFromLookup) {
                _registeredOn = null;
                _dateFromLookup = false;
              }
            }),
            decoration: const InputDecoration(
              hintText: '15 characters, e.g. 29ABCDE1234F1Z5',
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const ValueKey('gst-switch-verify'),
          onPressed: _verifying ? null : _verify,
          icon: _verifying
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_active ? Icons.verified : Icons.verified_outlined),
          label: Text(_verifying ? 'Verifying…' : 'Verify GSTIN'),
        ),
      ),
      if (_lookupError != null) ...[
        const SizedBox(height: 8),
        Text(_lookupError!, style: TextStyle(color: theme.colorScheme.error)),
      ],
      if (_verified) ...[
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fact('Legal name', legalName.isEmpty ? 'Not given' : legalName),
              _fact('Status', status.isEmpty ? 'Not given' : status),
              _fact('State', state ?? 'Not known'),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      LabeledField(
        label: 'GST registration type',
        required: true,
        child: DropdownButtonFormField<String>(
          initialValue: _type,
          isExpanded: true,
          items: [
            for (final type in _types)
              DropdownMenuItem(value: type, child: Text(type)),
          ],
          onChanged: (value) => setState(() => _type = value ?? _type),
        ),
      ),
      const SizedBox(height: 16),
      LabeledField(
        label: 'Date of registration',
        required: true,
        child: InkWell(
          key: const ValueKey('gst-switch-date'),
          onTap: _pickDate,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
            ),
            child: Text(
              _registeredOn == null
                  ? 'Choose the date'
                  : screenDate(_registeredOn) +
                        (_dateFromLookup ? ' (from the GST portal)' : ''),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      LabeledField(
        label: 'Business state',
        child: Text(
          state ?? 'Shown from your GSTIN',
          style: theme.textTheme.bodyLarge,
        ),
      ),
      const SizedBox(height: 20),
      if (problem != null && _verified)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            problem,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
      Row(
        children: [
          TextButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            key: const ValueKey('gst-switch-details-continue'),
            onPressed: problem == null ? () => setState(() => _step = 2) : null,
            child: const Text('Continue'),
          ),
        ],
      ),
    ];
  }

  Widget _fact(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );

  List<Widget> _confirm(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Text('Step 3 of 3', style: theme.textTheme.labelMedium),
      const SizedBox(height: 6),
      Text('Check and switch', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fact('GSTIN', _gstin),
            _fact(
              'Legal name',
              _lookup?['legal_name']?.toString().trim() ?? 'Not given',
            ),
            _fact('Type', _type),
            _fact('Registered on', screenDate(_registeredOn)),
            _fact('State', _gstinState(_gstin) ?? 'Not known'),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'Your next invoice will be a TAX INVOICE. Invoices you already made '
        'stay plain invoices. Invoice numbers carry on in the same series; '
        'you can change the prefix in Settings if your accountant wants a new '
        'one.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        key: const ValueKey('gst-switch-confirm'),
        onPressed: _switching ? null : _switch,
        icon: _switching
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check),
        label: const Text('Switch to GST invoices'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _switching ? null : () => setState(() => _step = 1),
        child: const Text('Back'),
      ),
    ];
  }

  List<Widget> _done(BuildContext context) {
    final theme = Theme.of(context);
    final items = _itemsToCheck;
    return [
      const Icon(Icons.check_circle, color: SimplekColors.skyText, size: 48),
      const SizedBox(height: 10),
      Text(
        'Done. Your next invoice will be a tax invoice.',
        style: theme.textTheme.headlineSmall,
      ),
      const SizedBox(height: 20),
      if (items == null)
        const Center(child: CircularProgressIndicator())
      else if (items.isNotEmpty) ...[
        Text('Check your items', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '${items.length == 1 ? 'This item has' : 'These ${items.length} items have'} '
          'no HSN/SAC code or GST rate yet. Tap one to add them now, or do it '
          'later: each new invoice asks for them.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (final item in items)
                ListTile(
                  leading: Icon(
                    item['product_type'] == 'service'
                        ? Icons.sell_outlined
                        : Icons.inventory_2_outlined,
                  ),
                  title: Text(item['name']?.toString() ?? ''),
                  subtitle: Text(
                    [
                      if ((item['hsn_sac_code']?.toString().trim() ?? '')
                          .isEmpty)
                        'No HSN/SAC',
                      if (item['gst_rate'] == null) 'No GST rate',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _editItem(item),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Later'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () => _editItem(items.first),
              child: const Text('Add them now'),
            ),
          ],
        ),
      ] else
        FilledButton(
          key: const ValueKey('gst-switch-done'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Done'),
        ),
    ];
  }
}
