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

  /// Bumped after each download that changed the copy.
  static final changes = ValueNotifier(0);

  /// The phone apps keep a copy; the web app doesn't.
  static bool get supported =>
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
    _lifecycle = AppLifecycleListener(onResume: pullSoon);
    LiveSync.changes.addListener(pullSoon);
  }

  /// Closes the copy (another account, or log-out).
  static Future<void> stop() async {
    _soon?.cancel();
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
    _soon = Timer(const Duration(seconds: 2), () async {
      try {
        await pull();
      } catch (error) {
        debugPrint('Offline copy not updated: $error');
      }
    });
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
