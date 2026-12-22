part of 'main.dart';

// Part O4 (change request 29 Nov 2026): the phone saves without internet
// and uploads by itself. When the server can't be reached, a customer, item,
// invoice, quotation, payment or delete is saved in the phone's copy and
// queued (the outbox in the phone's database). The uploader sends the queue
// in order when the internet is back: customers and items, then invoices
// (with their phone-series numbers), then payments, then edits and deletes.
// The server works out the amounts again, never refuses a phone-series
// invoice for the plan limit, and refuses an edit over a newer copy
// (EDIT_CONFLICT), which waits for "Keep theirs / Use mine" (O5).

/// Thrown before a server save of a record still waiting to upload.
class _SaveOnPhone implements Exception {
  const _SaveOnPhone();
}

/// Stops a server save of [id] while it waits to upload (see
/// [OfflineWrites.waiting]); the save site then keeps it on the phone.
void _queueIfWaiting(String id) {
  if (OfflineWrites.waiting(id)) throw const _SaveOnPhone();
}

/// True when a failed server save should be kept on the phone instead.
bool _keepOnPhone(Object error) =>
    error is _SaveOnPhone || _isOfflineError(error);

/// Said after a save made on the phone without internet.
const savedOnPhoneMessage =
    "Saved on this phone. It uploads by itself when you're back online.";

/// Saves a quotation and its items on the server (online, and when the
/// queue uploads it).
Future<Map<String, dynamic>> saveQuotationOnServer({
  required String id,
  required bool isEditing,
  required Map<String, dynamic> data,
  required String number,
  required List<Map<String, dynamic>> items,
}) async {
  final client = Supabase.instance.client;
  late final Map<String, dynamic> quote;
  if (isEditing) {
    quote = await client
        .from('quotations')
        .update({...data, 'quotation_number': number})
        .eq('id', id)
        .select('*')
        .single();
  } else {
    try {
      quote = await client
          .from('quotations')
          .insert({
            ...data,
            'id': id,
            'quotation_number': number,
            'status': 'draft',
          })
          .select('*')
          .single();
    } on PostgrestException catch (error) {
      // Saved by an earlier upload whose answer was lost: update it.
      final sameId = await client
          .from('quotations')
          .select('id')
          .eq('id', id)
          .maybeSingle();
      if (error.code != '23505' || sameId == null) rethrow;
      return saveQuotationOnServer(
        id: id,
        isEditing: true,
        data: data,
        number: number,
        items: items,
      );
    }
  }
  await client.from('quotation_items').delete().eq('quotation_id', id);
  if (items.isNotEmpty) {
    await client.from('quotation_items').insert([
      for (final item in items) {...item, 'quotation_id': id},
    ]);
  }
  return quote;
}

/// The items of an invoice or quotation, to edit or duplicate it; from the
/// phone's copy when offline (Part O4).
Future<List<Map<String, dynamic>>> documentItems(
  String table,
  String id,
) async {
  try {
    return List<Map<String, dynamic>>.from(
      await Supabase.instance.client
          .from(table == 'invoices' ? 'invoice_items' : 'quotation_items')
          .select(
            'product_id, item_name, quantity, uqc_code, unit_price, gst_rate, '
            'price_includes_gst, '
            'products(hsn_sac_code, product_type)',
          )
          .eq(table == 'invoices' ? 'invoice_id' : 'quotation_id', id),
    );
  } catch (error) {
    final copy = OfflineSync.localFor(error);
    final local = copy?.byId(table, id);
    if (copy == null || local == null) rethrow;
    return [
      for (final item in (local['items'] as List? ?? const []))
        {
          ...Map<String, dynamic>.from(item as Map),
          'products': copy.byId('products', '${item['product_id']}'),
        },
    ];
  }
}

/// Online, before a new invoice from this phone's series: the server never
/// refuses those for the plan limit (they may have been shared offline), so
/// the phone checks first, with the server's latest numbers.
Future<void> checkPlanLimitBeforePhoneInvoice() async {
  final copy = OfflineSync.copy;
  if (copy == null) return;
  await MyPlan.load();
  await checkPlanLimitOnPhone(copy);
}

/// Part O4: "the phone counts its own invoices. At the limit it shows the
/// limit message, as online. It only blocks when 'Enforce plan limits' is on
/// and the last count from the server says so." Throws the server's message.
Future<void> checkPlanLimitOnPhone(OfflineCopy copy) async {
  var plan = MyPlan.current.value;
  if (plan == null) {
    final saved = await copy.tables.meta('plan');
    if (saved != null) {
      try {
        plan = Map<String, dynamic>.from(jsonDecode(saved) as Map);
      } catch (_) {}
    }
  }
  final message = planLimitMessageOnPhone(plan, await copy.tables.outbox());
  if (message != null) {
    throw PostgrestException(
      message: message,
      code: 'P0001',
      hint: 'PLAN_LIMIT',
    );
  }
}

/// The limit message when this phone's new invoices would pass the plan,
/// else null. [plan] is the last `my_plan` from the server.
String? planLimitMessageOnPhone(
  Map<String, dynamic>? plan,
  Iterable<OutboxItem> outbox,
) {
  final allowed = (plan?['allowed'] as num?)?.toInt();
  if (plan == null || plan['enforced'] != true || allowed == null) return null;
  final waiting = outbox.where(
    (item) =>
        !item.rejected &&
        ((item.kind == OutboxKind.invoice &&
                item.payload['p_as_draft'] != true) ||
            item.kind == OutboxKind.quotationConvert),
  );
  final used = ((plan['used'] as num?)?.toInt() ?? 0) + waiting.length;
  if (used < allowed) return null;
  return plan['plan_code'] == 'free'
      ? "You've used your $allowed free invoices."
      : "You've used all $allowed invoices in your plan.";
}

abstract final class OfflineWrites {
  /// True while [id] has a change on this phone waiting to upload: a new
  /// save of it goes to the queue behind that change, not to the server
  /// (which may not have it yet).
  static bool waiting(String id) =>
      OfflineSync.outbox.value.any((item) => item.entityId == id);

  /// True when a save can be kept on this phone (the owner's phone copy).
  static bool get available => OfflineSync.active && OfflineSync.copy != null;

  static String _now() => DateTime.now().toUtc().toIso8601String();

  static Map<String, dynamic> _clean(Map<String, dynamic> row) =>
      Map<String, dynamic>.from(row)
        ..removeWhere((key, _) => key.startsWith('_'));

  static Future<bool> _waitingAsNew(String kind, String id) async {
    final copy = OfflineSync.copy;
    if (copy == null) return false;
    return (await copy.tables.outbox()).any(
      (item) => item.kind == kind && item.entityId == id,
    );
  }

  /// A customer, item or stock row (R21) saved on the phone; null when this
  /// phone keeps no copy (the save then fails as before).
  static Future<Map<String, dynamic>?> saveRecord(
    String table,
    Map<String, dynamic> row, {
    String? editingId,
  }) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return null;
    final id = editingId ?? '${row['id'] ?? const Uuid().v4()}';
    final existing = copy.byId(table, id);
    final local = <String, dynamic>{
      ...?existing,
      ...row,
      'id': id,
      if (table != 'stock_movements')
        'is_active': row['is_active'] ?? existing?['is_active'] ?? true,
      'created_at': existing?['created_at'] ?? _now(),
    };
    await copy.saveLocal(table, local);
    final (newKind, editKind) = switch (table) {
      'customers' => (OutboxKind.customer, OutboxKind.customerEdit),
      'stock_movements' => (
        OutboxKind.stockMovement,
        OutboxKind.stockMovementEdit,
      ),
      _ => (OutboxKind.product, OutboxKind.productEdit),
    };
    if (editingId == null || await _waitingAsNew(newKind, id)) {
      await copy.tables.addOutbox(newKind, id, {'row': _clean(local)});
    } else {
      await copy.tables.addOutbox(editKind, id, {
        'row': _clean(row)..remove('id'),
      });
    }
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return local;
  }

  /// An invoice saved on the phone (new, edited, a draft, or a draft
  /// issued), with the arguments `save_invoice` takes; null when this phone
  /// keeps no copy.
  static Future<Map<String, dynamic>?> saveInvoice({
    required String id,
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> items,
    required bool isEdit,
    required String prefix,
    required String description,
    required bool asDraft,
  }) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return null;
    final existing = copy.byId('invoices', id);
    final number = '${header['invoice_number'] ?? ''}'.trim().toUpperCase();
    final date = parseStoredDate(header['invoice_date']) ?? DateTime.now();
    if (number.isNotEmpty) {
      // A number already on this phone in the same year is refused, as the
      // server would.
      final year = financialYearStart(date);
      final taken = copy
          .rows('invoices')
          .any(
            (row) =>
                row['id'] != id &&
                '${row['invoice_number'] ?? ''}'.trim().toUpperCase() ==
                    number &&
                financialYearStart(
                      parseStoredDate(row['invoice_date']) ?? DateTime(0),
                    ) ==
                    year,
          );
      if (taken) {
        throw const PostgrestException(
          message: 'This invoice number is already used.',
          code: '23505',
        );
      }
    }
    // A new invoice (not a draft) counts towards the plan: the phone counts
    // its own against the last numbers from the server (O4).
    if (!asDraft && (existing == null || existing['status'] == 'draft')) {
      await checkPlanLimitOnPhone(copy);
    }
    final total = Paise.parse(header['total_amount']);
    final paid = Paise.parse(existing?['paid_amount']);
    final balance = total - paid;
    final status = asDraft
        ? 'draft'
        : paid.isZero
        ? 'sent'
        : balance.isNegative || balance.isZero
        ? 'paid'
        : 'partial';
    final local = <String, dynamic>{
      ...?existing,
      ...header,
      'id': id,
      'invoice_number': number.isEmpty ? null : number,
      'description': description.isEmpty ? null : description,
      'status': status,
      'paid_amount': paid.inRupees,
      'balance_amount': (balance.isNegative ? Paise.zero : balance).inRupees,
      'is_tax_invoice':
          existing?['is_tax_invoice'] ??
          (BusinessSettings.isGstRegistered.value ||
              !Paise.parse(header['tax_amount']).isZero),
      'created_at': existing?['created_at'] ?? _now(),
      'deleted_at': null,
      'items': items,
    };
    await copy.saveLocal('invoices', local);
    final waitingAsNew = !isEdit || await _waitingAsNew(OutboxKind.invoice, id);
    final params = <String, dynamic>{
      'p_invoice_id': id,
      'p_header': {
        ...header,
        // The copy this phone edited, so the server can tell when another
        // device changed it since.
        if (!waitingAsNew && existing?['updated_at'] != null)
          'base_updated_at': existing!['updated_at'],
      },
      'p_items': items,
      'p_is_edit': !waitingAsNew,
      'p_number_prefix': prefix,
      'p_description': description,
      'p_as_draft': asDraft,
    };
    await copy.tables.addOutbox(
      waitingAsNew ? OutboxKind.invoice : OutboxKind.invoiceEdit,
      id,
      params,
    );
    if (number.isNotEmpty) {
      await DeviceSeries.used('invoice', number, date);
    }
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return local;
  }

  /// A quotation saved on the phone; null when this phone keeps no copy.
  static Future<Map<String, dynamic>?> saveQuotation({
    required String id,
    required bool isEditing,
    required Map<String, dynamic> data,
    required String number,
    required List<Map<String, dynamic>> items,
  }) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return null;
    final existing = copy.byId('quotations', id);
    final local = <String, dynamic>{
      ...?existing,
      ...data,
      'id': id,
      'quotation_number': number,
      'status': existing?['status'] ?? 'draft',
      'is_gst_quotation':
          existing?['is_gst_quotation'] ??
          (BusinessSettings.isGstRegistered.value ||
              !Paise.parse(data['tax_amount']).isZero),
      'created_at': existing?['created_at'] ?? _now(),
      'items': items,
    };
    await copy.saveLocal('quotations', local);
    final waitingAsNew =
        !isEditing || await _waitingAsNew(OutboxKind.quotation, id);
    await copy.tables.addOutbox(
      waitingAsNew ? OutboxKind.quotation : OutboxKind.quotationEdit,
      id,
      {
        'data': data,
        'number': number,
        'items': items,
        'is_editing': !waitingAsNew,
      },
    );
    await DeviceSeries.used(
      'quotation',
      number,
      parseStoredDate(data['quotation_date']) ?? DateTime.now(),
    );
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return local;
  }

  /// A quotation converted on the phone into an invoice of the phone's
  /// series ([params] are `convert_quotation_to_invoice`'s); null when this
  /// phone keeps no copy or the quotation isn't on it.
  static Future<Map<String, dynamic>?> convertQuotation(
    Map<String, dynamic> params,
  ) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return null;
    final quotationId = '${params['p_quotation_id']}';
    final quotation = copy.byId('quotations', quotationId);
    final number = params['p_invoice_number']?.toString();
    if (quotation == null || number == null) return null;
    await checkPlanLimitOnPhone(copy);
    final items = [
      for (final item in (quotation['items'] as List? ?? const []))
        Map<String, dynamic>.from(item as Map)
          ..remove('id')
          ..remove('quotation_id'),
    ];
    if (items.isEmpty) return null;
    final id = '${params['p_invoice_id']}';
    final total = Paise.parse(quotation['total_amount']);
    final local = <String, dynamic>{
      'id': id,
      'invoice_number': number,
      'customer_name': quotation['customer_name'],
      'invoice_date': params['p_invoice_date'],
      'status': 'draft',
      'subtotal': Paise.sum(
        items.map((i) => Paise.parse(i['taxable_amount'])),
      ).inRupees,
      'tax_amount': Paise.sum(
        items.map((i) => Paise.parse(i['tax_amount'])),
      ).inRupees,
      'total_amount': total.inRupees,
      'paid_amount': 0,
      'balance_amount': total.inRupees,
      'terms': quotation['terms'],
      'place_of_supply': quotation['place_of_supply'],
      'tax_type': Paise.parse(quotation['igst_amount']).isZero
          ? 'cgst_sgst'
          : 'igst',
      'cgst_amount': quotation['cgst_amount'],
      'sgst_amount': quotation['sgst_amount'],
      'igst_amount': quotation['igst_amount'],
      'description': quotation['description'],
      'customer_gstin': quotation['is_gst_quotation'] == true
          ? quotation['customer_gstin']?.toString() ?? ''
          : '',
      'is_tax_invoice': quotation['is_gst_quotation'] ?? false,
      'created_at': _now(),
      'deleted_at': null,
      'items': items,
    };
    await copy.saveLocal('invoices', local);
    await copy.saveLocal('quotations', {
      ...quotation,
      'status': 'accepted',
      'converted_invoice_id': id,
    }, pending: quotation['_pending'] == true);
    await copy.tables.addOutbox(
      OutboxKind.quotationConvert,
      quotationId,
      params,
    );
    await DeviceSeries.used(
      'invoice',
      number,
      parseStoredDate(params['p_invoice_date']) ?? DateTime.now(),
    );
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return local;
  }

  /// A payment recorded on the phone (the arguments of
  /// `record_invoice_payment`); false when this phone keeps no copy.
  static Future<bool> recordPayment(Map<String, dynamic> params) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return false;
    final invoiceId = '${params['p_invoice_id']}';
    final invoice = copy.byId('invoices', invoiceId);
    if (invoice == null) return false;
    final id = '${params['p_client_request_id'] ?? const Uuid().v4()}';
    final amount = Paise.parse(params['p_amount']);
    final paid = Paise.parse(invoice['paid_amount']) + amount;
    final balance = Paise.parse(invoice['total_amount']) - paid;
    await copy.saveLocal('payments', {
      'id': id,
      'invoice_id': invoiceId,
      'amount': amount.inRupees,
      'payment_method': params['p_payment_method'],
      'payment_date': params['p_payment_date'],
      'reference_number': params['p_reference_number'],
      'notes': params['p_notes'],
      'created_at': _now(),
    });
    // The invoice shows the payment at once; the server's own figures
    // replace these after the upload.
    await copy.saveLocal('invoices', {
      ...invoice,
      'paid_amount': paid.inRupees,
      'balance_amount': (balance.isNegative ? Paise.zero : balance).inRupees,
      'status': balance.isNegative || balance.isZero ? 'paid' : 'partial',
    }, pending: invoice['_pending'] == true);
    await copy.tables.addOutbox(OutboxKind.payment, id, {
      ...params,
      'p_client_request_id': id,
    });
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return true;
  }

  /// An invoice deleted on the phone; false when this phone keeps no copy.
  /// The delete is uploaded after the invoice itself, so its number shows
  /// as deleted in the series, never as a gap.
  static Future<bool> deleteInvoice(String id) async {
    final copy = OfflineSync.copy;
    if (!available || copy == null) return false;
    // Gone from the phone at once, with its payments (also an invoice made
    // offline and still waiting to upload).
    for (final payment in copy.rows('payments').toList()) {
      if ('${payment['invoice_id']}' == id) {
        await copy.removeLocal('payments', '${payment['id']}');
      }
    }
    await copy.removeLocal('invoices', id);
    await copy.tables.addOutbox(OutboxKind.invoiceDelete, id, {
      'p_invoice_id': id,
    });
    OfflineSync.outboxChanged();
    OfflineSync.pullSoon();
    return true;
  }
}

/// The outcome of one upload attempt.
class UploadResult {
  const UploadResult({this.sent = 0, this.refused = 0, this.offline = false});
  final int sent;
  final int refused;

  /// Stopped because the server can't be reached; the rest waits.
  final bool offline;
}

abstract final class OfflineUploader {
  static Future<UploadResult>? _running;

  /// Uploads what waits on this phone, in order. One upload at a time.
  static Future<UploadResult> upload() {
    final copy = OfflineSync.copy;
    if (copy == null) return Future.value(const UploadResult());
    return _running ??= () async {
      try {
        return await _upload(copy);
      } finally {
        _running = null;
      }
    }();
  }

  static Future<UploadResult> _upload(OfflineCopy copy) async {
    var sent = 0;
    var refused = 0;
    for (final item in uploadOrder(await copy.tables.outbox())) {
      try {
        await _send(copy, item);
        await copy.tables.removeOutbox(item.seq);
        sent++;
      } catch (error) {
        // No internet, or the login needs refreshing: everything waits for
        // the next try; nothing is marked as refused.
        if (_isOfflineError(error) ||
            error is AuthException ||
            '$error'.contains('JWT')) {
          OfflineSync.outboxChanged();
          return UploadResult(sent: sent, refused: refused, offline: true);
        }
        refused++;
        final conflict =
            error is PostgrestException && error.hint == 'EDIT_CONFLICT';
        await copy.tables.markOutbox(
          item.seq,
          error: conflict
              ? editConflictMarker
              : error is PostgrestException
              ? error.message
              : '$error',
          rejected: true,
        );
      }
    }
    OfflineSync.outboxChanged();
    if (sent > 0) invoiceChanges.value++;
    return UploadResult(sent: sent, refused: refused);
  }

  static Future<void> _send(OfflineCopy copy, OutboxItem item) async {
    final client = Supabase.instance.client;
    final payload = item.payload;
    switch (item.kind) {
      case OutboxKind.customer ||
          OutboxKind.product ||
          OutboxKind.stockMovement:
        final table = OutboxKind.table(item.kind);
        final row = Map<String, dynamic>.from(payload['row'] as Map);
        Map<String, dynamic> saved;
        try {
          saved = await client.from(table).insert(row).select().single();
        } on PostgrestException catch (error) {
          // Already saved by an earlier upload whose answer was lost.
          if (error.code != '23505') rethrow;
          // A stock row is never changed afterwards: read it back.
          saved = item.kind == OutboxKind.stockMovement
              ? await client
                    .from(table)
                    .select()
                    .eq('id', item.entityId)
                    .single()
              : await client
                    .from(table)
                    .update(Map.of(row)..remove('id'))
                    .eq('id', item.entityId)
                    .select()
                    .single();
        }
        await copy.markUploaded(table, saved);
      case OutboxKind.customerEdit ||
          OutboxKind.productEdit ||
          OutboxKind.stockMovementEdit:
        final table = OutboxKind.table(item.kind);
        final saved = await client
            .from(table)
            .update(Map<String, dynamic>.from(payload['row'] as Map))
            .eq('id', item.entityId)
            .select()
            .single();
        await copy.markUploaded(table, saved);
      case OutboxKind.invoice || OutboxKind.invoiceEdit:
        final saved = Map<String, dynamic>.from(
          await client.rpc('save_invoice', params: payload) as Map,
        );
        await copy.markUploaded('invoices', saved);
      case OutboxKind.quotation || OutboxKind.quotationEdit:
        final saved = await saveQuotationOnServer(
          id: item.entityId,
          isEditing: payload['is_editing'] == true,
          data: Map<String, dynamic>.from(payload['data'] as Map),
          number: '${payload['number']}',
          items: [
            for (final row in (payload['items'] as List? ?? const []))
              Map<String, dynamic>.from(row as Map),
          ],
        );
        await copy.markUploaded('quotations', saved);
      case OutboxKind.quotationConvert:
        final saved = Map<String, dynamic>.from(
          await client.rpc('convert_quotation_to_invoice', params: payload)
              as Map,
        );
        await copy.markUploaded('invoices', saved);
        final quotation = copy.byId('quotations', item.entityId);
        if (quotation != null && quotation['_pending'] != true) {
          await copy.markUploaded('quotations', quotation);
        }
      case OutboxKind.payment:
        await client.rpc('record_invoice_payment', params: payload);
        final local = copy.byId('payments', item.entityId);
        if (local != null) await copy.markUploaded('payments', local);
      case OutboxKind.invoiceDelete:
        await client.rpc('delete_invoice', params: payload);
      default:
        throw StateError('Unknown change ${item.kind}');
    }
  }

  /// "Use mine" after an edit conflict: sends this phone's copy again and
  /// replaces the server's (both are kept in the audit log).
  static Future<void> useMine(OutboxItem item) async {
    final copy = OfflineSync.copy;
    if (copy == null) return;
    await _logConflict(item, 'use_mine');
    final params = Map<String, dynamic>.from(item.payload);
    params['p_header'] = {
      ...Map<String, dynamic>.from(params['p_header'] as Map),
      'force': true,
    };
    await copy.tables.removeOutbox(item.seq);
    await copy.tables.addOutbox(item.kind, item.entityId, params);
    OfflineSync.outboxChanged();
    await OfflineSync.syncNow();
  }

  /// "Keep theirs" after an edit conflict: this phone's edit is dropped and
  /// the server's copy downloaded.
  static Future<void> keepTheirs(OutboxItem item) async {
    final copy = OfflineSync.copy;
    if (copy == null) return;
    await _logConflict(item, 'keep_theirs');
    final table = OutboxKind.table(item.kind);
    final items = switch (table) {
      'invoices' => ', items:invoice_items(*)',
      'quotations' => ', items:quotation_items(*)',
      _ => '',
    };
    final theirs = await Supabase.instance.client
        .from(table)
        .select('*$items')
        .eq('id', item.entityId)
        .maybeSingle();
    await copy.tables.removeOutbox(item.seq);
    if (theirs == null) {
      await copy.removeLocal(table, item.entityId);
    } else {
      await copy.markUploaded(table, theirs);
    }
    OfflineSync.outboxChanged();
    await OfflineSync.syncNow();
  }
}

/// Both copies go to the audit log, whichever is kept (needs internet).
Future<void> _logConflict(OutboxItem item, String choice) =>
    Supabase.instance.client.rpc(
      'log_edit_conflict',
      params: {
        'p_invoice_id': item.entityId,
        'p_choice': choice,
        'p_mine': item.payload,
      },
    );

/// Marks a change refused because another device changed the same invoice.
const editConflictMarker = 'EDIT_CONFLICT';
