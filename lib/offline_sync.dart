part of 'main.dart';

// Part O (change request 29 Nov 2026): the phone app works offline.
// O1: a full copy of the business in the phone's own database, downloaded
// after the first login ("Getting your data ready for offline use…") and
// kept up to date when the app opens, comes back to the screen, or the
// server says something changed. The web app works online and never opens
// a copy; an accountant viewing someone else's business stays online.

abstract final class OfflineSync {
  /// The signed-in owner's copy on this phone; null on the web, before
  /// login, or when the database could not be opened.
  static OfflineCopy? copy;
  static String? _account;
  static Future<void>? _pulling;
  static AppLifecycleListener? _lifecycle;
  static Timer? _soon;
  static Timer? _every;
  static StreamSubscription<List<ConnectivityResult>>? _connectivity;

  /// Part O4/O5: what waits on this phone to upload, and what the server
  /// refused (kept on the phone until the user acts).
  static final outbox = ValueNotifier<List<OutboxItem>>(const []);

  /// Part O5: true while the phone has no internet (the banner says
  /// "Offline"). Set by the connection, and by any call that fails offline.
  static final offline = ValueNotifier(false);

  /// Part O5: "All changes uploaded", for 2 seconds after an upload.
  static final justUploaded = ValueNotifier(false);

  /// Reads the outbox again after a change to it.
  static void outboxChanged() {
    final open = copy;
    if (open == null) {
      outbox.value = const [];
      return;
    }
    unawaited(
      open.tables.outbox().then((items) {
        if (copy == open) outbox.value = items;
        // Android: uploads as soon as the phone is online, even if Simplek
        // is closed by then (owner's answer of 14 Dec 2026).
        if (items.any((item) => !item.rejected)) unawaited(uploadWhenOnline());
      }),
    );
  }

  /// Uploads what waits, then downloads what changed. Errors are kept quiet:
  /// offline, it simply waits for the next chance.
  static Future<void> syncNow() async {
    if (copy == null) return;
    final hadWaiting = outbox.value.any((item) => !item.rejected);
    try {
      final result = await OfflineUploader.upload();
      if (result.offline) {
        offline.value = true;
        return;
      }
      // R8/R9: a business profile saved offline.
      await BusinessSettings.uploadPendingProfile();
      await pull();
      offline.value = false;
      servedLocally.value = false;
      final open = copy;
      if (open == null) return;
      final left = await open.tables.outbox();
      outbox.value = left;
      if (hadWaiting && result.sent > 0 && !left.any((i) => !i.rejected)) {
        justUploaded.value = true;
        Timer(const Duration(seconds: 2), () => justUploaded.value = false);
      }
    } catch (error) {
      debugPrint('Offline sync waits: $error');
    }
  }

  /// Bumped after each download that changed the copy.
  static final changes = ValueNotifier(0);

  /// Part O3: true while the screens show the phone's own copy because the
  /// server can't be reached ("Offline · as of …").
  static final servedLocally = ValueNotifier(false);

  /// The copy to read instead, when [error] means "no internet" and this is
  /// the owner's phone with a full copy; null otherwise (show the error).
  static OfflineCopy? localFor(Object error) {
    final open = copy;
    if (!active || open == null || !_isOfflineError(error)) return null;
    servedLocally.value = true;
    offline.value = true;
    return open;
  }

  /// The phone apps keep a copy; the web app doesn't.
  static bool get supported =>
      // R16: the demo never opens a copy on this device.
      !DemoMode.on &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// True when the owner's copy is complete and in use (not while an
  /// accountant views another business).
  static bool get active =>
      copy?.complete == true && BusinessAccess.viewing.value == null;

  /// True when the copy is open but its first full download hasn't finished.
  static bool get needsFirstDownload =>
      copy != null && copy!.complete != true && !skipped;

  /// "Continue online for now" on the first download: not asked again until
  /// the next login; the download is tried again in the background.
  static bool skipped = false;

  /// Opens [userId]'s copy on this phone (once per login).
  static Future<void> start(String userId) async {
    if (!supported) return;
    if (_account == userId && copy != null) return;
    await stop();
    skipped = false;
    try {
      final opened = OfflineCopy(await openLocalTables(userId));
      await opened.load();
      copy = opened;
      _account = userId;
    } catch (error) {
      debugPrint('Offline copy not available: $error');
      copy = null;
      _account = null;
      return;
    }
    unawaited(DeviceSeries.start(copy!));
    unawaited(startBackgroundUpload());
    outboxChanged();
    _lifecycle = AppLifecycleListener(onResume: pullSoon);
    LiveSync.changes.addListener(pullSoon);
    // Part O4: upload when the phone comes back online, and every 15
    // minutes while the app is open.
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      final none = results.every((r) => r == ConnectivityResult.none);
      if (none) {
        offline.value = true;
      } else {
        pullSoon();
      }
    });
    unawaited(
      Connectivity().checkConnectivity().then((results) {
        if (results.every((r) => r == ConnectivityResult.none)) {
          offline.value = true;
        }
      }),
    );
    _every = Timer.periodic(const Duration(minutes: 15), (_) => pullSoon());
    pullSoon();
  }

  /// Closes the copy (another account, or log-out).
  static Future<void> stop() async {
    _soon?.cancel();
    _every?.cancel();
    _every = null;
    unawaited(_connectivity?.cancel());
    _connectivity = null;
    outbox.value = const [];
    offline.value = false;
    DeviceSeries.stop();
    _lifecycle?.dispose();
    _lifecycle = null;
    LiveSync.changes.removeListener(pullSoon);
    final open = copy;
    copy = null;
    _account = null;
    if (open != null) {
      try {
        await open.tables.close();
      } catch (_) {}
    }
  }

  /// Log-out: forgets the copy on this phone (changes still waiting to
  /// upload stay, for the next login to this account) and closes it.
  static Future<void> forget() async {
    final open = copy;
    if (open != null) {
      try {
        await open.forget();
      } catch (_) {}
    }
    await stop();
  }

  /// One table's changes from the server.
  static Future<Map<String, dynamic>> _fetch(
    String table,
    DateTime? since,
  ) async {
    final result = await Supabase.instance.client
        .rpc(
          'offline_changes',
          params: {
            'p_table': table,
            'p_since': since?.toUtc().toIso8601String(),
          },
        )
        .timeout(const Duration(seconds: 60));
    return Map<String, dynamic>.from(result as Map);
  }

  /// Downloads what changed (everything the first time). One download at a
  /// time; a second call waits for the running one.
  static Future<void> pull({
    bool full = false,
    void Function(int done, int of)? onProgress,
  }) {
    final open = copy;
    if (open == null) return Future.value();
    return _pulling ??= () async {
      try {
        final before = open.version;
        await open.pull(_fetch, full: full, onProgress: onProgress);
        // Part O4: the plan's last numbers, for the limit check offline.
        await MyPlan.load();
        final plan = MyPlan.current.value;
        if (plan != null) await open.tables.setMeta('plan', jsonEncode(plan));
        if (open.version != before) {
          changes.value++;
          invoiceChanges.value++;
        }
      } finally {
        _pulling = null;
      }
    }();
  }

  /// A download in the background, a moment from now; errors are ignored
  /// (offline, it simply waits for the next chance).
  static void pullSoon() {
    if (copy == null) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), syncNow);
  }
}

/// After the first login on a phone: the full download, with progress.
class OfflineFirstDownloadPage extends StatefulWidget {
  const OfflineFirstDownloadPage({super.key, required this.onFinished});

  /// Runs when the copy is ready, or when the user carries on without it.
  final VoidCallback onFinished;

  @override
  State<OfflineFirstDownloadPage> createState() =>
      _OfflineFirstDownloadPageState();
}

class _OfflineFirstDownloadPageState extends State<OfflineFirstDownloadPage> {
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _error = null;
      _progress = 0;
    });
    try {
      await OfflineSync.pull(
        full: true,
        onProgress: (done, of) {
          if (mounted) setState(() => _progress = of == 0 ? 0 : done / of);
        },
      );
      if (mounted) widget.onFinished();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _connectionMessage(
            error,
            fallback: "Couldn't get your data ready. Please try again.",
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_download_outlined,
                    size: 48,
                    color: SimplekColors.skyText,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Getting your data ready for offline use…',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Once this is done, you can make invoices, record '
                    'payments and see your reports without internet.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  if (_error == null) ...[
                    LinearProgressIndicator(
                      key: const ValueKey('offline-first-progress'),
                      value: _progress,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(_progress * 100).round()}%',
                      style: theme.textTheme.bodySmall,
                    ),
                  ] else ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _run,
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      onPressed: () {
                        OfflineSync.skipped = true;
                        widget.onFinished();
                      },
                      child: const Text('Continue online for now'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Part O2: each phone has its own invoice series (owner, 29 Nov 2026).

abstract final class DeviceSeries {
  static const _installKey = 'device_install_id';
  static const _noticeKey = 'device_series_notice_seen';

  /// This phone's code for the signed-in owner's business (P1, P2, …);
  /// null on the web, for an accountant viewing another business, or before
  /// the server first gave one.
  static String? get code =>
      OfflineSync.copy != null && BusinessAccess.viewing.value == null
      ? _code
      : null;
  static String? _code;

  /// Remembers the code kept on the phone and asks the server for it
  /// (online), so the phone can number invoices without internet.
  static Future<void> start(OfflineCopy copy) async {
    _code = await copy.tables.meta('device_code');
    try {
      final preferences = await SharedPreferences.getInstance();
      var install = preferences.getString(_installKey);
      if (install == null || install.isEmpty) {
        install = const Uuid().v4();
        await preferences.setString(_installKey, install);
      }
      final result = await Supabase.instance.client
          .rpc(
            'register_device',
            params: {
              'p_install_id': install,
              'p_device_name': await _deviceName(),
            },
          )
          .timeout(const Duration(seconds: 20));
      final given = (result as Map)['code']?.toString();
      if (given != null && given.isNotEmpty) {
        _code = given;
        await copy.tables.setMeta('device_code', given);
      }
    } catch (error) {
      debugPrint('Device series not refreshed: $error');
    }
  }

  static void stop() => _code = null;

  static Future<String> _deviceName() async {
    try {
      final info = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = await info.androidInfo;
        final brand = android.brand.isEmpty
            ? ''
            : '${android.brand[0].toUpperCase()}${android.brand.substring(1)} ';
        return '$brand${android.model}'.trim();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = await info.iosInfo;
        return ios.name.isEmpty ? ios.model : ios.name;
      }
    } catch (_) {}
    return '';
  }

  static String _numberField(String kind) =>
      kind == 'invoice' ? 'invoice_number' : 'quotation_number';
  static String _dateField(String kind) =>
      kind == 'invoice' ? 'invoice_date' : 'quotation_date';

  /// The next number of this phone's series, worked out on the phone; null
  /// when this isn't the owner's phone copy (the server then numbers it).
  static Future<String?> next(String kind, String prefix, DateTime date) async {
    final series = code;
    final copy = OfflineSync.copy;
    if (series == null || copy == null) return null;
    final stored = int.tryParse(
      await copy.tables.meta(deviceCounterKey(kind, series, date)) ?? '',
    );
    return nextDeviceNumber(
      prefix: prefix,
      date: date,
      code: series,
      storedCounter: stored ?? 0,
      documents: [
        for (final row in copy.rows(
          kind == 'invoice' ? 'invoices' : 'quotations',
        ))
          (
            number: row[_numberField(kind)]?.toString(),
            date: parseStoredDate(row[_dateField(kind)]),
          ),
      ],
    );
  }

  /// After a save (or a "number already used"): this phone never offers
  /// [number] again.
  static Future<void> used(String kind, String? number, DateTime date) async {
    final parsed = parseDeviceNumber(number);
    final copy = OfflineSync.copy;
    if (parsed == null || copy == null || parsed.code != code) return;
    final key = deviceCounterKey(kind, parsed.code, date);
    final stored = int.tryParse(await copy.tables.meta(key) ?? '') ?? 0;
    if (parsed.counter > stored) {
      await copy.tables.setMeta(key, '${parsed.counter}');
    }
  }

  /// Shown once on this phone, the first time it numbers an invoice itself.
  static Future<void> showNoticeOnce(
    BuildContext context,
    String number,
  ) async {
    final series = code;
    if (series == null) return;
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_noticeKey) == true) return;
    await preferences.setBool(_noticeKey, true);
    if (!context.mounted) return;
    final first = number.replaceFirst(RegExp(r'-\d+$'), '-01');
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('This phone has its own invoice series, $series'),
        content: Text(
          'Invoices made here are numbered $first, $series-02 and so on, '
          'even without internet. Invoices on the web continue as before.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

/// Settings → Tax and numbering and Admin → Businesses: every series of the
/// business with its device, last number and when it was last seen.
class DeviceSeriesCard extends StatefulWidget {
  const DeviceSeriesCard({super.key, this.businessId});

  /// The business to show (super admin); the signed-in owner's when null.
  final String? businessId;

  @override
  State<DeviceSeriesCard> createState() => _DeviceSeriesCardState();
}

class _DeviceSeriesCardState extends State<DeviceSeriesCard> {
  List<Map<String, dynamic>>? _series;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await Supabase.instance.client.rpc(
        'device_series',
        params: {'p_business': widget.businessId},
      );
      if (!mounted) return;
      setState(
        () => _series = [
          for (final row in (result as List? ?? const []))
            Map<String, dynamic>.from(row as Map),
        ],
      );
    } catch (_) {
      // Offline or an older server: the card stays hidden.
    }
  }

  @override
  Widget build(BuildContext context) {
    final series = _series;
    if (series == null || series.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Invoice series', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'The web app uses the main series. Each phone numbers its own '
            'invoices, so it works without internet.',
            style: theme.textTheme.bodySmall,
          ),
          for (final row in series) ...[
            const Divider(height: 20),
            Text(
              [
                row['code'],
                if ('${row['device_name'] ?? ''}'.isNotEmpty)
                  row['device_name'],
                if (row['code'] == DeviceSeries.code) 'this phone',
              ].join(', '),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              [
                row['last_invoice'] == null
                    ? 'No invoices yet'
                    : 'Last ${row['last_invoice']}',
                if (parseStoredDate(row['last_seen_at']) != null)
                  'last seen ${screenDate(parseStoredDate(row['last_seen_at'])!)}',
              ].join(', '),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Part O2: one series of GSTR-1 "documents issued" in words.
String documentsIssuedLine(Map<String, dynamic> row) {
  final total = (row['total'] as num?)?.toInt() ?? 0;
  final cancelled = (row['cancelled'] as num?)?.toInt() ?? 0;
  return [
    '$total invoice${total == 1 ? '' : 's'}',
    if (cancelled > 0) '$cancelled cancelled or deleted',
    if (cancelled > 0) '${total - cancelled} net issued',
  ].join(', ');
}

/// Part O3: "Offline · as of 29 Nov, 10:15 pm", when the time of the last
/// download is known.
String offlineAsOfText(DateTime? pulledAt) {
  if (pulledAt == null) return 'Offline';
  const months = [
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
  final local = pulledAt.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final half = local.hour < 12 ? 'am' : 'pm';
  return 'Offline · as of ${local.day} ${months[local.month - 1]}, '
      '$hour:$minute $half';
}

/// Shown on Home and Reports while they come from the phone's own copy.
class OfflineAsOfNote extends StatelessWidget {
  const OfflineAsOfNote({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: OfflineSync.servedLocally,
    builder: (context, local, _) {
      if (!local) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                offlineAsOfText(OfflineSync.copy?.pulledAt),
                key: const ValueKey('offline-as-of'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    },
  );
}
