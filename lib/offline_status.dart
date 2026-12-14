part of 'main.dart';

/// Sync and backup on Android, where changes upload in the background
/// (owner's answer of 14 Dec 2026).
const backgroundUploadNote =
    'Changes upload by themselves as soon as the phone is online, even when '
    'Simplek is closed.';

// Part O5 (change request 29 Nov 2026): showing the state.
// - A small banner while offline: "Offline · 3 invoices, 1 payment waiting
//   to upload". Tap it for More → Sync and backup.
// - On each invoice not yet uploaded, a small cloud icon with "Waiting"
//   (never colour alone).
// - After an upload, a quiet "All changes uploaded" for 2 seconds.
// - What the server refused stays on the phone; Sync and backup lists it
//   with the reason and "Edit and retry" (or "Keep theirs / Use mine" for an
//   invoice changed on another device). Nothing is thrown away silently.

/// The banner text, or null when there is nothing to say.
String? offlineBannerText({
  required bool offline,
  required List<OutboxItem> outbox,
  required bool justUploaded,
}) {
  final refused = outbox.where((item) => item.rejected).length;
  final waiting = waitingSentence(outbox.where((item) => !item.rejected));
  final parts = [
    if (offline) 'Offline',
    ?waiting,
    if (refused > 0)
      '$refused change${refused == 1 ? '' : 's'} need${refused == 1 ? 's' : ''} your attention',
  ];
  if (parts.isEmpty) return justUploaded ? 'All changes uploaded' : null;
  return parts.join(' · ');
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      OfflineSync.offline,
      OfflineSync.outbox,
      OfflineSync.justUploaded,
    ]),
    builder: (context, _) {
      final text = offlineBannerText(
        offline: OfflineSync.offline.value,
        outbox: OfflineSync.outbox.value,
        justUploaded: OfflineSync.justUploaded.value,
      );
      if (text == null) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final done = text == 'All changes uploaded';
      return Material(
        color: theme.colorScheme.surfaceContainerHighest,
        child: InkWell(
          key: const ValueKey('offline-banner'),
          onTap: done
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SyncCenterPage(),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(
                  done
                      ? Icons.cloud_done_outlined
                      : OfflineSync.offline.value
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_upload_outlined,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
                if (!done) const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The small "Waiting" mark on a document not uploaded yet.
class WaitingMark extends StatelessWidget {
  const WaitingMark({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.cloud_upload_outlined,
          size: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 3),
        Text('Waiting', style: theme.textTheme.labelSmall),
      ],
    );
  }
}

/// The "Waiting" mark while document [id] has a change on this phone that
/// hasn't uploaded yet (not for a refused one: Sync and backup lists those).
class WaitingFor extends StatelessWidget {
  const WaitingFor(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<OutboxItem>>(
        valueListenable: OfflineSync.outbox,
        builder: (context, outbox, _) =>
            outbox.any((item) => item.entityId == id && !item.rejected)
            ? const Padding(
                padding: EdgeInsets.only(top: 4),
                child: WaitingMark(),
              )
            : const SizedBox.shrink(),
      );
}

/// What a waiting or refused change is, in words.
String outboxItemTitle(OutboxItem item, OfflineCopy? copy) {
  final table = OutboxKind.table(item.kind);
  final row = copy?.byId(table, item.entityId);
  String named(String noun, Object? name) =>
      name == null || '$name'.trim().isEmpty ? noun : '$noun "$name"';
  return switch (item.kind) {
    OutboxKind.customer || OutboxKind.customerEdit => named(
      'Customer',
      row?['name'] ?? (item.payload['row'] as Map?)?['name'],
    ),
    OutboxKind.product || OutboxKind.productEdit => named(
      'Item',
      row?['name'] ?? (item.payload['row'] as Map?)?['name'],
    ),
    OutboxKind.invoice || OutboxKind.invoiceEdit =>
      'Invoice ${(item.payload['p_header'] as Map?)?['invoice_number'] ?? ''}'
          .trim(),
    OutboxKind.invoiceDelete => 'Deleting an invoice',
    OutboxKind.quotation || OutboxKind.quotationEdit =>
      'Quotation ${item.payload['number'] ?? ''}'.trim(),
    OutboxKind.quotationConvert =>
      'Invoice ${item.payload['p_invoice_number'] ?? ''} from a quotation'
          .trim(),
    OutboxKind.payment =>
      'Payment of ${rupees(Paise.parse(item.payload['p_amount']).inRupees)}',
    _ => 'A change',
  };
}

/// Sync and backup: what waits on this phone and what the server refused.
class PhoneQueueCard extends StatefulWidget {
  const PhoneQueueCard({super.key});

  @override
  State<PhoneQueueCard> createState() => _PhoneQueueCardState();
}

class _PhoneQueueCardState extends State<PhoneQueueCard> {
  bool _busy = false;
  String? _result;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      await action();
    } catch (error) {
      _result = _connectionMessage(error, fallback: '$error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _uploadNow() => _run(() async {
    final result = await OfflineUploader.upload();
    if (!result.offline) await OfflineSync.pull();
    _result = result.offline
        ? 'No internet connection. Everything stays on this phone and uploads by itself later.'
        : result.sent == 0 && result.refused == 0
        ? 'Nothing was waiting.'
        : 'Uploaded ${result.sent}.'
              '${result.refused > 0 ? ' ${result.refused} refused: see below.' : ''}';
  });

  /// Opens the change in its editor; saving it puts it back in the queue.
  Future<void> _editAndRetry(OutboxItem item) async {
    final copy = OfflineSync.copy;
    final table = OutboxKind.table(item.kind);
    final row = copy?.byId(table, item.entityId);
    if (table == 'customers' && row != null) {
      await _showCustomerForm(context, customer: row);
      OfflineSync.outboxChanged();
      return;
    }
    final Widget? page = switch (table) {
      'products' when row != null => AddProductPage(product: row),
      'invoices' when row != null => InvoiceBuilderPage(
        sourceInvoice: row,
        editExisting: true,
      ),
      'quotations' when row != null => QuotationBuilderPage(quotation: row),
      _ => null,
    };
    if (page == null) {
      // A payment, a delete or a conversion: try it again as it was.
      await _run(() async {
        await copy?.tables.addOutbox(item.kind, item.entityId, item.payload);
        OfflineSync.outboxChanged();
        await OfflineSync.syncNow();
      });
      return;
    }
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
    OfflineSync.outboxChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<List<OutboxItem>>(
      valueListenable: OfflineSync.outbox,
      builder: (context, outbox, _) {
        final waiting = outbox.where((item) => !item.rejected).toList();
        final refused = outbox.where((item) => item.rejected).toList();
        final sentence = waitingSentence(waiting);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This phone', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  sentence == null
                      ? 'Nothing is waiting to upload.'
                      : '${sentence[0].toUpperCase()}${sentence.substring(1)}.',
                ),
                // Part 6 (I1), and Android's background upload (14 Dec 2026).
                Text(
                  backgroundUploadSupported
                      ? backgroundUploadNote
                      : 'Changes upload by themselves while Simplek is open: '
                            'when you open it, come back to it, or get back online.',
                  style: theme.textTheme.bodySmall,
                ),
                if (OfflineSync.copy?.pulledAt != null)
                  Text(
                    'Last download: ${offlineAsOfText(OfflineSync.copy!.pulledAt).replaceFirst('Offline · as of ', '')}',
                    style: theme.textTheme.bodySmall,
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _uploadNow,
                  icon: const Icon(Icons.sync),
                  label: Text(_busy ? 'Uploading...' : 'Upload now'),
                ),
                if (_result != null) ...[
                  const SizedBox(height: 8),
                  Text(_result!),
                ],
                for (final item in refused) ...[
                  const Divider(height: 28),
                  Text(
                    outboxItemTitle(item, OfflineSync.copy),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  if (item.error == editConflictMarker) ...[
                    const Text(
                      'This invoice was changed on another device. '
                      'Keep theirs, or use the one on this phone? Both are '
                      'kept in the history.',
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => OfflineUploader.keepTheirs(item),
                                ),
                          child: const Text('Keep theirs'),
                        ),
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _run(() => OfflineUploader.useMine(item)),
                          child: const Text('Use mine'),
                        ),
                      ],
                    ),
                  ] else ...[
                    Text(
                      'Not accepted by the server: ${item.error ?? 'no reason given'}. '
                      'It stays on this phone.',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _editAndRetry(item),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit and retry'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shown once on this phone when a PDF is shared while offline.
Future<void> tellOfflineShareOnce(BuildContext context) async {
  if (!OfflineSync.offline.value) return;
  const key = 'offline_share_notice_seen';
  final preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(key) == true) return;
  await preferences.setBool(key, true);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      duration: Duration(seconds: 6),
      content: Text(
        "You're offline. WhatsApp and email will send it when you're back online.",
      ),
    ),
  );
}
