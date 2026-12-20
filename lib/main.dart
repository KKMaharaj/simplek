import 'dart:async';
import 'dart:math';
import 'document_defaults.dart';
import 'document_text.dart';
import 'document_sharing.dart';
import 'invoice_palette.dart';
import 'share_text.dart';
import 'whatsapp_contact.dart';
import 'modern_ui.dart';
import 'offline_queue.dart';
import 'document_pdf.dart';
import 'money.dart';
import 'live_sync.dart';
import 'app_lock.dart';
import 'business_access.dart';
import 'platform/background_upload.dart';
import 'platform/local_files.dart';
import 'signature_pad.dart';
import 'image_editor.dart';

import 'app_version.dart';
import 'pin_address.dart';
import 'offline/device_series.dart';
import 'offline/local_queries.dart';
import 'offline/local_tables.dart';
import 'offline/outbox_order.dart';
import 'offline/offline_copy.dart';
import 'motion.dart';
import 'date_presets.dart';
import 'paging.dart';
import 'url_state.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:excel_plus/excel_plus.dart' as xlsx;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
part 'accountant_invites.dart';
part 'welcome_tour.dart';
part 'business_forms.dart';
part 'business_details.dart';
part 'settings_save.dart';
part 'home_dashboard.dart';
part 'record_picker.dart';
part 'customer_form.dart';
part 'document_parts.dart';
part 'invoice_delete.dart';
part 'item_documents.dart';
part 'server_lists.dart';
part 'privacy_pages.dart';
part 'session.dart';
part 'admin_pages.dart';
part 'tally_pages.dart';
part 'password_reset.dart';
part 'gst_switch.dart';
part 'offline_sync.dart';
part 'offline_writes.dart';
part 'offline_status.dart';

final invoiceChanges = ValueNotifier<int>(0);

Future<void> _removeCatalogEntry(
  BuildContext context,
  String table,
  Map<String, dynamic> record,
  Future<void> Function() reload,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete ${record['name']}?'),
      content: const Text(
        'Remove this entry from your active list and new-document pickers. Existing invoices and quotations will stay unchanged.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Please sign in again.');
    }
    // Archive, never cascade-delete historical documents or their references.
    try {
      _queueIfWaiting('${record['id']}');
      await Supabase.instance.client
          .from(table)
          .update({'is_active': false})
          .eq('id', record['id'])
          .eq('user_id', user.id)
          .select('id')
          .single();
    } catch (error) {
      // Part O4: offline, archived on the phone and uploaded later.
      if (!_keepOnPhone(error) ||
          await OfflineWrites.saveRecord(table, {
                'is_active': false,
              }, editingId: '${record['id']}') ==
              null) {
        rethrow;
      }
    }
    final cached = await OfflineStore.readList(table);
    cached.removeWhere((row) => row['id'] == record['id']);
    await OfflineStore.writeList(table, cached);
    invoiceChanges.value++;
    await reload();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unable to delete entry: $error')));
    }
  }
}

String _titleCase(String value) =>
    value.replaceAllMapped(RegExp(r'\S+'), (match) {
      final word = match.group(0)!;
      if (word.length <= 3 && word == word.toUpperCase()) return word;
      return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
    });

/// Part G: whether a saved invoice (or, with [flag] 'is_gst_quotation', a
/// quotation) is a GST document. Uses the document's own flag, so a switch
/// to GST never turns old plain invoices into tax invoices; a row without the
/// flag falls back to the business setting or the tax on it.
bool savedDocumentIsGst(
  Map<String, dynamic> row, {
  String flag = 'is_tax_invoice',
}) {
  final saved = row[flag];
  if (saved is bool) return saved;
  return BusinessSettings.isGstRegistered.value ||
      (row['tax_type']?.toString() ?? 'none') != 'none' ||
      Paise.parse(row['tax_amount']) > Paise.zero;
}

Future<void> showGstinResult(BuildContext context, String message) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('GSTIN verification'),
      content: SingleChildScrollView(child: Text(message)),
    ),
  );
  final completion = navigator.push(route);
  final timer = Timer(const Duration(seconds: 2), () {
    if (route.isActive) navigator.removeRoute(route);
  });
  try {
    await completion;
  } finally {
    timer.cancel();
  }
}

class _TitleCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: _titleCase(newValue.text));
}

String _normaliseIndianMobile(String value) {
  var digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.length > 10 && digits.startsWith('91')) {
    digits = digits.substring(2);
  }
  if (digits.length > 10 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return digits.length > 10 ? digits.substring(0, 10) : digits;
}

String _upiPaymentUri(String upiId, String payeeName) => Uri(
  scheme: 'upi',
  host: 'pay',
  queryParameters: {
    'pa': upiId.trim().toLowerCase(),
    if (payeeName.trim().isNotEmpty) 'pn': payeeName.trim(),
    'cu': 'INR',
  },
).toString();

bool _isValidUpiId(String value) =>
    RegExp(r'^[A-Za-z0-9._-]{2,}@[A-Za-z0-9.-]{2,}$').hasMatch(value.trim());

String? _prefixValidator(String? value) =>
    RegExp(r'^[A-Za-z0-9-]{1,20}$').hasMatch(value?.trim() ?? '')
    ? null
    : 'Use 1-20 letters, numbers, or hyphens';

/// GST rules allow at most 16 characters in an invoice number. Numbers look
/// like PREFIX/2026-27/NN, so the prefix plus 11 characters (13 from the
/// 100th document) must fit. Returns a warning to show, or null.
String? prefixLengthWarning(String prefix) {
  final clean = prefix.trim();
  if (clean.isEmpty) return null;
  final length = clean.length + '/2026-27/01'.length;
  if (length > 16) {
    return 'Numbers like $clean/2026-27/01 have $length characters. GST allows 16. '
        'Use a prefix of 5 characters or fewer.';
  }
  if (length + 1 > 16) {
    return 'From the 100th document a year, numbers would pass the 16-character GST limit. '
        'A prefix of 4 characters or fewer avoids this.';
  }
  return null;
}

/// Shows [prefixLengthWarning] for the prefix fields as the user types.
class _PrefixLengthWarning extends StatelessWidget {
  const _PrefixLengthWarning(this.controllers);
  final List<TextEditingController> controllers;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(controllers),
    builder: (context, _) {
      final warnings = {
        for (final controller in controllers)
          ?prefixLengthWarning(controller.text),
      };
      if (warnings.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: SimplekColors.warning,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                warnings.join('\n'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    },
  );
}

bool _isOfflineError(Object error) {
  if (isNetworkError(error)) return true;
  final message = error.toString().toLowerCase();
  return message.contains('socketexception') ||
      message.contains('failed host lookup') ||
      message.contains('network is unreachable') ||
      message.contains('connection refused') ||
      message.contains('connection reset') ||
      message.contains('clientexception');
}

/// Tells the user about queued work the server refused, which will not retry.
Future<void> _showSyncRejections(
  BuildContext context,
  String name,
  String Function(Map<String, dynamic> item) describe,
) async {
  if (!context.mounted) return;
  final rejected = await OfflineStore.takeRejected(name);
  if (rejected.isEmpty || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Some offline changes were not saved'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in rejected)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${describe(Map<String, dynamic>.from(entry['item'] as Map))}\n'
                  '${entry['reason']}',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _IndianMobileFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = _normaliseIndianMobile(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class OfflineStore {
  static String _key(String name) {
    final userId =
        Supabase.instance.client.auth.currentUser?.id ?? 'signed_out';
    return 'offline_${userId}_$name';
  }

  static Future<List<Map<String, dynamic>>> readList(String name) async {
    // Part O1: the phone's full copy, once it has one.
    final copy = OfflineSync.copy;
    if (OfflineSync.active && copy != null && copiedTables.contains(name)) {
      return [
        for (final row in copy.rows(name))
          if (row['is_active'] != false) Map<String, dynamic>.from(row),
      ];
    }
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_key(name));
    if (encoded == null || encoded.isEmpty) return [];
    try {
      return List<Map<String, dynamic>>.from(jsonDecode(encoded) as List);
    } catch (_) {
      return [];
    }
  }

  static Future<void> writeList(
    String name,
    List<Map<String, dynamic>> rows,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key(name), jsonEncode(rows));
  }

  /// Adds the rows of a page the lists just loaded to the offline copy,
  /// replacing rows with the same id and keeping the others, so search
  /// still finds what was seen before while offline (CR-25B B2: lists load a
  /// page at a time).
  static Future<void> mergeCached(
    String name,
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = {for (final row in rows) row['id']};
    final cached = await readList(name);
    cached.removeWhere((row) => ids.contains(row['id']));
    await writeList(name, [...rows, ...cached]);
  }

  static Future<void> addCached(String name, Map<String, dynamic> row) async {
    final rows = await readList(name);
    rows.removeWhere((item) => item['id'] == row['id']);
    rows.insert(0, {...row, 'offline_pending': true});
    await writeList(name, rows);
  }

  static const _queueNames = [
    'customers',
    'products',
    'invoice_drafts',
    'payments',
  ];

  /// How many items per kind are waiting on this device for this account.
  static Future<Map<String, int>> pendingCounts() async => {
    for (final name in _queueNames)
      name: (await readList('${name}_queue')).length,
  };

  /// Items waiting on this device under accounts other than the current one.
  static Future<int> pendingOnOtherAccounts() async {
    final preferences = await SharedPreferences.getInstance();
    final own = _key('');
    var count = 0;
    for (final key in preferences.getKeys()) {
      if (!key.startsWith('offline_') || key.startsWith(own)) continue;
      if (!_queueNames.any((name) => key.endsWith('_${name}_queue'))) continue;
      try {
        count +=
            (jsonDecode(preferences.getString(key) ?? '[]') as List).length;
      } catch (_) {}
    }
    return count;
  }

  /// Uploads everything waiting for this account. Returns how many were sent.
  static Future<int> syncAll() async {
    if (Supabase.instance.client.auth.currentUser == null) return 0;
    var sent = 0;
    for (final step in <Future<int> Function()>[
      () => flush('customers', 'customers'),
      () => flush('products', 'products'),
      flushInvoiceDrafts,
      flushPayments,
    ]) {
      try {
        sent += await step();
      } catch (_) {}
    }
    return sent;
  }

  static Future<void> enqueue(String name, Map<String, dynamic> payload) =>
      OfflineQueue.add(_key('${name}_queue'), payload);

  /// Items the server refused during sync, cleared once returned.
  static Future<List<Map<String, dynamic>>> takeRejected(String name) =>
      OfflineQueue.takeRejected(_key('${name}_rejected'));

  static Future<int> _drain(
    String name,
    Future<void> Function(Map<String, dynamic> item) send,
  ) => OfflineQueue.drain(
    key: _key('${name}_queue'),
    rejectedKey: _key('${name}_rejected'),
    send: send,
  );

  static Future<int> flush(String table, String name) async {
    final synced = await _drain(name, (payload) async {
      try {
        await Supabase.instance.client.from(table).insert(payload);
      } on PostgrestException catch (error) {
        // Already saved by an earlier attempt.
        if (error.code != '23505') rethrow;
      }
    });
    if (synced > 0 && (name == 'customers' || name == 'products')) {
      invoiceChanges.value++;
    }
    return synced;
  }

  static Future<int> flushInvoiceDrafts() async {
    // A queued invoice may use a product that was also created offline.
    await flush('products', 'products');
    final synced = await _drain('invoice_drafts', (queued) async {
      final header = Map<String, dynamic>.from(queued['header'] as Map);
      final numberParams = queued['number_params'] as Map? ?? const {};
      await Supabase.instance.client.rpc(
        'save_invoice',
        params: {
          'p_invoice_id': header['id'],
          'p_header': header,
          'p_items': queued['items'],
          'p_number_prefix': numberParams['p_prefix'] ?? 'INV',
        },
      );
    });
    if (synced > 0) invoiceChanges.value++;
    return synced;
  }

  static Future<int> flushPayments() => _drain('payments', (queued) async {
    final params = Map<String, dynamic>.from(queued)
      ..removeWhere((key, _) => key.startsWith('_'));
    // Payments queued by earlier versions have no request id of their own.
    params['p_client_request_id'] ??= queued['_queue_id'];
    await Supabase.instance.client.rpc(
      'record_invoice_payment',
      params: params,
    );
  });
}

BusinessImageKind _imageKindFor(String type) => switch (type) {
  'signature' => BusinessImageKind.signature,
  'qr' || 'payment QR' => BusinessImageKind.qr,
  _ => BusinessImageKind.logo,
};

/// Picks an image from the gallery and opens it in the crop editor.
Future<String?> _pickAndEditImage(
  BuildContext context, {
  required String label,
}) async {
  final image = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    imageQuality: 95,
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  if (!context.mounted) return null;
  return editBusinessImage(
    context,
    bytes: bytes,
    kind: _imageKindFor(label),
    businessName: BusinessSettings.profile.value['name'] ?? '',
  );
}

const supabaseUrl = 'https://vvzaoxhygzhentywnlwr.supabase.co';
const supabasePublishableKey = 'sb_publishable_E3AJ4JWTv4yL656X9P5JuQ_H6Iwm1aY';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android: a background upload leaves the work to the running app.
  markAppRunning();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  await BusinessSettings.load();
  await AppLock.load();
  LiveSync.changes.addListener(() => invoiceChanges.value++);
  _readAdminAddress();
  _syncTabWithUrl();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.home});

  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: BusinessSettings.themeMode,
      builder: (context, mode, _) => MaterialApp(
        themeMode: mode,
        theme: simplekTheme(Brightness.light),
        darkTheme: simplekTheme(Brightness.dark),
        debugShowCheckedModeBanner: false,
        title: 'Simplek',
        home: home ?? const AppLaunchSplash(),
      ),
    );
  }
}

class AppLaunchSplash extends StatefulWidget {
  const AppLaunchSplash({super.key});
  @override
  State<AppLaunchSplash> createState() => _AppLaunchSplashState();
}

class _AppLaunchSplashState extends State<AppLaunchSplash> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: kIsWeb ? 500 : 2600), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (_, animation, secondaryAnimation) => const AuthGate(),
          transitionsBuilder: (_, animation, secondaryAnimation, child) =>
              FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: Motion.easeOut,
                ),
                child: child,
              ),
          transitionDuration: Motion.slow,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF7F9FF),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/branding/simplek-logo-hd.png', width: 230),
          const SizedBox(height: 18),
          const Text(
            'Invoicing made easy',
            style: TextStyle(fontSize: 17, color: Color(0xFF193A73)),
          ),
        ],
      ),
    ),
  );
}

/// Where the email sign-up link returns to: the app on phones, this page on
/// the web.
String get _authRedirectUrl =>
    kIsWeb ? '${Uri.base.origin}${Uri.base.path}' : 'simplek://login-callback/';

/// A sign-up started on this device, waiting for its email link. Login
/// fixes L2: it also keeps the email and the time, and AuthGate uses it only
/// for that email, within 24 hours, before a password exists
/// ([pendingSignupApplies]); otherwise it is deleted.
class PendingSignup {
  static const _nameKey = 'pending_signup_name';
  static const _businessKey = 'pending_signup_business';
  static const _mobileKey = 'pending_signup_mobile';
  static const _emailKey = 'pending_signup_email';
  static const _savedAtKey = 'pending_signup_saved_at';

  static Future<void> save({
    required String name,
    required String businessName,
    required String mobile,
    required String email,
    DateTime? savedAt,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_nameKey, name);
    await preferences.setString(_businessKey, businessName);
    await preferences.setString(_mobileKey, mobile);
    await preferences.setString(_emailKey, email.trim().toLowerCase());
    await preferences.setString(
      _savedAtKey,
      (savedAt ?? DateTime.now()).toUtc().toIso8601String(),
    );
  }

  static Future<Map<String, String>?> load() async {
    final preferences = await SharedPreferences.getInstance();
    final name = preferences.getString(_nameKey);
    if (name == null || name.isEmpty) return null;
    return {
      'name': name,
      'businessName': preferences.getString(_businessKey) ?? '',
      'mobile': preferences.getString(_mobileKey) ?? '',
      'email': preferences.getString(_emailKey) ?? '',
      'savedAt': preferences.getString(_savedAtKey) ?? '',
    };
  }

  static Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    for (final key in [
      _nameKey,
      _businessKey,
      _mobileKey,
      _emailKey,
      _savedAtKey,
    ]) {
      await preferences.remove(key);
    }
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _authSubscription;
  Map<String, String>? _pendingSignup;
  bool _loading = true;

  /// CR-25B B4: the current Privacy Notice still has to be accepted.
  bool _needsConsent = false;

  /// Login fixes L3: an owner account with no business profile yet.
  bool _needsSetup = false;

  /// Super admin S2/S3: a paused account, a password to change after an
  /// admin reset.
  bool _suspended = false;
  bool _mustChangePassword = false;

  /// C16: the welcome tour, before login the first time on a phone.
  bool _tourSeen = true;
  bool _openSignup = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      state,
    ) {
      // L1: a login that just happened (password or email link) skips the
      // fingerprint. A saved login restored at start-up is "initialSession".
      if (state.event == AuthChangeEvent.signedIn) {
        AppLock.markSignedInWithPassword();
      }
      // CR 19 Nov, change 2: a reset code or reset link logged in; ask for
      // a new password before anything else.
      if (state.event == AuthChangeEvent.passwordRecovery) {
        AppLock.markSignedInWithPassword();
        PasswordReset.recovering.value = true;
      }
      _refresh();
    });
    PasswordReset.recovering.addListener(_onRecoveringChanged);
    _refresh();
    // C5: an accountant's invite link (?accept=...).
    final invite = UrlState.read()['accept'];
    if (invite != null && invite.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openAccountantInvite(context, invite);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => WebStorageNotice.showIfNeeded(context),
    );
  }

  /// True/false when the server says whether this account has a business
  /// profile; null when it can't be asked (offline): don't block the app.
  static Future<bool?> _hasOwnProfile(String userId) async {
    try {
      return await Supabase.instance.client
              .from('business_profiles')
              .select('user_id')
              .eq('user_id', userId)
              .maybeSingle() !=
          null;
    } catch (_) {
      return null;
    }
  }

  static Future<int> _sharedCount() async {
    try {
      return (await BusinessAccess.sharedWithMe()).length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _refresh() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    LiveSync.sync();
    await ListPrefs.load(user?.id);
    await AppLock.load(user?.id);
    var needsConsent = false;
    var needsSetup = false;
    var suspended = false;
    var mustChangePassword = false;
    DateTime? deletionCancelled;
    var tourSeen = await WelcomeTour.seen();
    String? message;
    Map<String, String>? pendingSignup = await PendingSignup.load();
    if (client.auth.currentSession != null && user != null) {
      // L4: another account was on this device: forget its business first.
      if (await LastAccount.switchedTo(user.id)) {
        BusinessAccess.viewing.value = null;
        await BusinessSettings.clearLocal();
      }
      unawaited(OfflineStore.syncAll());
      // Someone already logged in on this device never needs the tour.
      if (!tourSeen) {
        tourSeen = true;
        unawaited(WelcomeTour.markSeen());
      }
      await BusinessAccess.restore();
      // L4: a new account never shows another account's details.
      await BusinessSettings.syncFromCloud(clearIfMissing: true);
      // Part O1: the phone's own copy of this account's business.
      await OfflineSync.start(user.id);
      final checks = await Future.wait<Object?>([
        PrivacyRecords.needsAcceptance(),
        PrivacyRecords.cancelPendingDeletion(),
        _hasOwnProfile(user.id),
        _sharedCount(),
        AccountStatus.load(),
        MyPlan.load(),
      ]);
      final status = checks[4] as AccountStatus;
      suspended = status.suspended;
      mustChangePassword = status.mustChangePassword;
      needsConsent = checks[0] as bool;
      deletionCancelled = checks[1] as DateTime?;
      final hasProfile = checks[2] as bool?;
      final shared = checks[3] as int;
      // Old accounts that log in with a password count as having one.
      final passwordSet =
          user.userMetadata?['password_set'] == true ||
          SessionOrigin.passwordLogin;
      if (pendingSignup != null) {
        final applies = pendingSignupApplies(
          pending: pendingSignup,
          signedInEmail: user.email,
          passwordSet: passwordSet,
          passwordLogin: SessionOrigin.passwordLogin,
        );
        final existing = isExistingAccount(
          passwordSet: passwordSet,
          hasProfile: hasProfile ?? true,
          accountCreated: DateTime.tryParse(user.createdAt),
          signupStarted: DateTime.tryParse(pendingSignup['savedAt'] ?? ''),
        );
        if (!applies || existing) {
          await PendingSignup.clear();
          if (applies && existing) {
            message =
                "You already have a Simplek account. You're now logged in.";
          }
          pendingSignup = null;
        }
      }
      // C5: an accountant without a business of their own starts on
      // My clients.
      MyClients.count.value = shared;
      MyClients.hasOwnBusiness.value = hasProfile ?? true;
      needsSetup =
          pendingSignup == null &&
          hasProfile != null &&
          needsBusinessSetup(
            hasProfile: hasProfile,
            sharedBusinesses: shared,
            setUpLater: user.userMetadata?['setup_later'] == true,
          );
    } else {
      BusinessAccess.viewing.value = null;
      // Signed out: a sign-up waiting for its email link stays, but isn't
      // shown until that link signs in.
      pendingSignup = null;
    }
    if (mounted) {
      setState(() {
        _pendingSignup = pendingSignup;
        _needsConsent = needsConsent;
        _needsSetup = needsSetup;
        _suspended = suspended;
        _mustChangePassword = mustChangePassword;
        _tourSeen = tourSeen;
        _loading = false;
      });
      if (message != null) {
        final text = message;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(text)));
          }
        });
      }
      if (deletionCancelled != null) {
        final day = deletionCancelled;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 10),
              content: Text(
                'Welcome back. Your account was due to be deleted on '
                '${screenDate(day)}; logging in cancelled that.',
              ),
            ),
          );
        });
      }
    }
  }

  void _onRecoveringChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _finishRecovery() async {
    PasswordReset.recovering.value = false;
    await _refresh();
  }

  @override
  void dispose() {
    PasswordReset.recovering.removeListener(_onRecoveringChanged);
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (Supabase.instance.client.auth.currentSession == null) {
      if (!kIsWeb && !_tourSeen) {
        return WelcomeTourPage(
          onFinished: (signup) => setState(() {
            _tourSeen = true;
            _openSignup = signup;
          }),
        );
      }
      return LoginPage(openSignup: _openSignup);
    }
    if (PasswordReset.recovering.value) {
      return ForcedPasswordPage(
        reason: NewPasswordReason.recovery,
        onDone: _finishRecovery,
      );
    }
    final pendingSignup = _pendingSignup;
    if (pendingSignup != null) {
      return PasswordSetupPage(
        name: pendingSignup['name']!,
        businessName: pendingSignup['businessName']!,
        mobile: pendingSignup['mobile']!,
        onFinished: _refresh,
      );
    }
    if (_mustChangePassword) {
      final invited =
          Supabase
              .instance
              .client
              .auth
              .currentUser
              ?.userMetadata?['accountant_invite'] ==
          true;
      return ForcedPasswordPage(
        onDone: _refresh,
        reason: invited ? NewPasswordReason.invited : NewPasswordReason.forced,
      );
    }
    if (_suspended) return const SuspendedPage();
    if (_needsConsent) {
      return PrivacyUpdatePage(
        onAccepted: () => setState(() => _needsConsent = false),
      );
    }
    if (kIsWeb && _openedAtAdmin) {
      return AdminGate(
        onExit: () {
          setState(() => _openedAtAdmin = false);
          UrlState.replace({
            'tab': _tabNames[DesignSettings.destination.value]!,
          });
        },
      );
    }
    if (_needsSetup) {
      final meta =
          Supabase.instance.client.auth.currentUser?.userMetadata ?? const {};
      return BusinessOnboardingPage(
        ownerName: meta['full_name']?.toString() ?? '',
        businessName: meta['business_name']?.toString() ?? '',
        mobile: meta['mobile']?.toString() ?? '',
        onFinished: _refresh,
        onSetUpLater: () async {
          try {
            await Supabase.instance.client.auth.updateUser(
              UserAttributes(data: {'setup_later': true}),
            );
          } catch (error) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _connectionMessage(error, fallback: 'Please try again.'),
                ),
              ),
            );
            return;
          }
          await _refresh();
        },
      );
    }
    return AppLockGate(
      onUsePassword: () =>
          signOutEverywhereOnThisDevice(context, confirm: false),
      onForgotPassword: () {
        PasswordReset.openFor =
            Supabase.instance.client.auth.currentUser?.email ?? '';
        return signOutEverywhereOnThisDevice(context, confirm: false);
      },
      child: ValueListenableBuilder(
        valueListenable: BusinessAccess.viewing,
        builder: (context, viewing, _) =>
            viewing == null &&
                !MyClients.hasOwnBusiness.value &&
                MyClients.count.value > 0
            ? MyClientsPage(home: true, onOwnBusinessAdded: _refresh)
            : viewing == null &&
                  MyClients.hasOwnBusiness.value &&
                  OfflineSync.needsFirstDownload
            ? OfflineFirstDownloadPage(onFinished: () => setState(() {}))
            : const Column(
                children: [
                  SetUpLaterBanner(),
                  NoticeBanner(),
                  Expanded(child: _ModernHome()),
                ],
              ),
      ),
    );
  }
}

/// C11: the invoices and quotations that contain [product].
Future<void> _viewItemDocuments(
  BuildContext context,
  Map<String, dynamic> product,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => ItemDocumentsPage(product: product)),
);

void _openPage(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

void _returnToDashboard(BuildContext context) {
  DesignSettings.destination.value = 0;
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// The signed-in app frame (UI-25): a white sidebar from 1024 px, a ☰ button
/// with a full-width slide-in panel below that, and the bottom bar on phones.
class _ModernHome extends StatelessWidget {
  const _ModernHome();

  static const _sidebarBreakpoint = 1024.0;
  static const _phoneBreakpoint = 600.0;
  static const _moreIndex = 4;

  /// Sidebar order: (destination index, icon, label).
  static const _sidebar = <(int, IconData, String)>[
    (0, Icons.home_outlined, 'Home'),
    (1, Icons.receipt_long_outlined, 'Invoices'),
    (5, Icons.description_outlined, 'Quotations'),
    (6, Icons.account_balance_wallet_outlined, 'Payments'),
    (2, Icons.people_alt_outlined, 'Customers'),
    (3, Icons.inventory_2_outlined, 'Products and services'),
    (7, Icons.bar_chart_outlined, 'Reports'),
  ];

  static Widget _page(int index) => switch (index) {
    1 => const InvoiceHistoryPage(),
    2 => const CustomersPage(),
    3 => const ProductsPage(),
    4 => const _MorePage(),
    5 => const QuotationsPage(),
    6 => const PaymentsPage(),
    7 => const ReportsPage(),
    8 => const BusinessSettingsPage(),
    _ => const DashboardPage(),
  };

  Future<void> _create(BuildContext context) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  'Create',
                  style: Theme.of(sheet).textTheme.headlineSmall,
                ),
              ),
              RowGroup(
                children: [
                  for (final entry in const [
                    (
                      Icons.receipt_long_outlined,
                      'New invoice',
                      'Bill a customer and share the PDF',
                      TileTone.orange,
                    ),
                    (
                      Icons.description_outlined,
                      'New quotation',
                      'Send a price estimate first',
                      TileTone.sky,
                    ),
                    (
                      Icons.account_balance_wallet_outlined,
                      'Record payment',
                      'Mark money received on an invoice',
                      TileTone.navy,
                    ),
                  ].indexed)
                    ListRowTile(
                      leading: IconTile(
                        entry.$2.$1,
                        tone: entry.$2.$4,
                        size: 40,
                      ),
                      title: entry.$2.$2,
                      subtitle: entry.$2.$3,
                      showChevron: true,
                      onTap: () => Navigator.of(sheet).pop(entry.$1),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    _openPage(context, switch (choice) {
      0 => const InvoiceBuilderPage(),
      1 => const QuotationBuilderPage(),
      _ => const PaymentsPage(),
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: BusinessAccess.viewing,
    builder: (context, viewing, _) => viewing == null
        ? _frame(context)
        : Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Column(
              children: [
                _ViewingBanner(name: viewing.name),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: _frame(context),
                  ),
                ),
              ],
            ),
          ),
  );

  Widget _frame(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: DesignSettings.destination,
    builder: (context, index, _) => LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final sidebar = width >= _sidebarBreakpoint;
        final phone = width < _phoneBreakpoint;
        // "More" only exists with the bottom bar; its tools are in the menu.
        final shown = !phone && index == _moreIndex ? 0 : index;
        final page = KeyedSubtree(key: ValueKey(shown), child: _page(shown));
        final Widget frame;
        if (sidebar) {
          frame = Scaffold(
            body: Row(
              children: [
                _Sidebar(selected: shown, onCreate: () => _create(context)),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1160),
                      child: page,
                    ),
                  ),
                ),
              ],
            ),
          );
        } else if (!phone) {
          frame = _MenuFrame(
            page: page,
            selected: shown,
            onCreate: () => _create(context),
          );
        } else {
          frame = Scaffold(
            // Part O5: "Offline · 3 invoices waiting to upload", above the bar.
            body: Column(
              children: [
                Expanded(child: page),
                const OfflineBanner(),
              ],
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: NavigationBar(
                selectedIndex: index > _moreIndex ? _moreIndex : index,
                onDestinationSelected: (value) async {
                  HapticFeedback.selectionClick();
                  if (!await UnsavedChanges.mayLeave()) return;
                  DesignSettings.destination.value = value;
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long),
                    label: 'Invoices',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.people_alt_outlined),
                    selectedIcon: Icon(Icons.people_alt),
                    label: 'Customers',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.inventory_2_outlined),
                    selectedIcon: Icon(Icons.inventory_2),
                    label: 'Items',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: 'More',
                  ),
                ],
              ),
            ),
          );
        }
        return PopScope(
          canPop: index == 0,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop || !await UnsavedChanges.mayLeave()) return;
            DesignSettings.destination.value = 0;
          },
          child: phone
              ? frame
              : Column(
                  children: [
                    Expanded(child: frame),
                    const SafeArea(top: false, child: OfflineBanner()),
                  ],
                ),
        );
      },
    ),
  );
}

/// 600-1023 px: a slim top bar with ☰, which opens the sidebar as a
/// full-width panel that closes with ✕, a link or Escape.
class _MenuFrame extends StatelessWidget {
  const _MenuFrame({
    required this.page,
    required this.selected,
    required this.onCreate,
  });
  final Widget page;
  final int selected;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: Drawer(
      width: MediaQuery.sizeOf(context).width,
      child: Builder(
        builder: (drawerContext) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(drawerContext).maybePop(),
          },
          child: Focus(
            autofocus: true,
            child: _Sidebar(
              selected: selected,
              onCreate: () {
                Navigator.of(drawerContext).pop();
                onCreate();
              },
              onClose: () => Navigator.of(drawerContext).pop(),
            ),
          ),
        ),
      ),
    ),
    body: Column(
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                Builder(
                  builder: (context) => SquareIconButton(
                    icon: Icons.menu,
                    tooltip: 'Open menu',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                ),
                const SizedBox(width: 12),
                const _Wordmark(),
              ],
            ),
          ),
        ),
        Expanded(child: page),
      ],
    ),
  );
}

/// The navy square with the receipt mark, and "Simplek" in Fraunces.
class _Wordmark extends StatelessWidget {
  const _Wordmark();
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: SimplekColors.navy,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(
          Icons.receipt_long,
          color: SimplekColors.orange,
          size: 22,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'Simplek',
        style: fraunces(24, Theme.of(context).colorScheme.onSurface),
      ),
    ],
  );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.onCreate,
    this.onClose,
  });
  final int selected;
  final VoidCallback onCreate;

  /// Set when shown as the slide-in panel: adds a ✕ button.
  final VoidCallback? onClose;

  Future<void> _go(BuildContext context, VoidCallback action) async {
    // R9: Settings with unsaved changes asks first.
    if (!await UnsavedChanges.mayLeave()) return;
    onClose?.call();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final profile = BusinessSettings.profile.value;
    final business = (profile['name'] ?? '').trim();
    Widget item(
      IconData icon,
      String label,
      bool isSelected,
      VoidCallback onTap,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Pressable(
        onTap: () => _go(context, onTap),
        borderRadius: BorderRadius.circular(12),
        color: isSelected
            ? (dark ? SimplekColors.navyDeep : SimplekColors.orangeTint)
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: isSelected
                      ? (dark
                            ? SimplekColors.orangeOnDark
                            : SimplekColors.orangeText)
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: inter(
                      15,
                      isSelected ? FontWeight.w700 : FontWeight.w500,
                      isSelected ? scheme.onSurface : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Container(
      width: onClose == null ? 248 : null,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: _Wordmark()),
                  if (onClose != null)
                    SquareIconButton(
                      icon: Icons.close,
                      tooltip: 'Close menu',
                      onPressed: onClose,
                    ),
                ],
              ),
              const SizedBox(height: 22),
              // C5: the company switcher, for accountants.
              if (MyClients.count.value > 0) ...[
                OutlinedButton.icon(
                  key: const ValueKey('company-switcher'),
                  onPressed: () => _go(
                    context,
                    () => _openPage(context, const MyClientsPage()),
                  ),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(
                    BusinessAccess.viewing.value?.name ??
                        (business.isEmpty ? 'My clients' : business),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: BusinessAccess.readOnly ? null : onCreate,
                icon: const Icon(Icons.add),
                label: const Text('Create'),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: ListView(
                  children: [
                    for (final entry in _ModernHome._sidebar)
                      item(
                        entry.$2,
                        entry.$3,
                        entry.$1 == selected,
                        () => DesignSettings.destination.value = entry.$1,
                      ),
                    const Divider(height: 20),
                    item(
                      Icons.search,
                      'Search everything',
                      false,
                      () => _openPage(context, const GlobalSearchPage()),
                    ),
                    if (MyClients.count.value > 0)
                      item(
                        Icons.business_center_outlined,
                        'My clients',
                        false,
                        () => _openPage(context, const MyClientsPage()),
                      ),
                    item(
                      Icons.supervisor_account_outlined,
                      'Accountant access',
                      false,
                      () => _openPage(context, const AccountantAccessPage()),
                    ),
                    item(
                      Icons.cloud_done_outlined,
                      'Sync and backup',
                      false,
                      () => _openPage(context, const SyncCenterPage()),
                    ),
                    if (!BusinessAccess.readOnly)
                      item(
                        Icons.settings_outlined,
                        'Settings',
                        selected == 8,
                        () => DesignSettings.destination.value = 8,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                decoration: BoxDecoration(
                  color: dark ? SimplekColors.navyDeep : SimplekColors.page,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    // R8: the logo and full name open Business details.
                    Expanded(
                      child: Tooltip(
                        message: BusinessAccess.readOnly
                            ? ''
                            : 'Edit business profile',
                        child: InkWell(
                          key: const ValueKey('sidebar-business'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: BusinessAccess.readOnly
                              ? null
                              : () => _openPage(
                                  context,
                                  const BusinessDetailsPage(),
                                ),
                          child: Row(
                            children: [
                              BusinessLogo(
                                profile: profile,
                                size: 40,
                                radius: 10,
                                fontSize: 15,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      business.isEmpty
                                          ? 'Your business'
                                          : business,
                                      style: inter(
                                        14,
                                        FontWeight.w700,
                                        scheme.onSurface,
                                      ),
                                    ),
                                    Text(
                                      'Version $appVersion',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Log out',
                      onPressed: () => _confirmLogout(context),
                      icon: Icon(
                        Icons.logout,
                        color: dark
                            ? SimplekColors.orangeOnDark
                            : SimplekColors.orangeText,
                      ),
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
}

Future<void> _confirmLogout(BuildContext context) =>
    signOutEverywhereOnThisDevice(context);

class _MorePage extends StatelessWidget {
  const _MorePage();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // R8: logo, full name and a pencil that opens Business details.
          ValueListenableBuilder<Map<String, String>>(
            valueListenable: BusinessSettings.profile,
            builder: (context, profile, _) => MoreBusinessCard(
              profile: profile,
              onEdit: BusinessAccess.readOnly
                  ? null
                  : () => _openPage(context, const BusinessDetailsPage()),
            ),
          ),
          // Settings rule 1 (11 Dec 2026): two titled groups, not one long
          // list. Every row opens a screen, so every row has an arrow.
          for (final (title, rows)
              in <(String, List<(IconData, String, String, Widget)>)>[
                (
                  'Your business',
                  [
                    (
                      Icons.description_outlined,
                      'Quotations',
                      'Send prices before you bill',
                      const QuotationsPage(),
                    ),
                    (
                      Icons.account_balance_wallet_outlined,
                      'Payments',
                      'Record money you received',
                      const PaymentsPage(),
                    ),
                    (
                      Icons.bar_chart_outlined,
                      'Reports',
                      BusinessSettings.isGstRegistered.value
                          ? 'Sales, dues, GSTR-1, Tally'
                          : 'Sales, dues, Tally',
                      const ReportsPage(),
                    ),
                    (
                      Icons.search,
                      'Search everything',
                      'Customers, items, invoices',
                      const GlobalSearchPage(),
                    ),
                  ],
                ),
                (
                  'Account',
                  [
                    if (!BusinessAccess.readOnly)
                      (
                        Icons.settings_outlined,
                        'Business settings',
                        'Profile, branding, app preferences',
                        const BusinessSettingsPage(),
                      ),
                    if (MyClients.count.value > 0)
                      (
                        Icons.business_center_outlined,
                        'My clients',
                        'Businesses you are the accountant for',
                        const MyClientsPage(),
                      ),
                    (
                      Icons.supervisor_account_outlined,
                      'Accountant access',
                      'Give a view-only login',
                      const AccountantAccessPage(),
                    ),
                    (
                      Icons.cloud_done_outlined,
                      'Sync and backup',
                      'Everything is on the server',
                      const SyncCenterPage(),
                    ),
                  ],
                ),
                (
                  'Help',
                  [
                    (
                      Icons.tour_outlined,
                      'Take the tour',
                      'What Simplek does, in four screens',
                      const WelcomeTourPage(),
                    ),
                  ],
                ),
              ]) ...[
            const SizedBox(height: 20),
            SectionLabel(title),
            RowGroup(
              children: [
                for (final entry in rows)
                  ListRowTile(
                    // One tone for every menu icon; orange is kept for
                    // buttons and warnings (pricing rule 4, 11 Dec 2026).
                    leading: IconTile(entry.$1, tone: TileTone.sky, size: 40),
                    title: entry.$2,
                    subtitle: entry.$3,
                    showChevron: true,
                    onTap: () => _openPage(context, entry.$4),
                  ),
              ],
            ),
          ],
          // Log out is an action, not a screen: no arrow, on its own under
          // the lists (settings rule 3).
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _confirmLogout(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.brightness == Brightness.dark
                  ? SimplekColors.orangeOnDark
                  : SimplekColors.orangeText,
              side: BorderSide(color: theme.colorScheme.outlineVariant),
              minimumSize: const Size.fromHeight(52),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}

/// Shown when a save cannot reach the server. Nothing is kept on the device.
class _NotSavedOffline implements Exception {
  const _NotSavedOffline();
  static const message =
      'No internet connection. Nothing was saved. Connect and try again.';
  @override
  String toString() => message;
}

/// Uploads anything an earlier version of the app left waiting on this device.
class SyncCenterPage extends StatefulWidget {
  const SyncCenterPage({super.key});

  @override
  State<SyncCenterPage> createState() => _SyncCenterPageState();
}

class _SyncCenterPageState extends State<SyncCenterPage> {
  Map<String, int> _pending = const {};
  int _otherAccounts = 0;
  bool _loading = true;
  bool _syncing = false;
  String? _result;

  static const _labels = {
    'customers': 'Customers',
    'products': 'Products and services',
    'invoice_drafts': 'Invoices',
    'payments': 'Payments',
  };

  int get _total => _pending.values.fold(0, (sum, count) => sum + count);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final pending = await OfflineStore.pendingCounts();
    final others = await OfflineStore.pendingOnOtherAccounts();
    if (!mounted) return;
    setState(() {
      _pending = pending;
      _otherAccounts = others;
      _loading = false;
    });
  }

  Future<void> _sync() async {
    setState(() {
      _syncing = true;
      _result = null;
    });
    final uploaded = await OfflineStore.syncAll();
    await _refresh();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _result = _total == 0
          ? (uploaded == 0
                ? 'Nothing was waiting. Everything is already on the server.'
                : 'Uploaded $uploaded item${uploaded == 1 ? '' : 's'}. Everything is now on the server.')
          : 'Uploaded $uploaded. $_total still waiting. Check your internet connection and try again.';
    });
    for (final entry in <(String, String Function(Map<String, dynamic>))>[
      ('customers', (item) => 'Customer "${item['name'] ?? ''}"'),
      ('products', (item) => 'Product or service "${item['name'] ?? ''}"'),
      (
        'invoice_drafts',
        (item) =>
            'Invoice for ${(item['header'] as Map?)?['customer_name'] ?? 'a customer'}',
      ),
      ('payments', (item) => 'Payment of ₹${item['p_amount']}'),
    ]) {
      if (!mounted) return;
      await _showSyncRejections(context, entry.$1, entry.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final clear = _total == 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Sync & backup')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                // Part O5: what waits on this phone, and what was refused.
                if (OfflineSync.copy != null) ...[
                  const PhoneQueueCard(),
                  const SizedBox(height: 14),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TintedIcon(
                          clear
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_upload_outlined,
                          color: clear
                              ? SimplekColors.success
                              : SimplekColors.warning,
                          size: 56,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          clear
                              ? 'Everything is on the server'
                              : '$_total item${_total == 1 ? '' : 's'} on this device not uploaded yet',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          clear
                              ? 'Nothing from this account is waiting on this device.'
                              : 'These were saved while offline. Upload them so they are safe and visible on the web.',
                          style: TextStyle(color: muted),
                        ),
                        if (!clear) ...[
                          const SizedBox(height: 14),
                          for (final entry in _pending.entries)
                            if (entry.value > 0)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(_labels[entry.key]!)),
                                    Text(
                                      '${entry.value}',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ],
                                ),
                              ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _syncing ? null : _sync,
                          icon: _syncing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync),
                          label: Text(
                            _syncing
                                ? 'Uploading...'
                                : clear
                                ? 'Check again'
                                : 'Upload to server now',
                          ),
                        ),
                        if (_result != null) ...[
                          const SizedBox(height: 12),
                          Text(_result!),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const _BackupDownloadCard(),
                if (_otherAccounts > 0) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: const TintedIcon(
                        Icons.switch_account_outlined,
                        color: SimplekColors.warning,
                      ),
                      title: Text(
                        '$_otherAccounts item${_otherAccounts == 1 ? '' : 's'} waiting under another account',
                      ),
                      subtitle: const Text(
                        'Log out, log in to that account on this device, and open Sync & backup there.',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Text('How saving works', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  'Invoices, quotations, payments, customers and products are '
                  'saved straight to the server, so they appear on the web and '
                  'on your other devices. If there is no internet, the app '
                  'tells you and saves nothing.',
                  style: TextStyle(color: muted),
                ),
              ],
            ),
    );
  }
}

/// Switches the whole app to a shared business, or back to your own (null).
Future<void> _switchBusiness(
  BuildContext context,
  String? ownerId, {
  String name = 'Business',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await BusinessAccess.view(ownerId, name: name);
    await BusinessSettings.syncFromCloud(clearIfMissing: true);
    invoiceChanges.value++;
    if (context.mounted) _returnToDashboard(context);
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _connectionMessage(
            error,
            fallback: 'Could not switch business. Please try again.',
          ),
        ),
      ),
    );
  }
}

/// Shown above the app while an accountant is looking at a client's business.
class _ViewingBanner extends StatelessWidget {
  const _ViewingBanner({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Material(
    color: SimplekColors.warning,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
        child: Row(
          children: [
            const Icon(
              Icons.visibility_outlined,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                BusinessAccess.supportView.value
                    ? 'Admin support view: $name  •  view only'
                    : 'Viewing $name (view only)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: BusinessAccess.supportView.value
                  ? () => _switchBusiness(context, null)
                  : () => _openPage(context, const MyClientsPage()),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: Text(
                BusinessAccess.supportView.value ? 'Exit' : 'Switch company',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Owners choose who may view their business; accountants open what has been
/// shared with them.
class AccountantAccessPage extends StatefulWidget {
  const AccountantAccessPage({super.key});

  @override
  State<AccountantAccessPage> createState() => _AccountantAccessPageState();
}

class _AccountantAccessPageState extends State<AccountantAccessPage> {
  final _emailController = TextEditingController();
  final _mobileController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  List<Map<String, dynamic>> _invites = [];
  List<Map<String, dynamic>> _shared = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _mobileController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        BusinessAccess.readOnly
            ? Future.value(<Map<String, dynamic>>[])
            : AccountantInvites.mine(),
        BusinessAccess.sharedWithMe(),
      ]);
      if (!mounted) return;
      setState(() {
        _invites = results[0];
        _shared = results[1];
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _connectionMessage(
          error,
          fallback: 'Could not load accountant access. Please try again.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _invite() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final email = _emailController.text.trim().toLowerCase();
    final mobile = _normaliseIndianMobile(_mobileController.text);
    try {
      final id = await BusinessAccess.invite(email, mobile: mobile);
      _emailController.clear();
      _mobileController.clear();
      // C5 a: the invite email goes out straight away.
      var emailed = false;
      try {
        emailed = (await AccountantInvites.send(id))['emailed'] == true;
      } catch (_) {}
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            emailed
                ? 'Invite emailed to $email.'
                : '$email can now view your business. The email could not '
                      'be sent: send the invite on WhatsApp or SMS.',
          ),
        ),
      );
      await _load();
    } on PostgrestException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (error.code) {
            '23505' => '$email already has access.',
            '42501' => 'You cannot give access to your own email.',
            _ => 'Could not give access: ${error.message}',
          }),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _connectionMessage(error, fallback: 'Could not give access.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> invite) async {
    final email = invite['accountant_email']?.toString() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove access?'),
        content: Text(
          '$email will no longer be able to view your business. We will '
          'email them to say so.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AccountantInvites.remove(invite['id'].toString());
      messenger.showSnackBar(SnackBar(content: Text('$email removed.')));
      await _load();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _connectionMessage(error, fallback: 'Could not remove access.'),
          ),
        ),
      );
    }
  }

  /// C5 b/c: the same single-use link by WhatsApp or SMS, or a new email.
  Future<void> _share(Map<String, dynamic> invite, String how) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = invite['id'].toString();
    final mobile = '${invite['accountant_mobile'] ?? ''}';
    try {
      if (how == 'email') {
        final sent = await AccountantInvites.send(id, resend: true);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              sent['emailed'] == true
                  ? 'A new invite was emailed to ${invite['accountant_email']}. '
                        'The old link no longer works.'
                  : 'The email could not be sent. Send the invite on '
                        'WhatsApp or SMS.',
            ),
          ),
        );
        await _load();
        return;
      }
      final made = await AccountantInvites.link(id);
      if (how == 'copy') {
        // Owner's request, 19 Dec 2026: the link itself, to paste anywhere.
        await Clipboard.setData(ClipboardData(text: '${made['link']}'));
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Invite link copied. It works once, within 7 days. Resend '
              'invite makes a new link and stops this one.',
            ),
          ),
        );
        return;
      }
      final text = accountantInviteMessage(
        '${made['business_name'] ?? 'my business'}',
        '${made['link']}',
      );
      final number = mobile.isEmpty ? '' : '91$mobile';
      final uri = how == 'whatsapp'
          ? Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}')
          : Uri.parse(
              'sms:${mobile.isEmpty ? '' : '+91$mobile'}'
              '?body=${Uri.encodeComponent(text)}',
            );
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('No app to send it');
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _connectionMessage(error, fallback: 'Could not send the invite.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final viewing = BusinessAccess.viewing.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Accountant access')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                if (_error != null)
                  Card(
                    child: ListTile(
                      leading: const TintedIcon(
                        Icons.cloud_off_outlined,
                        color: SimplekColors.warning,
                      ),
                      title: Text(_error!),
                      trailing: TextButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ),
                  ),
                if (viewing == null) ...[
                  Text(
                    'Who can view your business',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Give your accountant view-only access to your invoices, '
                    'quotations, customers and GST reports. We email them an '
                    'invite; they set a password and cannot change anything.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 14),
                  Form(
                    key: _formKey,
                    child: LabeledField(
                      label: "Accountant's email",
                      child: TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          helperText:
                              'If they already use Simplek, use that email.',
                          prefixIcon: Icon(Icons.alternate_email),
                        ),
                        validator: _emailValidator,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  LabeledField(
                    label: "Accountant's mobile (optional)",
                    child: TextFormField(
                      key: const ValueKey('accountant-mobile'),
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        helperText: 'To send the invite on WhatsApp or SMS.',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (value) =>
                          (value ?? '').trim().isEmpty ||
                              _normaliseIndianMobile(value!).length == 10
                          ? null
                          : 'Enter a 10-digit mobile number',
                      onFieldSubmitted: (_) => _invite(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _saving ? null : _invite,
                    icon: const Icon(Icons.person_add_alt_outlined),
                    label: Text(_saving ? 'Giving access...' : 'Give access'),
                  ),
                  const SizedBox(height: 16),
                  if (_invites.isEmpty)
                    Text(
                      'No one else can view your business.',
                      style: TextStyle(color: muted),
                    )
                  else
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (index, invite) in _invites.indexed) ...[
                            if (index > 0) const Divider(indent: 72),
                            ListTile(
                              leading: const TintedIcon(
                                Icons.visibility_outlined,
                              ),
                              title: Text(
                                invite['accountant_email']?.toString() ?? '',
                              ),
                              subtitle: Text(
                                [
                                  accountantStatus(invite),
                                  if ('${invite['accountant_mobile'] ?? ''}'
                                      .isNotEmpty)
                                    '${invite['accountant_mobile']}',
                                  'view only',
                                ].join(' · '),
                              ),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'Invite options',
                                onSelected: (choice) => choice == 'remove'
                                    ? _remove(invite)
                                    : _share(invite, choice),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'whatsapp',
                                    child: Text('Send invite on WhatsApp'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'sms',
                                    child: Text('Send by SMS'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'copy',
                                    child: Text('Copy invite link'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'email',
                                    child: Text('Resend invite'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 28),
                ],
                if (viewing != null) ...[
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: const TintedIcon(
                        Icons.visibility_outlined,
                        color: SimplekColors.warning,
                      ),
                      title: Text('You are viewing ${viewing.name}'),
                      subtitle: const Text(BusinessAccess.readOnlyMessage),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _switchBusiness(context, null),
                    icon: const Icon(Icons.logout),
                    label: const Text('Return to my business'),
                  ),
                  const SizedBox(height: 28),
                ],
                if (_shared.isNotEmpty)
                  ListRowTile(
                    leading: const TintedIcon(
                      Icons.business_center_outlined,
                      color: SimplekColors.violet,
                    ),
                    title: 'My clients (${_shared.length})',
                    subtitle: 'Businesses you are the accountant for',
                    onTap: () => _openPage(context, const MyClientsPage()),
                  ),
              ],
            ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.openSignup = false});

  /// C16: "Start free" on the welcome tour opens sign-up straight away.
  final bool openSignup;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _rememberEmail = true;
  bool _showPassword = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
    // The website's "Sign up" button opens the web app with ?signup=1.
    if (widget.openSignup ||
        (kIsWeb && Uri.base.queryParameters['signup'] == '1')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPage(context, const SignupPage());
      });
    }
    // "Forgot password?" on the fingerprint lock screen logged out first.
    final resetFor = PasswordReset.openFor;
    if (resetFor != null) {
      PasswordReset.openFor = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openPage(context, ResetPasswordPage(initialEmail: resetFor));
        }
      });
    }
  }

  Future<void> _loadRememberedEmail() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _rememberEmail =
          preferences.getBool('auth_remember_email_enabled') ?? true;
      if (_rememberEmail) {
        _emailController.text =
            preferences.getString('auth_remembered_email') ?? '';
      }
    });
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final email = _emailController.text.trim().toLowerCase();
      SessionOrigin.passwordLogin = true;
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: _passwordController.text,
      );
      // L1: only after the login succeeded.
      AppLock.markSignedInWithPassword();
      // L3: an account that logs in with a password has one.
      final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
      if (meta?['password_set'] != true) {
        unawaited(
          Supabase.instance.client.auth
              .updateUser(UserAttributes(data: {'password_set': true}))
              .then((_) {}, onError: (_) {}),
        );
      }
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('auth_remember_email_enabled', _rememberEmail);
      if (_rememberEmail) {
        await preferences.setString('auth_remembered_email', email);
      } else {
        await preferences.remove('auth_remembered_email');
      }
    } on AuthException catch (error) {
      SessionOrigin.passwordLogin = false;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      SessionOrigin.passwordLogin = false;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to log in: $error')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final card = AutofillGroup(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
              color: Color(0x120B1A33),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Welcome back', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Log in to send your next invoice.',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 14.5),
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Email',
                child: TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'you@business.in',
                  ),
                  validator: _emailValidator,
                ),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Password',
                child: TextFormField(
                  controller: _passwordController,
                  obscureText: !_showPassword,
                  autofillHints: const [AutofillHints.password],
                  style: const TextStyle(fontSize: 16),
                  decoration: InputDecoration(
                    suffixIcon: IconButton(
                      tooltip: _showPassword
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: (value) => value == null || value.isEmpty
                      ? 'Password is required'
                      : null,
                  onFieldSubmitted: (_) => _login(),
                ),
              ),
              ForgotPasswordLink(email: () => _emailController.text),
              Pressable(
                onTap: () => setState(() => _rememberEmail = !_rememberEmail),
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Checkbox(
                      value: _rememberEmail,
                      onChanged: (value) =>
                          setState(() => _rememberEmail = value ?? true),
                    ),
                    const Flexible(child: Text('Remember my email')),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _loading ? null : _login,
                style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
                child: _loading
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: SimplekColors.navy,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Logging in…'),
                        ],
                      )
                    : const Text('Log in'),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('New to Simplek?', style: theme.textTheme.bodyMedium),
                  TextButton(
                    onPressed: () => _openPage(context, const SignupPage()),
                    style: TextButton.styleFrom(
                      textStyle: inter(
                        15,
                        FontWeight.w700,
                        SimplekColors.orangeText,
                      ).copyWith(decoration: TextDecoration.underline),
                    ),
                    child: const Text('Create an account'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final panelHeight = constraints.maxHeight < 700 ? 230.0 : 300.0;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Stack(
                children: [
                  // Navy top panel with the logo and tagline (Login.png).
                  Container(
                    height: panelHeight,
                    width: double.infinity,
                    color: dark ? SimplekColors.navyDeep : SimplekColors.navy,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          right: -70,
                          top: -80,
                          child: Container(
                            width: 240,
                            height: 240,
                            decoration: const BoxDecoration(
                              color: SimplekColors.navy2,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Positioned(
                          left: -50,
                          bottom: -60,
                          child: Container(
                            width: 110,
                            height: 110,
                            decoration: const BoxDecoration(
                              color: SimplekColors.orange,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Center(
                      // C16: the tour's points beside the form on wide web
                      // screens.
                      child: _LoginFrame(
                        wide: kIsWeb && constraints.maxWidth >= 1000,
                        top: panelHeight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: SimplekColors.orange,
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: const Icon(
                                    Icons.receipt_long,
                                    color: SimplekColors.navy,
                                    size: 28,
                                    semanticLabel: 'Simplek',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Simplek',
                                style: fraunces(34, Colors.white),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Simple lekka for your business.',
                                style: inter(
                                  15,
                                  FontWeight.w500,
                                  const Color(0xFFBFE6FF),
                                ),
                              ),
                              SizedBox(height: panelHeight < 300 ? 22 : 40),
                              card,
                              const SizedBox(height: 16),
                              const PrivacyLinks(center: true),
                              const SizedBox(height: 8),
                              const VersionLine(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

String? _emailValidator(String? value) {
  final email = value?.trim() ?? '';
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
      ? null
      : 'Enter a valid email address';
}

String _connectionMessage(Object error, {required String fallback}) {
  final message = error.toString().toLowerCase();
  if (message.contains('socketexception') ||
      message.contains('failed host lookup') ||
      message.contains('no address associated with hostname') ||
      message.contains('network is unreachable')) {
    return 'No internet connection. Check Wi-Fi or mobile data and try again.';
  }
  return fallback;
}

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _businessController = TextEditingController();
  final _mobileController = TextEditingController();
  final _emailController = TextEditingController();
  bool _sendingEmail = false;

  /// When the consent box was ticked (CR-25B B4).
  DateTime? _consentAt;

  Future<void> _sendVerificationEmail() async {
    if (!_formKey.currentState!.validate()) return;
    final consentAt = _consentAt ?? DateTime.now();
    final typedEmail = _emailController.text.trim().toLowerCase();
    try {
      final client = Supabase.instance.client;
      final settings = await client.rpc('platform_public_settings');
      if ((settings as Map?)?['signups_open'] == false) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'New sign-ups are paused for now. Please try again later.',
            ),
          ),
        );
        return;
      }
      if (await client.rpc(
            'email_registered',
            params: {'p_email': typedEmail},
          ) ==
          true) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This email already has an account. Log in instead.'),
          ),
        );
        return;
      }
    } catch (_) {
      // Not deployed yet or offline: the sign-up email still decides.
    }
    setState(() => _sendingEmail = true);
    final email = _emailController.text.trim().toLowerCase();
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: email,
        shouldCreateUser: true,
        emailRedirectTo: _authRedirectUrl,
        data: {
          'full_name': _nameController.text.trim(),
          'business_name': _businessController.text.trim(),
          'mobile': _mobileController.text.trim(),
          ...PrivacyRecords.signupConsent(consentAt),
        },
      );
      if (!mounted) return;
      await PendingSignup.save(
        name: _nameController.text.trim(),
        businessName: _businessController.text.trim(),
        mobile: _mobileController.text.trim(),
        email: email,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmailLinkWaitingPage(email: email),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(signupEmailError(error))));
      }
    } finally {
      if (mounted) setState(() => _sendingEmail = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _businessController.dispose();
    _mobileController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create account')),
    body: SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Tell us about you',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'We will email a verification link before asking you to create a password.',
            ),
            const SizedBox(height: 24),
            LabeledField(
              label: 'Name',
              child: TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [_TitleCaseFormatter()],
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Name is required'
                    : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Business name (optional)',
              child: TextFormField(
                controller: _businessController,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [_TitleCaseFormatter()],
                autofillHints: const [AutofillHints.organizationName],
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.business_outlined),
                ),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Mobile number',
              child: TextFormField(
                controller: _mobileController,
                keyboardType: TextInputType.phone,
                inputFormatters: [_IndianMobileFormatter()],
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.phone_outlined),
                  helperText: 'India: enter 10 digits',
                ),
                validator: (value) =>
                    RegExp(r'^[6-9]\d{9}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Enter a valid 10-digit mobile number',
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Email',
              child: TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: _emailValidator,
              ),
            ),
            const SizedBox(height: 16),
            ConsentField(
              onChanged: (ticked) =>
                  _consentAt = ticked ? DateTime.now() : null,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _sendingEmail ? null : _sendVerificationEmail,
              icon: _sendingEmail
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.mark_email_read_outlined),
              label: Text(
                _sendingEmail ? 'Sending email...' : 'Send verification email',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class EmailLinkWaitingPage extends StatefulWidget {
  const EmailLinkWaitingPage({super.key, required this.email});
  final String email;

  @override
  State<EmailLinkWaitingPage> createState() => _EmailLinkWaitingPageState();
}

class _EmailLinkWaitingPageState extends State<EmailLinkWaitingPage> {
  StreamSubscription<AuthState>? _authSubscription;
  bool _resending = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.session != null && mounted) {
        _returnToDashboard(context);
      }
    });
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: widget.email,
        shouldCreateUser: true,
        emailRedirectTo: _authRedirectUrl,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A new verification email was sent.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(signupEmailError(error))));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Check your email')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.mark_email_read_outlined,
                  size: 72,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
                const SizedBox(height: 20),
                Text(
                  'Verify your email',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'We sent a sign-in link to ${widget.email}. Open the email and tap the link. The app will return here automatically so you can set your password.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Open the link on this ${kIsWeb ? 'computer' : 'phone'}. If you open it on '
                  'a${kIsWeb ? ' phone' : ' computer'}, sign up there instead.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.hourglass_top_outlined),
                  label: const Text('Waiting for verification link'),
                ),
                TextButton(
                  onPressed: _resending ? null : _resend,
                  child: Text(
                    _resending ? 'Sending...' : 'Resend verification email',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class PasswordSetupPage extends StatefulWidget {
  const PasswordSetupPage({
    super.key,
    this.onFinished,
    required this.name,
    required this.businessName,
    required this.mobile,
  });
  final String name;
  final String businessName;
  final String mobile;

  /// Called when the password is set (AuthGate then follows the server).
  final Future<void> Function()? onFinished;

  @override
  State<PasswordSetupPage> createState() => _PasswordSetupPageState();
}

class _PasswordSetupPageState extends State<PasswordSetupPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _showPasswords = false;
  bool _saving = false;

  Future<void> _setPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          password: _passwordController.text,
          data: {
            'full_name': widget.name,
            'business_name': widget.businessName,
            'mobile': widget.mobile,
            // L3: the server now knows this account has a password.
            'password_set': true,
          },
        ),
      );
      // The sign-up is complete; business set-up follows the server
      // (AuthGate shows it while the account has no business profile).
      await PendingSignup.clear();
      if (!mounted) return;
      await widget.onFinished?.call();
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to set password: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set your password')),
    body: SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Create a secure password',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Android/Google Password Manager may offer to save this password.',
            ),
            const SizedBox(height: 24),
            AutofillGroup(
              child: Column(
                children: [
                  LabeledField(
                    label: 'Password',
                    child: TextFormField(
                      controller: _passwordController,
                      obscureText: !_showPasswords,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _showPasswords = !_showPasswords),
                          icon: Icon(
                            _showPasswords
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value != null && value.length >= 8
                          ? null
                          : 'Use at least 8 characters',
                    ),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Confirm password',
                    child: TextFormField(
                      controller: _confirmController,
                      obscureText: !_showPasswords,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: const InputDecoration(),
                      validator: (value) => value == _passwordController.text
                          ? null
                          : 'Passwords do not match',
                      onFieldSubmitted: (_) => _setPassword(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: _saving ? null : _setPassword,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.lock_reset_outlined),
              label: Text(_saving ? 'Saving...' : 'Set password and continue'),
            ),
            const SizedBox(height: 8),
            // L2: never a dead end.
            TextButton(
              onPressed: _saving
                  ? null
                  : () async {
                      await PendingSignup.clear();
                      if (context.mounted) {
                        await signOutEverywhereOnThisDevice(
                          context,
                          confirm: false,
                        );
                      }
                    },
              child: const Text('Cancel and log out'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The signed-in user's email, or '' before Supabase is ready.
String _signedInEmail() {
  try {
    return Supabase.instance.client.auth.currentUser?.email ?? '';
  } catch (_) {
    return '';
  }
}

class BusinessOnboardingPage extends StatefulWidget {
  const BusinessOnboardingPage({
    super.key,
    required this.ownerName,
    required this.businessName,
    required this.mobile,
    this.onFinished,
    this.onSetUpLater,
    this.minimal = false,
  });

  final String ownerName;
  final String businessName;
  final String mobile;

  /// Called when set-up is done (AuthGate then opens Home).
  final Future<void> Function()? onFinished;

  /// C6: "Set up later" for a normal sign-up (AuthGate only).
  final Future<void> Function()? onSetUpLater;

  /// C6: only the minimum before a first invoice or quotation: business
  /// name, PAN, GST and address, in one step. Terms, logo, bank and UPI
  /// keep their defaults and can be added in Settings.
  final bool minimal;

  @override
  State<BusinessOnboardingPage> createState() => _BusinessOnboardingPageState();
}

class _BusinessOnboardingPageState extends State<BusinessOnboardingPage> {
  static const _standardQuotationTerms = DocumentDefaults.quotation;
  static const _standardInvoiceTerms = DocumentDefaults.invoice;

  final _detailsKey = GlobalKey<FormState>();
  final _termsKey = GlobalKey<FormState>();
  final _brandingKey = GlobalKey<FormState>();
  late final TextEditingController _ownerController;
  late final TextEditingController _businessController;
  late final TextEditingController _gstinController;
  final _address = _AddressDraft.fromProfile(const {});
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _panController;
  late final TextEditingController _invoicePrefixController;
  late final TextEditingController _quotationPrefixController;
  late final TextEditingController _quotationTermsController;
  late final TextEditingController _invoiceTermsController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _branchController;
  late final TextEditingController _accountController;
  late final TextEditingController _ifscController;
  final _upiController = TextEditingController();

  /// No default: the owner must answer (CR-25 change 1).
  bool? _gstRegistered;
  String _gstRegistrationType = 'Regular';
  bool _verifying = false;
  bool _gstVerified = false;
  String? _gstStatusText;
  bool _saving = false;
  bool _lookingUpIfsc = false;
  String? _ifscMessage;
  int _step = 0;
  String _logoPath = '';
  String _signaturePath = '';
  String _qrPath = '';

  @override
  void initState() {
    super.initState();
    _ownerController = TextEditingController(text: widget.ownerName);
    _businessController = TextEditingController(text: widget.businessName);
    _gstinController = TextEditingController();
    _phoneController = TextEditingController(text: widget.mobile);
    _emailController = TextEditingController(text: _signedInEmail());
    _quotationTermsController = TextEditingController(
      text: _standardQuotationTerms,
    );
    _invoiceTermsController = TextEditingController(
      text: _standardInvoiceTerms,
    );
    _bankNameController = TextEditingController();
    _branchController = TextEditingController();
    _accountController = TextEditingController();
    _ifscController = TextEditingController();
    _panController = TextEditingController();
    _invoicePrefixController = TextEditingController(text: 'INV');
    _quotationPrefixController = TextEditingController(text: 'QTN');
  }

  @override
  void dispose() {
    for (final controller in [
      _ownerController,
      _businessController,
      _gstinController,
      _phoneController,
      _emailController,
      _quotationTermsController,
      _invoiceTermsController,
      _bankNameController,
      _branchController,
      _accountController,
      _ifscController,
      _upiController,
      _panController,
      _invoicePrefixController,
      _quotationPrefixController,
    ]) {
      controller.dispose();
    }
    _address.dispose();
    super.dispose();
  }

  Future<void> _verifyGstin() async {
    final gstin = _gstinController.text.trim().toUpperCase();
    final problem = gstinError(gstin, required: true);
    if (problem != null) {
      await showGstinResult(context, problem);
      return;
    }
    setState(() => _verifying = true);
    try {
      final data = await _lookupGstin(gstin);
      if (!mounted) return;
      final status = gstinStatusMessage(data['status']);
      setState(() {
        _gstinController.text = data['gstin']?.toString() ?? gstin;
        _panController.text =
            panFromGstin(_gstinController.text) ?? _panController.text;
        final legalName = data['legal_name']?.toString().trim() ?? '';
        final tradeName = data['trade_name']?.toString().trim() ?? '';
        if (tradeName.isNotEmpty || legalName.isNotEmpty) {
          _businessController.text = _titleCase(
            tradeName.isNotEmpty ? tradeName : legalName,
          );
        }
        _fillAddressFromGst(_address, data['address']?.toString() ?? '');
        _gstVerified = true;
        _gstStatusText = status;
      });
      await showGstinResult(context, status);
    } catch (error) {
      if (mounted) {
        await showGstinResult(
          context,
          error is StateError ? error.message : 'GSTIN lookup failed.',
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _pickImage(String type) async {
    final path = await _pickAndEditImage(
      context,
      label: type == 'qr' ? 'payment QR' : type,
    );
    if (path == null || !mounted) return;
    setState(() {
      if (type == 'logo') _logoPath = path;
      if (type == 'signature') _signaturePath = path;
      if (type == 'qr') _qrPath = path;
    });
  }

  Future<void> _editImage(String type) async {
    final current = switch (type) {
      'logo' => _logoPath,
      'signature' => _signaturePath,
      _ => _qrPath,
    };
    final bytes = await readLocalFile(current);
    if (bytes == null || !mounted) return;
    final path = await editBusinessImage(
      context,
      bytes: bytes,
      kind: _imageKindFor(type),
      businessName: BusinessSettings.profile.value['name'] ?? '',
    );
    if (path == null || !mounted) return;
    setState(() {
      if (type == 'logo') _logoPath = path;
      if (type == 'signature') _signaturePath = path;
      if (type == 'qr') _qrPath = path;
    });
  }

  void _removeImage(String type) => setState(() {
    if (type == 'logo') _logoPath = '';
    if (type == 'signature') _signaturePath = '';
    if (type == 'qr') _qrPath = '';
  });

  Widget _brandingTiles() => Row(
    children: [
      for (final (type, label) in const [
        ('logo', 'Logo'),
        ('signature', 'Signature'),
        ('qr', 'Payment QR'),
      ]) ...[
        if (type != 'logo') const SizedBox(width: 10),
        Expanded(
          child: BusinessImageTile(
            label: label,
            path: switch (type) {
              'logo' => _logoPath,
              'signature' => _signaturePath,
              _ => _qrPath,
            },
            onUpload: () => _pickImage(type),
            onEdit: () => _editImage(type),
            onDraw: type == 'signature' ? _drawSignature : null,
            onRemove: () => _removeImage(type),
          ),
        ),
      ],
    ],
  );

  Future<void> _drawSignature() async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => const SignaturePadDialog(),
    );
    if (path != null && mounted) setState(() => _signaturePath = path);
  }

  Future<void> _lookupOnboardingIfsc(String value) async {
    final ifsc = value.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
      setState(() => _ifscMessage = null);
      return;
    }
    setState(() {
      _lookingUpIfsc = true;
      _ifscMessage = null;
    });
    try {
      final response = await http.get(
        Uri.parse('https://ifsc.razorpay.com/$ifsc'),
      );
      if (response.statusCode != 200) throw StateError('Not found');
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _bankNameController.text = data['BANK']?.toString() ?? '';
        _branchController.text = data['BRANCH']?.toString() ?? '';
        _ifscMessage = 'Bank and branch filled from IFSC.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _ifscMessage = 'Unable to verify this IFSC right now.');
      }
    } finally {
      if (mounted) setState(() => _lookingUpIfsc = false);
    }
  }

  Future<void> _continue() async {
    if (_step == 0) {
      if (_gstRegistered == true) {
        _panController.text =
            panFromGstin(_gstinController.text) ?? _panController.text;
      }
      if (!_detailsKey.currentState!.validate()) return;
      if (_gstRegistered == true && !_gstVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verify the GSTIN before continuing.')),
        );
        return;
      }
      // C10: one PAN = one account.
      if (!await panAvailable(_panController.text)) {
        if (mounted) await showPanTaken(context);
        return;
      }
      if (!mounted) return;
      if (widget.minimal) {
        await _finish();
        return;
      }
    }
    if (_step == 1 && !_termsKey.currentState!.validate()) return;
    setState(() => _step++);
  }

  Future<void> _finish() async {
    if (_brandingKey.currentState?.validate() == false) return;
    setState(() => _saving = true);
    try {
      // L3: never overwrite a saved business profile from set-up. If the
      // server already has one (set up on another device), load it instead.
      final user = Supabase.instance.client.auth.currentUser;
      final existing = user == null
          ? null
          : await Supabase.instance.client
                .from('business_profiles')
                .select('user_id')
                .eq('user_id', user.id)
                .maybeSingle();
      if (existing != null) {
        await BusinessSettings.syncFromCloud(clearIfMissing: true);
        await PendingSignup.clear();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your business was already set up, so nothing was changed.',
            ),
          ),
        );
        await _done();
        return;
      }
      await BusinessSettings.setGstRegistered(_gstRegistered == true);
      await BusinessSettings.setDocumentTerms(
        quotation: _quotationTermsController.text.trim(),
        invoice: _invoiceTermsController.text.trim(),
      );
      await BusinessSettings.saveProfile(createOnly: true, {
        'ownerName': _ownerController.text.trim(),
        'name': _businessController.text.trim(),
        ..._address.toProfile(),
        'gstin': _gstRegistered == true
            ? _gstinController.text.trim().toUpperCase()
            : '',
        'phone': _normaliseIndianMobile(_phoneController.text),
        'email': _emailController.text.trim(),
        'bankName': _bankNameController.text.trim(),
        'bankBranch': _branchController.text.trim(),
        'bankAccount': _accountController.text.trim(),
        'ifsc': _ifscController.text.trim().toUpperCase(),
        'logoPath': _logoPath,
        'signaturePath': _signaturePath,
        'qrPath': _qrPath,
        'upiId': _upiController.text.trim().toLowerCase(),
        'pan': _panController.text.trim().toUpperCase(),
        'gstRegistrationType': _gstRegistrationType,
        'invoicePrefix': _invoicePrefixController.text.trim().toUpperCase(),
        'quotationPrefix': _quotationPrefixController.text.trim().toUpperCase(),
      });
      await PendingSignup.clear();
      invoiceChanges.value++;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Your business is set up.')));
      // L3: straight to Home; the password was just set.
      await _done();
    } catch (error) {
      if (mounted && isPanTakenError(error)) {
        await showPanTaken(context);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to complete setup: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _done() async {
    final finished = widget.onFinished;
    if (finished != null) {
      await finished();
    } else if (mounted) {
      _returnToDashboard(context);
    }
  }

  static const _stepNames = ['Business', 'Terms', 'Branding'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = switch (_step) {
      0 => _detailsStep(),
      1 => _termsStep(),
      _ => _brandingStep(),
    };
    return Scaffold(
      body: SafeArea(
        child: FormWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      SquareIconButton(
                        icon: Icons.arrow_back,
                        tooltip: 'Back',
                        onPressed: () => setState(() => _step--),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.minimal
                                ? 'Your business details'
                                : 'Set up your business',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineSmall,
                          ),
                          Text(
                            widget.minimal
                                ? 'Needed before your first invoice or quotation.'
                                : 'Step ${_step + 1} of 3 · takes about a minute',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (widget.minimal)
                      SquareIconButton(
                        icon: Icons.close,
                        tooltip: 'Not now',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).maybePop(false),
                      )
                    else ...[
                      if (widget.onSetUpLater != null && _step == 0)
                        TextButton(
                          key: const ValueKey('set-up-later'),
                          onPressed: _saving ? null : widget.onSetUpLater,
                          child: const Text('Set up later'),
                        ),
                      // L3: there is always a way out.
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => signOutEverywhereOnThisDevice(context),
                        child: const Text('Log out'),
                      ),
                    ],
                  ],
                ),
              ),
              // Step bar: orange for done and current steps.
              if (!widget.minimal)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i <= _step
                                      ? SimplekColors.orange
                                      : theme.colorScheme.outlineVariant,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${i + 1}. ${_stepNames[i]}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inter(
                                  12,
                                  i == _step
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  i == _step
                                      ? theme.colorScheme.onSurface
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  child: KeyedSubtree(key: ValueKey(_step), child: content),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: SafeArea(
          top: false,
          child: FormWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() => _step--),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      onPressed: _step == 2
                          ? (_saving ? null : _finish)
                          : (_saving ? null : _continue),
                      child: _saving
                          ? const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: SimplekColors.navy,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text('Saving…'),
                              ],
                            )
                          : Text(
                              widget.minimal
                                  ? 'Save and continue'
                                  : _step == 2
                                  ? 'Finish setup'
                                  : 'Continue',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailsStep() => Form(
    key: _detailsKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labeledText(
          _ownerController,
          'Your name',
          required: true,
          autofillHints: const [AutofillHints.name],
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          validator: (value) =>
              value.trim().length < 2 ? 'Enter your name' : null,
        ),
        const SizedBox(height: 14),
        _labeledText(
          _businessController,
          'Business name',
          required: true,
          autofillHints: const [AutofillHints.organizationName],
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          validator: (value) =>
              value.trim().length < 2 ? 'Enter the business name' : null,
        ),
        const SizedBox(height: 18),
        const FieldLabel(
          'Is your business registered under GST?',
          required: true,
        ),
        YesNoFormField(
          initialValue: _gstRegistered,
          yesLabel: 'Yes, registered',
          noLabel: 'No, not registered',
          onChanged: (value) => setState(() {
            _gstRegistered = value;
            _gstVerified = false;
            if (!value) _gstinController.clear();
          }),
        ),
        if (_gstRegistered == true) ...[
          const SizedBox(height: 14),
          LabeledField(
            label: 'GST registration type',
            required: true,
            child: DropdownButtonFormField<String>(
              initialValue: _gstRegistrationType,
              isExpanded: true,
              items: const ['Regular', 'Composition', 'Casual', 'Non-resident']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _gstRegistrationType = value!),
            ),
          ),
          const SizedBox(height: 14),
          _labeledText(
            _gstinController,
            'Business GSTIN',
            required: true,
            hint: '15 characters, e.g. 29ABCDE1234F1Z5',
            inputFormatters: upperCaseCodeFormatters(15),
            helper: _gstVerified
                ? _gstStatusText
                : 'Verify to fill your registered business name.',
            onChanged: (value) => setState(() {
              _gstVerified = false;
              _gstStatusText = null;
              _panController.text = panFromGstin(value) ?? '';
            }),
            validator: (value) => gstinError(value, required: true),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _verifying ? null : _verifyGstin,
              icon: _verifying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _gstVerified ? Icons.verified : Icons.verified_outlined,
                    ),
              label: Text(_verifying ? 'Verifying…' : 'Verify GSTIN'),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _panField(_panController, gst: _gstRegistered == true),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _labeledText(
                _invoicePrefixController,
                'Invoice prefix',
                required: true,
                inputFormatters: upperCaseCodeFormatters(20),
                validator: (value) => _prefixValidator(value),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _labeledText(
                _quotationPrefixController,
                'Quotation prefix',
                required: true,
                inputFormatters: upperCaseCodeFormatters(20),
                validator: (value) => _prefixValidator(value),
              ),
            ),
          ],
        ),
        _PrefixLengthWarning([
          _invoicePrefixController,
          _quotationPrefixController,
        ]),
        const SizedBox(height: 20),
        Text(
          'Business address',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        _BusinessAddressFields(
          draft: _address,
          lockedState: _gstRegistered == true
              ? _gstinState(_gstinController.text)
              : null,
        ),
        const SizedBox(height: 14),
        _labeledText(
          _phoneController,
          'Mobile number',
          optional: true,
          hint: '10 digits',
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [_IndianMobileFormatter()],
          validator: _mobileError,
        ),
        const SizedBox(height: 14),
        _labeledText(
          _emailController,
          'Business email',
          required: true,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          maxLength: 254,
          validator: (value) => _emailValidator(value),
        ),
      ],
    ),
  );

  Widget _termsStep() => Form(
    key: _termsKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'These standard terms are editable now and on every document.',
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Default quotation terms',
          optional: true,
          child: TextFormField(
            controller: _quotationTermsController,
            minLines: 5,
            maxLines: 9,
            decoration: const InputDecoration(),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Add quotation terms'
                : null,
          ),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Default invoice terms',
          optional: true,
          child: TextFormField(
            controller: _invoiceTermsController,
            minLines: 5,
            maxLines: 9,
            decoration: const InputDecoration(),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Add invoice terms'
                : null,
          ),
        ),
      ],
    ),
  );

  Widget _brandingStep() => Form(
    key: _brandingKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Upload your logo and signature. Enter a UPI ID to generate a QR code, or attach an existing payment QR image.',
        ),
        const SizedBox(height: 14),
        _brandingTiles(),
        const SizedBox(height: 6),
        Text(
          'Tap a tile to upload, crop, draw or remove.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 18),
        LabeledField(
          label: 'UPI ID (optional)',
          child: TextFormField(
            controller: _upiController,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'business@bank',
              helperText:
                  'A scannable UPI payment QR code will be generated automatically.',
            ),
            validator: (value) {
              final upi = value?.trim() ?? '';
              return upi.isEmpty || _isValidUpiId(upi)
                  ? null
                  : 'Enter a valid UPI ID';
            },
          ),
        ),
        if (_isValidUpiId(_upiController.text)) ...[
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: [
                QrImageView(
                  backgroundColor: Colors.white,
                  data: _upiPaymentUri(
                    _upiController.text,
                    _businessController.text,
                  ),
                  size: 170,
                ),
                const Text('UPI payment QR preview'),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        Text('Bank details', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        LabeledField(
          label: 'IFSC code',
          optional: true,
          child: TextFormField(
            controller: _ifscController,
            inputFormatters: upperCaseCodeFormatters(11),
            onChanged: _lookupOnboardingIfsc,
            decoration: const InputDecoration(
              helperText:
                  'Enter the IFSC Code to prefill bank and branch details',
            ),
            validator: (value) =>
                value == null ||
                    value.trim().isEmpty ||
                    RegExp(
                      r'^[A-Z]{4}0[A-Z0-9]{6}$',
                    ).hasMatch(value.trim().toUpperCase())
                ? null
                : 'Enter a valid IFSC code',
          ),
        ),
        if (_lookingUpIfsc || _ifscMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            _lookingUpIfsc ? 'Looking up bank and branch...' : _ifscMessage!,
          ),
        ],
        const SizedBox(height: 12),
        LabeledField(
          label: 'Bank name',
          optional: true,
          child: TextFormField(
            controller: _bankNameController,
            decoration: const InputDecoration(),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Branch',
          optional: true,
          child: TextFormField(
            controller: _branchController,
            decoration: const InputDecoration(),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Account number',
          optional: true,
          child: TextFormField(
            controller: _accountController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(),
          ),
        ),
      ],
    ),
  );
}

class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key});

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleSearch(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() {
        _results = [];
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), _search);
  }

  Future<void> _search() async {
    final query = _controller.text.trim().toLowerCase();
    if (query.length < 2) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // The server searches everything (CR-25B B2); the newest matches of
      // each kind are shown.
      final term = _searchTerm(query);
      final client = Supabase.instance.client;
      const each = 20;
      final data = await Future.wait([
        client
            .from('customers')
            .select()
            .eq('is_active', true)
            .or(
              _ilikeAny([
                'name',
                'phone',
                'email',
                if (BusinessSettings.isGstRegistered.value) 'gstin',
              ], term),
            )
            .order('name')
            .limit(each),
        client
            .from('products')
            .select('id, name, product_type, hsn_sac_code, selling_price')
            .eq('is_active', true)
            .or(_ilikeAny(['name', 'product_type', 'hsn_sac_code'], term))
            .order('name')
            .limit(each),
        client
            .from('invoices')
            .select(
              'id, invoice_number, customer_name, invoice_date, status, total_amount, description',
            )
            .or(
              _ilikeAny([
                'invoice_number',
                'customer_name',
                'status',
                'description',
              ], term),
            )
            .order('invoice_date', ascending: false)
            .limit(each),
        client
            .from('quotations')
            .select(
              'id, quotation_number, customer_name, quotation_date, status, total_amount',
            )
            .or(
              _ilikeAny(['quotation_number', 'customer_name', 'status'], term),
            )
            .order('quotation_date', ascending: false)
            .limit(each),
      ]).timeout(const Duration(seconds: 15));
      final searchable = <Map<String, dynamic>>[
        for (final (rows, type) in [
          (data[0], 'customer'),
          (data[1], 'product'),
          (data[2], 'invoice'),
          (data[3], 'quotation'),
        ])
          for (final row in rows) {...row, '_type': type},
      ];
      if (mounted && query == _controller.text.trim().toLowerCase()) {
        setState(() => _results = searchable);
      }
    } catch (error) {
      final cachedCustomers = await OfflineStore.readList('customers');
      final cachedProducts = await OfflineStore.readList('products');
      final cached = <Map<String, dynamic>>[];
      for (final row in cachedCustomers) {
        if ('${row['name']} ${row['phone']} ${row['email']} ${row['gstin']}'
            .toLowerCase()
            .contains(query)) {
          cached.add({...row, '_type': 'customer'});
        }
      }
      for (final row in cachedProducts) {
        if ('${row['name']} ${row['product_type']} ${row['hsn_sac_code']}'
            .toLowerCase()
            .contains(query)) {
          cached.add({...row, '_type': 'product'});
        }
      }
      if (mounted) {
        setState(() {
          _results = cached;
          _error = cached.isEmpty
              ? 'Search is unavailable while offline.'
              : 'Showing cached customers and items.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Map<String, dynamic> result) {
    final type = result['_type'];
    final page = switch (type) {
      'customer' => CustomerHistoryPage(customer: result),
      'product' => const ProductsPage(),
      'invoice' => InvoiceViewPage(invoiceId: result['id'].toString()),
      _ => const QuotationsPage(),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Search Simplek')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _scheduleSearch,
            decoration: InputDecoration(
              hintText: 'Customers, items, invoices, quotations',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: _results.isEmpty
              ? Center(
                  child: Text(
                    // App-feel rule 7 (13 Dec 2026): say what to try next.
                    _controller.text.trim().length < 2
                        ? 'Type at least 2 letters or numbers to search.'
                        : 'Nothing matches that. Try part of a name, a phone '
                              'number or an invoice number.',
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, index) {
                    final result = _results[index];
                    final type = result['_type']?.toString() ?? '';
                    final title = switch (type) {
                      'customer' => result['name'],
                      'product' => result['name'],
                      'invoice' => invoiceNumberOrDraft(result),
                      _ => result['quotation_number'],
                    };
                    final subtitle = switch (type) {
                      'customer' =>
                        '${result['phone'] ?? ''} ${result['gstin'] ?? ''}',
                      'product' =>
                        '${result['product_type'] ?? ''} • ₹${result['selling_price'] ?? 0}',
                      _ =>
                        '${result['customer_name'] ?? ''} • ${(result['status'] ?? '').toString().toUpperCase()}',
                    };
                    final icon = switch (type) {
                      'customer' => Icons.person_outline,
                      'product' => Icons.inventory_2_outlined,
                      'invoice' => Icons.receipt_long_outlined,
                      _ => Icons.request_quote_outlined,
                    };
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Icon(icon)),
                        title: Text(title?.toString() ?? 'Record'),
                        subtitle: Text(subtitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(result),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // R10: the period and chart days are remembered while the app is open.
  static HomePeriod _lastPeriod = HomePeriod.month;
  static DateTimeRange? _lastCustom;
  static int _lastDays = 7;

  HomeSummary _summary = HomeSummary.empty;
  List<Map<String, dynamic>> _recent = [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());
  HomeRange get _range =>
      HomeRange.of(_lastPeriod, _today, custom: _lastCustom);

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
    final request = ++_request;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final summary = HomeSummary.load(_range, today: _today, days: _lastDays);
      final recent = _loadRecent();
      final loaded = await summary;
      final rows = await recent;
      if (!mounted || request != _request) return;
      setState(() {
        _summary = loaded;
        _recent = rows;
      });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// The five newest invoices (no drafts or cancelled ones), as Reports
  /// count them; offline from the phone's copy.
  Future<List<Map<String, dynamic>>> _loadRecent() async {
    try {
      final rows = await Supabase.instance.client
          .from('invoices')
          .select(
            'id, invoice_number, customer_name, invoice_date, due_date, '
            'status, total_amount, balance_amount',
          )
          .neq('status', 'draft')
          .neq('status', 'cancelled')
          .order('invoice_date', ascending: false)
          .order('created_at', ascending: false)
          .limit(5)
          .timeout(const Duration(seconds: 15));
      return List<Map<String, dynamic>>.from(rows);
    } catch (error) {
      final copy = OfflineSync.localFor(error);
      if (copy == null) rethrow;
      final recent = countedInvoices(copy.rows('invoices')).toList()
        ..sort((a, b) {
          final day = '${b['invoice_date']}'.compareTo('${a['invoice_date']}');
          return day != 0
              ? day
              : '${b['created_at']}'.compareTo('${a['created_at']}');
        });
      return recent.take(5).toList();
    }
  }

  Future<void> _choosePeriod(HomePeriod period) async {
    if (period == HomePeriod.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 10),
        lastDate: DateTime(now.year, now.month, now.day),
        initialDateRange: _lastCustom,
        helpText: 'Select the dates',
        saveText: 'Apply',
      );
      if (range == null) return;
      _lastCustom = range;
    }
    _lastPeriod = period;
    await _load();
  }

  Future<void> _openQuotation(String id) async {
    Map<String, dynamic>? quotation;
    try {
      quotation = await Supabase.instance.client
          .from('quotations')
          .select()
          .eq('id', id)
          .maybeSingle();
    } catch (error) {
      final copy = OfflineSync.localFor(error);
      if (copy == null) rethrow;
      quotation = copy
          .rows('quotations')
          .where((row) => '${row['id']}' == id)
          .firstOrNull;
    }
    if (quotation == null || !mounted) return;
    _openPage(context, QuotationPreviewPage(quotation: quotation));
  }

  /// Opens WhatsApp with [message], to [phone] when it is a mobile number;
  /// otherwise WhatsApp asks whom to send it to.
  Future<void> _whatsApp(Object? phone, String message) async {
    final number = whatsappNumber('${phone ?? ''}');
    final uri = number == null
        ? Uri.https('wa.me', '/', {'text': message})
        : whatsappChatUri(number, message);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't open WhatsApp.")));
    }
  }

  void _remind(Map<String, dynamic> invoice) => _whatsApp(
    invoice['phone'],
    reminderMessage(
      customerName: '${invoice['customer_name'] ?? ''}',
      number: '${invoice['invoice_number'] ?? ''}',
      from: businessMessageSender(),
      balance: Paise.parse(invoice['balance_amount']),
      dueDate: parseStoredDate(invoice['due_date']) ?? _today,
    ),
  );

  void _followUp(Map<String, dynamic> quote) => _whatsApp(
    quote['phone'],
    followUpMessage(
      customerName: '${quote['customer_name'] ?? ''}',
      number: '${quote['quotation_number'] ?? ''}',
      from: businessMessageSender(),
      total: Paise.parse(quote['total_amount']),
      validUntil: parseStoredDate(quote['valid_until']) ?? _today,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final readOnly = BusinessAccess.readOnly;
    void reports() => _openPage(context, const ReportsPage());
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PlanCard(onlyWhenNear: true),
            const OfflineAsOfNote(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ValueListenableBuilder<Map<String, String>>(
                  valueListenable: BusinessSettings.profile,
                  builder: (context, profile, _) => HomeView(
                    profile: profile,
                    summary: _summary,
                    recent: _recent,
                    period: _lastPeriod,
                    range: _range,
                    today: _today,
                    onPeriod: _choosePeriod,
                    chartDays: _lastDays,
                    // The web app gets the 7 / 30 days switch.
                    onChartDays: kIsWeb
                        ? (days) {
                            _lastDays = days;
                            _load();
                          }
                        : null,
                    loading: _loading,
                    error: _error,
                    readOnly: readOnly,
                    actions: HomeActions(
                      onNewInvoice: readOnly
                          ? null
                          : () =>
                                _openPage(context, const InvoiceBuilderPage()),
                      onNewQuotation: () =>
                          _openPage(context, const QuotationBuilderPage()),
                      onNewCustomer: () async {
                        await _showCustomerForm(context);
                        if (mounted) await _load();
                      },
                      onRecordPayment: () =>
                          _openPage(context, const PaymentsPage()),
                      onNewItem: () =>
                          _openPage(context, const AddProductPage()),
                      onSearch: () =>
                          _openPage(context, const GlobalSearchPage()),
                      onRefresh: _load,
                      onDues: reports,
                      onPaymentsReport: reports,
                      onCustomersReport: reports,
                      onItemsReport: reports,
                      onInvoices: () => DesignSettings.destination.value = 1,
                      onOpenInvoice: (id) =>
                          _openPage(context, InvoiceViewPage(invoiceId: id)),
                      onOpenQuotation: _openQuotation,
                      onRemind: readOnly ? null : _remind,
                      onFollowUp: readOnly ? null : _followUp,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Map<String, dynamic>?> _showCustomerForm(
  BuildContext context, {
  Map<String, dynamic>? customer,
  String? initialName,
}) async {
  // A bottom sheet on phones, a dialog on wider screens (NewCustomer.png).
  final saved = MediaQuery.sizeOf(context).width < 600
      ? await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => CustomerFormDialog(
            customer: customer,
            initialName: initialName,
            asSheet: true,
          ),
        )
      : await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (_) =>
              CustomerFormDialog(customer: customer, initialName: initialName),
        );

  if (saved != null && context.mounted) {
    unawaited(HapticFeedback.mediumImpact());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Customer saved successfully')),
    );
  }

  return saved;
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage>
    with _ServerList<CustomersPage> {
  static const _sorts = [('newest', 'Newest first'), ('name', 'Name A–Z')];

  String _sort = 'newest';
  bool _showingCached = false;
  int _customerCount = 0;
  _Totals _totals = _Totals.empty;

  /// What the customers on this page still owe, by lower-case name
  /// (invoices store the name).
  Map<String, Paise> _dues = const {};

  @override
  String get urlTab => 'customers';

  @override
  Map<String, String> get urlFilters => {
    'sort': _sort == 'newest' ? '' : _sort,
  };

  @override
  void readUrlFilters(Map<String, String> params) {
    _sort = params['sort'] == 'name' ? 'name' : 'newest';
  }

  @override
  void initState() {
    super.initState();
    initServerList();
    invoiceChanges.addListener(_loadTotals);
    _loadTotals();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_loadTotals);
    disposeServerList();
    super.dispose();
  }

  Future<void> _loadTotals() async {
    try {
      final results = await Future.wait<Object>([
        _Totals.load(),
        Supabase.instance.client
            .from('customers')
            .select('id')
            .eq('is_active', true)
            .count(CountOption.exact),
      ]);
      if (!mounted) return;
      setState(() {
        _totals = results[0] as _Totals;
        _customerCount = (results[1] as PostgrestResponse).count;
      });
    } catch (_) {
      // The tiles keep their last values.
    }
  }

  @override
  Future<PageResult> fetchPage(int from, int to) async {
    final term = _searchTerm(search.text);
    try {
      await OfflineStore.flush('customers', 'customers');
      if (mounted) {
        unawaited(
          _showSyncRejections(
            context,
            'customers',
            (item) => 'Customer "${item['name'] ?? ''}"',
          ),
        );
      }
      var query = Supabase.instance.client
          .from('customers')
          .select()
          .eq('is_active', true);
      if (term.isNotEmpty) {
        query = query.or(
          _ilikeAny([
            'name',
            'phone',
            'email',
            if (BusinessSettings.isGstRegistered.value) 'gstin',
          ], term),
        );
      }
      final page = await _pageOf(
        _sort == 'name'
            ? query.order('name', ascending: true)
            : query.order('created_at', ascending: false),
        from,
        to,
      );
      unawaited(OfflineStore.mergeCached('customers', page.rows));
      unawaited(_loadDues(page.rows));
      _showingCached = false;
      return page;
    } catch (error) {
      // Offline: the customers this device has seen, filtered here.
      if (from != 0) rethrow;
      final cached = (await OfflineStore.readList('customers')).where((row) {
        if (term.isEmpty) return true;
        final query = term.toLowerCase();
        return [
          row['name'],
          row['phone'],
          row['email'],
          row['gstin'],
        ].whereType<String>().any((v) => v.toLowerCase().contains(query));
      }).toList();
      if (cached.isEmpty) rethrow;
      _showingCached = true;
      return PageResult(cached, cached.length);
    }
  }

  Future<void> _loadDues(List<Map<String, dynamic>> customers) async {
    final names = [
      for (final customer in customers)
        if ((customer['name'] as String?)?.trim().isNotEmpty ?? false)
          customer['name'] as String,
    ];
    if (names.isEmpty) return;
    try {
      final rows = await Supabase.instance.client.rpc(
        'customer_balances',
        params: {'p_names': names},
      );
      final dues = <String, Paise>{};
      for (final row in List<Map<String, dynamic>>.from(rows as List)) {
        final name = row['customer_name']?.toString().trim().toLowerCase();
        if (name == null) continue;
        dues[name] = (dues[name] ?? Paise.zero) + Paise.parse(row['due']);
      }
      if (mounted) setState(() => _dues = {..._dues, ...dues});
    } catch (_) {
      // The list still works without the amounts.
    }
  }

  Future<void> _addCustomer() async {
    final saved = await _showCustomerForm(context);
    if (saved != null) {
      await rows.refresh();
      await _loadTotals();
    }
  }

  Future<void> _editCustomer(Map<String, dynamic> customer) async {
    final saved = await _showCustomerForm(context, customer: customer);
    if (saved != null) await rows.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: BusinessAccess.readOnly
          ? null
          : CreateButton(
              label: 'New customer',
              onPressed: _addCustomer,
              collapsed: fabCollapsed,
            ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(
              title: _showingCached ? 'Customers (offline)' : 'Customers',
              actions: [
                _SortButton(
                  options: _sorts,
                  selected: _sort,
                  onSelected: (value) {
                    setState(() => _sort = value);
                    filtersChanged();
                  },
                ),
              ],
            ),
            Expanded(
              child: pagedListBody(
                noun: 'customers',
                filtered: hasSearch,
                pinned: [
                  _ListSearch(
                    controller: search,
                    hint: BusinessSettings.isGstRegistered.value
                        ? 'Search name, mobile or GSTIN'
                        : 'Search name or mobile',
                    onChanged: onSearchChanged,
                  ),
                ],
                header: [
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Customers',
                          value: '$_customerCount',
                          tone: TileTone.navy,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Owe you',
                          value: rupees(_totals.money('to_collect').inRupees),
                          tone: TileTone.orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                empty: EmptyState(
                  icon: Icons.people_outline,
                  message: 'No customers yet. Add your first customer.',
                  actionLabel: BusinessAccess.readOnly ? null : 'New customer',
                  onAction: _addCustomer,
                ),
                noMatch: const EmptyState(
                  icon: Icons.people_outline,
                  message: 'No customers match this search.',
                ),
                build: (list) => [
                  RowGroup(
                    children: [for (final customer in list) _row(customer)],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> customer) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final name = customer['name'] as String? ?? 'Unnamed customer';
    final due = _dues[name.trim().toLowerCase()] ?? Paise.zero;
    // R11: the second line is the mobile (the email when there is none).
    final contact = ((customer['phone'] as String?) ?? '').trim();
    return ListRowTile(
      title: name,
      subtitle: contact.isEmpty
          ? (customer['email'] as String? ?? '')
          : contact,
      onTap: () => _openPage(context, CustomerHistoryPage(customer: customer)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            due > Paise.zero ? '${rupees(due.inRupees)} due' : 'All paid',
            maxLines: 1,
            style: inter(
              13.5,
              FontWeight.w700,
              due > Paise.zero
                  ? (dark
                        ? SimplekColors.orangeOnDark
                        : SimplekColors.orangeText)
                  : invoiceStateColor(InvoiceState.paid, dark),
            ),
          ),
          if (!BusinessAccess.readOnly)
            PopupMenuButton<String>(
              popUpAnimationStyle: Motion.menu,
              tooltip: 'Customer actions',
              onSelected: (value) => value == 'edit'
                  ? _editCustomer(customer)
                  : _removeCatalogEntry(
                      context,
                      'customers',
                      customer,
                      rows.refresh,
                    ),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit customer')),
                PopupMenuItem(value: 'delete', child: Text('Delete customer')),
              ],
            ),
        ],
      ),
    );
  }
}

class CustomerHistoryPage extends StatefulWidget {
  const CustomerHistoryPage({super.key, required this.customer});

  final Map<String, dynamic> customer;

  @override
  State<CustomerHistoryPage> createState() => _CustomerHistoryPageState();
}

class _CustomerHistoryPageState extends State<CustomerHistoryPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _quotations = [];
  List<Map<String, dynamic>> _payments = [];
  _Totals _totals = _Totals.empty;

  /// Each list shows this customer's newest documents; the totals above
  /// them cover all of them (CR-25B B2).
  static const _shown = 100;

  static const _invoiceColumns =
      'id, invoice_number, customer_name, customer_gstin, invoice_date, due_date, status, total_amount, paid_amount, balance_amount, terms, place_of_supply, created_at, is_tax_invoice';
  static const _quotationColumns =
      'id, quotation_number, customer_name, quotation_date, valid_until, status, subtotal, tax_amount, total_amount, cgst_amount, sgst_amount, igst_amount, converted_invoice_id, terms, place_of_supply, is_gst_quotation';

  String get _name => widget.customer['name']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _load();
    invoiceChanges.addListener(_load);
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _invoices.isEmpty && _quotations.isEmpty;
      _error = null;
    });
    final name = _name;
    try {
      final client = Supabase.instance.client;
      final results = await Future.wait<Object?>([
        client
            .from('invoices')
            .select(_invoiceColumns)
            .eq('customer_name', name)
            .order('invoice_date', ascending: false)
            .limit(_shown),
        client
            .from('quotations')
            .select(_quotationColumns)
            .eq('customer_name', name)
            .order('quotation_date', ascending: false)
            .limit(_shown),
        client
            .from('payments')
            .select(
              'id, invoice_id, payment_date, amount, payment_method, invoices!inner(invoice_number, customer_name)',
            )
            .eq('invoices.customer_name', name)
            .order('payment_date', ascending: false)
            .limit(_shown),
        _Totals.load(customer: name),
      ]).timeout(const Duration(seconds: 15));
      if (mounted) {
        setState(() {
          _invoices = uniqueById(
            List<Map<String, dynamic>>.from(results[0] as List),
          );
          _quotations = uniqueById(
            List<Map<String, dynamic>>.from(results[1] as List),
          );
          _payments = [
            for (final row in results[2] as List)
              {
                ...Map<String, dynamic>.from(row as Map),
                'invoice_number': (row['invoices'] as Map?)?['invoice_number'],
              },
          ];
          _totals = results[3] as _Totals;
        });
      }
    } catch (error) {
      // Part O3: offline, this customer's documents from the phone's copy.
      final copy = OfflineSync.localFor(error);
      if (copy != null && mounted) {
        List<Map<String, dynamic>> newest(String table, String date) =>
            (copy.rows(table).where((r) => r['customer_name'] == name).toList()
                  ..sort((a, b) => '${b[date]}'.compareTo('${a[date]}')))
                .take(_shown)
                .toList();
        final invoices = newest('invoices', 'invoice_date');
        final numbers = {
          for (final invoice in copy.rows('invoices'))
            if (invoice['customer_name'] == name)
              '${invoice['id']}': invoice['invoice_number'],
        };
        setState(() {
          _invoices = invoices;
          _quotations = newest('quotations', 'quotation_date');
          _payments =
              [
                for (final payment in copy.rows('payments'))
                  if (numbers.containsKey('${payment['invoice_id']}'))
                    {
                      ...payment,
                      'invoice_number': numbers['${payment['invoice_id']}'],
                    },
              ]..sort(
                (a, b) =>
                    '${b['payment_date']}'.compareTo('${a['payment_date']}'),
              );
          _totals = _Totals(
            localDashboardTotals(copy.rows('invoices'), customer: name),
          );
        });
      } else if (mounted) {
        setState(
          () => _error = _connectionMessage(
            error,
            fallback: 'Unable to load this customer.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// R3: opens the invoice view (Share, Download, Record payment, Edit,
  /// Delete); a draft opens where it can be finished, as in Invoices.
  Future<void> _openInvoice(Map<String, dynamic> invoice) async {
    final id = invoice['id']?.toString();
    if (id == null) return;
    if (invoice['status'] == 'draft' && !BusinessAccess.readOnly) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              InvoiceBuilderPage(sourceInvoice: invoice, editExisting: true),
        ),
      );
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => InvoiceViewPage(invoiceId: id)),
      );
    }
    if (mounted) await _load();
  }

  Future<void> _openQuotation(Map<String, dynamic> quotation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuotationPreviewPage(quotation: quotation),
      ),
    );
    if (mounted) await _load();
  }

  /// A payment opens the invoice it was paid against.
  Future<void> _openPayment(Map<String, dynamic> payment) async {
    final id = payment['invoice_id']?.toString();
    if (id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => InvoiceViewPage(invoiceId: id)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = _name.isEmpty ? 'Customer' : _name;
    // Worked out on the server over all of this customer's invoices.
    final sales = _totals.money('total_sales').inRupees;
    final outstanding = _totals.money('to_collect').inRupees;
    final details = [
      for (final key in ['phone', 'email'])
        if ((widget.customer[key]?.toString() ?? '').isNotEmpty)
          widget.customer[key].toString(),
      if ((widget.customer['gstin']?.toString() ?? '').isNotEmpty)
        'GSTIN: ${widget.customer['gstin']}',
    ];
    Widget section(String title, List<Widget> rows, String empty) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        SectionLabel(title),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          SectionCard(
            padding: const EdgeInsets.all(16),
            child: Text(empty, style: theme.textTheme.bodyMedium),
          )
        else
          RowGroup(children: rows),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Customer History')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _loadError(_error!, _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  Text(name, style: theme.textTheme.headlineSmall),
                  for (final line in details) ...[
                    const SizedBox(height: 4),
                    Text(line, style: theme.textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Total billed',
                          value: rupees(sales),
                          tone: TileTone.sky,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatTile(
                          label: 'Outstanding',
                          value: rupees(outstanding),
                          tone: TileTone.orange,
                        ),
                      ),
                    ],
                  ),
                  section('Invoices', [
                    for (final invoice in _invoices)
                      _DocumentRow(
                        key: ValueKey('invoice-${invoice['id']}'),
                        title: invoiceNumberOrDraft(invoice),
                        number: '',
                        date: parseStoredDate(invoice['invoice_date']),
                        amount: Paise.parse(invoice['total_amount']).inRupees,
                        // R12: the same word as the Invoices list.
                        status: invoiceStateOf(invoice).word,
                        waitingId: '${invoice['id']}',
                        onTap: () => _openInvoice(invoice),
                      ),
                  ], 'No invoices for this customer yet.'),
                  section('Quotations', [
                    for (final quote in _quotations)
                      _DocumentRow(
                        key: ValueKey('quotation-${quote['id']}'),
                        title:
                            quote['quotation_number']?.toString() ??
                            'Quotation',
                        number: '',
                        date: parseStoredDate(quote['quotation_date']),
                        amount: Paise.parse(quote['total_amount']).inRupees,
                        status: quote['converted_invoice_id'] != null
                            ? 'converted'
                            : quote['status']?.toString() ?? 'draft',
                        onTap: () => _openQuotation(quote),
                      ),
                  ], 'No quotations for this customer yet.'),
                  section('Payments', [
                    for (final payment in _payments)
                      _DocumentRow(
                        key: ValueKey('payment-${payment['id']}'),
                        title: paymentMethodLabel(payment['payment_method']),
                        number: payment['invoice_number'] == null
                            ? ''
                            : 'For ${payment['invoice_number']}',
                        date: parseStoredDate(payment['payment_date']),
                        amount: Paise.parse(payment['amount']).inRupees,
                        onTap: () => _openPayment(payment),
                      ),
                  ], 'No payments from this customer yet.'),
                ],
              ),
            ),
    );
  }
}

class BusinessSettings {
  static String get _invoiceThemeCacheKey {
    String? user;
    try {
      user = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      // Supabase not started yet (tests): no account.
    }
    return 'business_invoice_theme_${user ?? 'signed_out'}';
  }

  static final themeMode = ValueNotifier(ThemeMode.light);

  static Future<void> setThemeMode(ThemeMode mode) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('app_theme_mode', mode.name);
    themeMode.value = mode;
  }

  static const _secureStorage = FlutterSecureStorage();
  static const _gstRegisteredKey = 'business_gst_registered';
  static const _lightDefaultAppliedKey = 'app_theme_light_default_20261126';
  static const _defaultDueDayKey = 'business_default_due_day';
  static const _quoteValidDaysKey = 'business_quote_valid_days';
  static const _pricesIncludeGstKey = 'business_prices_include_gst';
  static const _defaultTermsKey = 'business_default_terms';
  static const _quotationTermsKey = 'business_quotation_terms';
  static const _invoiceTermsKey = 'business_invoice_terms';
  static const _ownerNameKey = 'business_owner_name';
  static const _businessNameKey = 'business_name';
  static const _businessAddressKey = 'business_address';
  static const _businessGstinKey = 'business_gstin';
  static const _businessPhoneKey = 'business_phone';
  static const _businessWhatsappKey = 'business_whatsapp';
  static const _profileUploadPendingKey = 'business_profile_upload_pending';
  static const _businessEmailKey = 'business_email';
  static const _bankNameKey = 'business_bank_name';
  static const _bankBranchKey = 'business_bank_branch';
  static const _bankAccountKey = 'business_bank_account';
  static const _bankIfscKey = 'business_bank_ifsc';
  static const _logoPathKey = 'business_logo_path';
  static const _signaturePathKey = 'business_signature_path';
  static const _qrPathKey = 'business_qr_path';
  static const _upiIdKey = 'business_upi_id';
  static const _panKey = 'business_pan';
  static const _gstRegistrationTypeKey = 'business_gst_registration_type';
  static const _businessStateKey = 'business_state';
  static const _invoicePrefixKey = 'business_invoice_prefix';
  static const _quotationPrefixKey = 'business_quotation_prefix';

  /// The address split into fields (CR-25 change 11). 'address' keeps the
  /// whole address as one line for older app versions.
  static const _addressFieldKeys = {
    'addressLine1': 'business_address_line1',
    'addressLine2': 'business_address_line2',
    'landmark': 'business_landmark',
    'city': 'business_city',
    'district': 'business_district',
    'pincode': 'business_pincode',
  };
  static const _addressColumns = {
    'addressLine1': 'address_line1',
    'addressLine2': 'address_line2',
    'landmark': 'landmark',
    'city': 'city',
    'district': 'district',
    'pincode': 'pincode',
  };
  static final ValueNotifier<bool> isGstRegistered = ValueNotifier(false);
  static final ValueNotifier<int?> defaultDueDay = ValueNotifier(7);

  /// C3: how many days a new quotation is valid for (owner's default: 6).
  static final ValueNotifier<int> quoteValidDays = ValueNotifier(6);

  /// Owner's request of 14 Dec 2026: whether prices typed on new lines and
  /// new items include GST. Exclusive of GST by default.
  static final ValueNotifier<bool> pricesIncludeGst = ValueNotifier(false);
  static final ValueNotifier<String> defaultTerms = ValueNotifier('');
  static final ValueNotifier<String> quotationTerms = ValueNotifier('');
  static final ValueNotifier<String> invoiceTerms = ValueNotifier('');
  static final ValueNotifier<Map<String, String>> profile = ValueNotifier({});

  static Future<String> _readProtected(
    SharedPreferences preferences,
    String key,
  ) async {
    final protectedValue = await _secureStorage.read(key: key);
    if (protectedValue != null) return protectedValue;
    final legacyValue = preferences.getString(key) ?? '';
    if (legacyValue.isNotEmpty) {
      await _secureStorage.write(key: key, value: legacyValue);
      await preferences.remove(key);
    }
    return legacyValue;
  }

  static Future<void> _writeProtected(
    SharedPreferences preferences,
    String key,
    String value,
  ) async {
    if (value.isEmpty) {
      await _secureStorage.delete(key: key);
    } else {
      await _secureStorage.write(key: key, value: value);
    }
    await preferences.remove(key);
  }

  static Future<String?> _uploadBusinessMedia(
    String localPath,
    String type,
    String userId,
  ) async {
    // '' clears the stored image; null leaves it unchanged, so a missing local
    // copy or a failed upload never erases the cloud reference.
    if (localPath.isEmpty) return '';
    final bytes = await readLocalFile(localPath);
    if (bytes == null) return null;
    try {
      final extension = localPath.split('.').last.toLowerCase();
      final safeExtension = ['png', 'jpg', 'jpeg', 'webp'].contains(extension)
          ? extension
          : 'png';
      final objectPath = '$userId/$type.$safeExtension';
      final contentType = switch (safeExtension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        _ => 'image/png',
      };
      await Supabase.instance.client.storage
          .from('business-media')
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
      return objectPath;
    } catch (_) {
      return null;
    }
  }

  static Future<String> _downloadBusinessMedia(
    String objectPath,
    String type,
    String fallback,
  ) async {
    // An empty path in the cloud means the image was removed.
    if (objectPath.isEmpty) return '';
    try {
      final bytes = await Supabase.instance.client.storage
          .from('business-media')
          .download(objectPath);
      final extension = objectPath.split('.').last.toLowerCase();
      return await writeAppFile('business_$type.$extension', bytes);
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    // UI-25: light is the default, once, for new installs and for anyone on
    // Auto or Dark before the redesign. A theme chosen after that is kept.
    if (preferences.getBool(_lightDefaultAppliedKey) != true) {
      await preferences.setString('app_theme_mode', ThemeMode.light.name);
      await preferences.setBool(_lightDefaultAppliedKey, true);
    }
    themeMode.value = ThemeMode.values.firstWhere(
      (mode) => mode.name == preferences.getString('app_theme_mode'),
      orElse: () => ThemeMode.light,
    );
    final protectedValues = await Future.wait([
      _readProtected(preferences, _businessGstinKey),
      _readProtected(preferences, _bankNameKey),
      _readProtected(preferences, _bankBranchKey),
      _readProtected(preferences, _bankAccountKey),
      _readProtected(preferences, _bankIfscKey),
      _readProtected(preferences, _upiIdKey),
      _readProtected(preferences, _panKey),
    ]);
    isGstRegistered.value = preferences.getBool(_gstRegisteredKey) ?? false;
    defaultDueDay.value = preferences.getInt(_defaultDueDayKey) ?? 7;
    quoteValidDays.value = preferences.getInt(_quoteValidDaysKey) ?? 6;
    pricesIncludeGst.value = preferences.getBool(_pricesIncludeGstKey) ?? false;
    defaultTerms.value = preferences.getString(_defaultTermsKey) ?? '';
    quotationTerms.value = DocumentDefaults.resolve(
      preferences.getString(_quotationTermsKey) ?? defaultTerms.value,
      isQuotation: true,
    );
    invoiceTerms.value = DocumentDefaults.resolve(
      preferences.getString(_invoiceTermsKey) ?? defaultTerms.value,
      isQuotation: false,
    );
    profile.value = {
      'ownerName': preferences.getString(_ownerNameKey) ?? '',
      'name': preferences.getString(_businessNameKey) ?? '',
      'address': preferences.getString(_businessAddressKey) ?? '',
      'gstin': protectedValues[0],
      'phone': preferences.getString(_businessPhoneKey) ?? '',
      'whatsapp': preferences.getString(_businessWhatsappKey) ?? '',
      'email': preferences.getString(_businessEmailKey) ?? '',
      'bankName': protectedValues[1],
      'bankBranch': protectedValues[2],
      'bankAccount': protectedValues[3],
      'ifsc': protectedValues[4],
      'logoPath': preferences.getString(_logoPathKey) ?? '',
      'signaturePath': preferences.getString(_signaturePathKey) ?? '',
      'qrPath': preferences.getString(_qrPathKey) ?? '',
      'upiId': protectedValues[5],
      'pan': protectedValues[6],
      'gstRegistrationType':
          preferences.getString(_gstRegistrationTypeKey) ?? 'Regular',
      'businessState': preferences.getString(_businessStateKey) ?? '',
      'invoicePrefix': preferences.getString(_invoicePrefixKey) ?? 'INV',
      'invoiceTheme':
          preferences.getString(_invoiceThemeCacheKey) ?? 'white-blue',
      'quotationPrefix': preferences.getString(_quotationPrefixKey) ?? 'QTN',
      for (final entry in _addressFieldKeys.entries)
        entry.key: preferences.getString(entry.value) ?? '',
    };
  }

  /// Loads the profile of the business on screen: your own, or the shared
  /// business being viewed. [clearIfMissing] empties the local copy when that
  /// business has no saved profile, so another business's details never linger.
  static Future<void> syncFromCloud({bool clearIfMissing = false}) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final viewing = BusinessAccess.viewing.value;
    // R8/R9: a profile saved offline goes up first, so the server's older
    // copy never overwrites it.
    if (viewing == null && !await uploadPendingProfile()) return;
    try {
      final row = await Supabase.instance.client
          .from('business_profiles')
          .select()
          .eq('user_id', viewing?.ownerId ?? user.id)
          .maybeSingle();
      if (row == null) {
        if (clearIfMissing || viewing != null) {
          await _saveLocalProfile({if (viewing != null) 'name': viewing.name});
        }
        return;
      }
      isGstRegistered.value = row['gst_registered'] == true;
      defaultDueDay.value = row['default_due_day'] as int? ?? 7;
      quoteValidDays.value = row['quote_valid_days'] as int? ?? 6;
      pricesIncludeGst.value = row['prices_include_gst'] == true;
      quotationTerms.value = DocumentDefaults.resolve(
        row['quotation_terms']?.toString(),
        isQuotation: true,
      );
      invoiceTerms.value = DocumentDefaults.resolve(
        row['invoice_terms']?.toString(),
        isQuotation: false,
      );
      final localMedia = profile.value;
      final logoPath = await _downloadBusinessMedia(
        row['logo_object_path']?.toString() ?? '',
        'logo',
        localMedia['logoPath'] ?? '',
      );
      final signaturePath = await _downloadBusinessMedia(
        row['signature_object_path']?.toString() ?? '',
        'signature',
        localMedia['signaturePath'] ?? '',
      );
      final qrPath = await _downloadBusinessMedia(
        row['qr_object_path']?.toString() ?? '',
        'qr',
        localMedia['qrPath'] ?? '',
      );
      await _saveLocalProfile({
        'ownerName': row['owner_name']?.toString() ?? '',
        'name': row['business_name']?.toString() ?? '',
        'address': row['address']?.toString() ?? '',
        'gstin': row['gstin']?.toString() ?? '',
        'phone': row['phone']?.toString() ?? '',
        'whatsapp': row['whatsapp']?.toString() ?? '',
        'email': row['email']?.toString() ?? '',
        'bankName': row['bank_name']?.toString() ?? '',
        'bankBranch': row['bank_branch']?.toString() ?? '',
        'bankAccount': row['bank_account']?.toString() ?? '',
        'ifsc': row['ifsc']?.toString() ?? '',
        'upiId': row['upi_id']?.toString() ?? '',
        'pan': row['pan']?.toString() ?? '',
        'gstRegistrationType':
            row['gst_registration_type']?.toString() ?? 'Regular',
        'businessState': row['business_state']?.toString() ?? '',
        'invoicePrefix': row['invoice_prefix']?.toString() ?? 'INV',
        'invoiceTheme': InvoicePalette.resolve(
          user.userMetadata?['invoice_theme']?.toString(),
        ).id,
        'quotationPrefix': row['quotation_prefix']?.toString() ?? 'QTN',
        for (final entry in _addressColumns.entries)
          entry.key: row[entry.value]?.toString() ?? '',
        'logoPath': logoPath,
        'signaturePath': signaturePath,
        'qrPath': qrPath,
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_gstRegisteredKey, isGstRegistered.value);
      if (defaultDueDay.value == null) {
        await preferences.remove(_defaultDueDayKey);
      } else {
        await preferences.setInt(_defaultDueDayKey, defaultDueDay.value!);
      }
      await preferences.setInt(_quoteValidDaysKey, quoteValidDays.value);
      await preferences.setBool(_pricesIncludeGstKey, pricesIncludeGst.value);
      await preferences.setString(_quotationTermsKey, quotationTerms.value);
      await preferences.setString(_invoiceTermsKey, invoiceTerms.value);
    } on PostgrestException catch (error) {
      // Allows the local cache to keep working until the migration is applied.
      if (error.code != '42P01' && error.code != 'PGRST205') rethrow;
    }
  }

  static Future<void> setGstRegistered(bool value) async {
    isGstRegistered.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_gstRegisteredKey, value);
  }

  static Future<void> setDefaultDueDay(int? value) async {
    defaultDueDay.value = value;
    final preferences = await SharedPreferences.getInstance();
    if (value == null) {
      await preferences.remove(_defaultDueDayKey);
    } else {
      await preferences.setInt(_defaultDueDayKey, value);
    }
  }

  static Future<void> setQuoteValidDays(int value) async {
    quoteValidDays.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_quoteValidDaysKey, value);
  }

  static Future<void> setPricesIncludeGst(bool value) async {
    pricesIncludeGst.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_pricesIncludeGstKey, value);
    // Saved at once, so every device of this business uses it.
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null || BusinessAccess.readOnly) return;
      await Supabase.instance.client
          .from('business_profiles')
          .update({'prices_include_gst': value})
          .eq('user_id', user.id)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Offline or before the migration: kept here and sent with the next
      // profile save.
    }
  }

  static Future<void> setDefaultTerms(String value) async {
    defaultTerms.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_defaultTermsKey, value);
  }

  static Future<void> setDocumentTerms({
    required String quotation,
    required String invoice,
  }) async {
    quotationTerms.value = quotation;
    invoiceTerms.value = invoice;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_quotationTermsKey, quotation);
    await preferences.setString(_invoiceTermsKey, invoice);
  }

  /// Saves the profile here and on the server. With [createOnly] (business
  /// set-up) an existing server row is never overwritten (login fixes L3).
  static Future<void> saveProfile(
    Map<String, String> value, {
    bool createOnly = false,
  }) async {
    if (BusinessAccess.readOnly) {
      throw StateError(BusinessAccess.readOnlyMessage);
    }
    // R8: the WhatsApp number is set on Business details only; other saves
    // keep it.
    value = {'whatsapp': profile.value['whatsapp'] ?? '', ...value};
    await _saveLocalProfile(value);
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final mediaPaths = await Future.wait([
      _uploadBusinessMedia(value['logoPath'] ?? '', 'logo', user.id),
      _uploadBusinessMedia(value['signaturePath'] ?? '', 'signature', user.id),
      _uploadBusinessMedia(value['qrPath'] ?? '', 'qr', user.id),
    ]);
    await Supabase.instance.client.from('business_profiles').upsert({
      'user_id': user.id,
      'owner_name': value['ownerName'] ?? '',
      'business_name': value['name'] ?? '',
      'address': value['address'] ?? '',
      'gst_registered': isGstRegistered.value,
      'gstin': value['gstin'] ?? '',
      'phone': value['phone'] ?? '',
      if (!createOnly) 'whatsapp': value['whatsapp'] ?? '',
      'email': value['email'] ?? '',
      'bank_name': value['bankName'] ?? '',
      'bank_branch': value['bankBranch'] ?? '',
      'bank_account': value['bankAccount'] ?? '',
      'ifsc': value['ifsc'] ?? '',
      'upi_id': value['upiId'] ?? '',
      'quotation_terms': quotationTerms.value,
      'invoice_terms': invoiceTerms.value,
      'default_due_day': defaultDueDay.value,
      'quote_valid_days': quoteValidDays.value,
      'prices_include_gst': pricesIncludeGst.value,
      'pan': value['pan'] ?? '',
      'gst_registration_type': value['gstRegistrationType'] ?? 'Regular',
      'business_state': value['businessState'] ?? '',
      'invoice_prefix': value['invoicePrefix'] ?? 'INV',
      'quotation_prefix': value['quotationPrefix'] ?? 'QTN',
      for (final entry in _addressColumns.entries)
        entry.value: value[entry.key] ?? '',
      if (mediaPaths[0] != null) 'logo_object_path': mediaPaths[0],
      if (mediaPaths[1] != null) 'signature_object_path': mediaPaths[1],
      if (mediaPaths[2] != null) 'qr_object_path': mediaPaths[2],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, ignoreDuplicates: createOnly);
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(
        data: {
          'invoice_theme': InvoicePalette.resolve(value['invoiceTheme']).id,
        },
      ),
    );
  }

  /// R8/R9: saves the profile; offline (or when the server can't be
  /// reached) it is kept on this device and uploaded later. Returns true
  /// when it waits to upload.
  static Future<bool> saveProfileOrKeep(Map<String, String> value) async {
    try {
      await saveProfile(value);
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_profileUploadPendingKey);
      return false;
    } catch (error) {
      if (!_isOfflineError(error) && error is! TimeoutException) rethrow;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_profileUploadPendingKey, true);
      OfflineSync.offline.value = true;
      return true;
    }
  }

  /// True when a profile saved offline is waiting to upload.
  static Future<bool> profileUploadPending() async =>
      (await SharedPreferences.getInstance()).getBool(
        _profileUploadPendingKey,
      ) ??
      false;

  /// Uploads a profile saved offline. Returns false when it still waits
  /// (offline): the device's copy is then the newest and is kept.
  static Future<bool> uploadPendingProfile() async {
    if (!await profileUploadPending()) return true;
    try {
      await saveProfile(profile.value);
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_profileUploadPendingKey);
      return true;
    } catch (error) {
      debugPrint('Business profile waits to upload: $error');
      return false;
    }
  }

  /// Login fixes L4: forgets the signed-out account's business on this
  /// device: the profile (plain and protected keys), the downloaded logo,
  /// signature and QR files, the terms, GST status and due day, so the next
  /// account never sees or uses them. Unsynced offline items are kept: they
  /// are stored under their own account.
  static Future<void> clearLocal() async {
    final old = profile.value;
    for (final key in ['logoPath', 'signaturePath', 'qrPath']) {
      await deleteLocalFile(old[key]);
    }
    await _saveLocalProfile(const {});
    final preferences = await SharedPreferences.getInstance();
    for (final key in [
      _gstRegisteredKey,
      _defaultDueDayKey,
      _quoteValidDaysKey,
      _pricesIncludeGstKey,
      _defaultTermsKey,
      _quotationTermsKey,
      _invoiceTermsKey,
      // Never uploaded as the next account's profile.
      _profileUploadPendingKey,
    ]) {
      await preferences.remove(key);
    }
    isGstRegistered.value = false;
    defaultDueDay.value = 7;
    quoteValidDays.value = 6;
    pricesIncludeGst.value = false;
    defaultTerms.value = '';
    quotationTerms.value = DocumentDefaults.resolve('', isQuotation: true);
    invoiceTerms.value = DocumentDefaults.resolve('', isQuotation: false);
  }

  /// C10: saves just the PAN (asked before a new invoice).
  static Future<void> savePan(String pan) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      await Supabase.instance.client
          .from('business_profiles')
          .update({'pan': pan})
          .eq('user_id', user.id);
    }
    await _saveLocalProfile({...profile.value, 'pan': pan});
  }

  static Future<void> _saveLocalProfile(Map<String, String> value) async {
    profile.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _invoiceThemeCacheKey,
      InvoicePalette.resolve(value['invoiceTheme']).id,
    );
    await preferences.setString(_ownerNameKey, value['ownerName'] ?? '');
    await preferences.setString(_businessNameKey, value['name'] ?? '');
    await preferences.setString(_businessAddressKey, value['address'] ?? '');
    await _writeProtected(preferences, _businessGstinKey, value['gstin'] ?? '');
    await preferences.setString(_businessPhoneKey, value['phone'] ?? '');
    await preferences.setString(_businessWhatsappKey, value['whatsapp'] ?? '');
    await preferences.setString(_businessEmailKey, value['email'] ?? '');
    await _writeProtected(preferences, _bankNameKey, value['bankName'] ?? '');
    await _writeProtected(
      preferences,
      _bankBranchKey,
      value['bankBranch'] ?? '',
    );
    await _writeProtected(
      preferences,
      _bankAccountKey,
      value['bankAccount'] ?? '',
    );
    await _writeProtected(preferences, _bankIfscKey, value['ifsc'] ?? '');
    await preferences.setString(_logoPathKey, value['logoPath'] ?? '');
    await preferences.setString(
      _signaturePathKey,
      value['signaturePath'] ?? '',
    );
    await preferences.setString(_qrPathKey, value['qrPath'] ?? '');
    await _writeProtected(preferences, _upiIdKey, value['upiId'] ?? '');
    await _writeProtected(preferences, _panKey, value['pan'] ?? '');
    await preferences.setString(
      _gstRegistrationTypeKey,
      value['gstRegistrationType'] ?? 'Regular',
    );
    await preferences.setString(
      _businessStateKey,
      value['businessState'] ?? '',
    );
    for (final entry in _addressFieldKeys.entries) {
      await preferences.setString(entry.value, value[entry.key] ?? '');
    }
    await preferences.remove('business_place_of_supply');
    await preferences.remove('business_financial_year');
    await preferences.setString(
      _invoicePrefixKey,
      value['invoicePrefix'] ?? 'INV',
    );
    await preferences.setString(
      _quotationPrefixKey,
      value['quotationPrefix'] ?? 'QTN',
    );
  }
}

class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({super.key});

  @override
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  Future<void> _previewInvoiceTheme() async {
    final sample = InvoiceLineItem(gstApplies: _gstRegistered == true);
    sample.productController.text = 'Sample product';
    sample.quantityController.text = '2';
    sample.rateController.text = '500';
    sample.gstRateController.text = '18';
    final previewProfile = <String, String>{
      ...BusinessSettings.profile.value,
      'name': _nameController.text.trim(),
      ..._address.toProfile(),
      'phone': _phoneController.text.trim(),
      'email': _emailController.text.trim(),
      'gstin': _gstinController.text.trim(),
      'bankName': _bankNameController.text.trim(),
      'bankBranch': _branchController.text.trim(),
      'bankAccount': _accountController.text.trim(),
      'ifsc': _ifscController.text.trim(),
      'upiId': _upiController.text.trim(),
      'logoPath': _logoPath,
      'signaturePath': _signaturePath,
      'qrPath': _qrPath,
      'invoiceTheme': _invoiceTheme,
    };
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => InvoicePreviewPage(
            customerName: 'Sample Customer',
            customerPhone: '',
            customerEmail: '',
            placeOfSupply: _address.state ?? '',
            invoiceDate: DateTime.now(),
            dueDate: DateTime.now().add(const Duration(days: 7)),
            terms: _invoiceTermsController.text,
            items: [sample],
            invoiceNumber: 'SAMPLE/2026-27/01',
            balanceDue: sample.total.roundedToRupee().inRupees,
            gstDocument: _gstRegistered == true,
            previewProfile: previewProfile,
          ),
        ),
      );
    } finally {
      sample.dispose();
    }
  }

  final _formKey = GlobalKey<FormState>();
  late String _invoiceTheme;
  late final TextEditingController _quotationTermsController;
  late final TextEditingController _invoiceTermsController;
  late final TextEditingController _ownerController;
  late final TextEditingController _nameController;
  late final _AddressDraft _address;
  late final bool _addressNeedsCompleting;
  bool? _gstRegistered;
  late final TextEditingController _gstinController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _branchController;
  late final TextEditingController _accountController;
  late final TextEditingController _ifscController;
  late final TextEditingController _upiController;
  late final TextEditingController _panController;
  late final TextEditingController _invoicePrefixController;
  late final TextEditingController _quotationPrefixController;
  String _gstRegistrationType = 'Regular';
  bool _isLookingUpIfsc = false;
  String? _ifscLookupMessage;
  String? _lastLookedUpIfsc;
  String _logoPath = '';
  String _signaturePath = '';
  String _qrPath = '';
  // R9: the due days, quotation days and the GST choice wait for Save too.
  late final TextEditingController _dueDayController;
  late final TextEditingController _quoteDaysController;
  late bool _pricesInclusive;

  /// R9: true while something differs from what was last saved.
  final _dirty = ValueNotifier(false);
  String _savedSnapshot = '';

  List<TextEditingController> get _controllers => [
    _quotationTermsController,
    _invoiceTermsController,
    _ownerController,
    _nameController,
    _gstinController,
    _phoneController,
    _emailController,
    _bankNameController,
    _branchController,
    _accountController,
    _ifscController,
    _upiController,
    _panController,
    _invoicePrefixController,
    _quotationPrefixController,
    _dueDayController,
    _quoteDaysController,
    _address.line1,
    _address.line2,
    _address.landmark,
    _address.city,
    _address.pincode,
  ];

  /// Everything Save covers, as one string to compare.
  String _snapshot() => jsonEncode({
    for (final (i, controller) in _controllers.indexed) '$i': controller.text,
    ..._address.toProfile(),
    'theme': _invoiceTheme,
    'gst': _gstRegistered,
    'type': _gstRegistrationType,
    'logo': _logoPath,
    'signature': _signaturePath,
    'qr': _qrPath,
    'inclusive': _pricesInclusive,
  });

  void _checkDirty() {
    if (!mounted) return;
    _dirty.value = _snapshot() != _savedSnapshot;
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _checkDirty();
  }

  /// R9: asked before leaving with unsaved changes. True when the app may
  /// leave.
  Future<bool> _confirmLeave() async {
    _checkDirty();
    if (!_dirty.value || !mounted) return true;
    switch (await askUnsavedChanges(context)) {
      case UnsavedChoice.save:
        return _saveProfile();
      case UnsavedChoice.discard:
        _dirty.value = false;
        return true;
      case UnsavedChoice.keepEditing:
        return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _quotationTermsController = TextEditingController(
      text: BusinessSettings.quotationTerms.value,
    );
    _invoiceTermsController = TextEditingController(
      text: BusinessSettings.invoiceTerms.value,
    );
    final profile = BusinessSettings.profile.value;
    _invoiceTheme = InvoicePalette.resolve(profile['invoiceTheme']).id;
    _ownerController = TextEditingController(text: profile['ownerName']);
    _nameController = TextEditingController(text: profile['name']);
    _address = _AddressDraft.fromProfile(profile);
    _addressNeedsCompleting = _address.incomplete;
    _gstRegistered = BusinessSettings.isGstRegistered.value;
    _gstinController = TextEditingController(text: profile['gstin']);
    _phoneController = TextEditingController(
      text: _normaliseIndianMobile(profile['phone'] ?? ''),
    );
    _emailController = TextEditingController(text: profile['email']);
    _bankNameController = TextEditingController(text: profile['bankName']);
    _branchController = TextEditingController(text: profile['bankBranch']);
    _accountController = TextEditingController(text: profile['bankAccount']);
    _ifscController = TextEditingController(text: profile['ifsc']);
    _upiController = TextEditingController(text: profile['upiId']);
    // C10: a GST business's PAN is the one in its GSTIN.
    _panController = TextEditingController(
      text: panFromGstin(profile['gstin'] ?? '') ?? profile['pan'],
    );
    _invoicePrefixController = TextEditingController(
      text: profile['invoicePrefix'] ?? 'INV',
    );
    _quotationPrefixController = TextEditingController(
      text: profile['quotationPrefix'] ?? 'QTN',
    );
    _gstRegistrationType = profile['gstRegistrationType'] ?? 'Regular';
    _logoPath = profile['logoPath'] ?? '';
    _signaturePath = profile['signaturePath'] ?? '';
    _qrPath = profile['qrPath'] ?? '';
    _dueDayController = TextEditingController(
      text: '${BusinessSettings.defaultDueDay.value ?? 7}',
    );
    _quoteDaysController = TextEditingController(
      text: '${BusinessSettings.quoteValidDays.value}',
    );
    _pricesInclusive = BusinessSettings.pricesIncludeGst.value;
    _savedSnapshot = _snapshot();
    for (final controller in _controllers) {
      controller.addListener(_checkDirty);
    }
    UnsavedChanges.register(_confirmLeave);
  }

  @override
  void dispose() {
    UnsavedChanges.unregister(_confirmLeave);
    _dirty.dispose();
    _dueDayController.dispose();
    _quoteDaysController.dispose();
    _quotationTermsController.dispose();
    _invoiceTermsController.dispose();
    _ownerController.dispose();
    _nameController.dispose();
    _address.dispose();
    _gstinController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _bankNameController.dispose();
    _branchController.dispose();
    _accountController.dispose();
    _ifscController.dispose();
    _upiController.dispose();
    _panController.dispose();
    _invoicePrefixController.dispose();
    _quotationPrefixController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(String type) async {
    final path = await _pickAndEditImage(
      context,
      label: type == 'qr' ? 'payment QR' : type,
    );
    if (path == null || !mounted) return;
    setState(() {
      if (type == 'logo') _logoPath = path;
      if (type == 'signature') _signaturePath = path;
      if (type == 'qr') _qrPath = path;
    });
  }

  Future<void> _editImage(String type) async {
    final current = switch (type) {
      'logo' => _logoPath,
      'signature' => _signaturePath,
      _ => _qrPath,
    };
    final bytes = await readLocalFile(current);
    if (bytes == null || !mounted) return;
    final path = await editBusinessImage(
      context,
      bytes: bytes,
      kind: _imageKindFor(type),
      businessName: BusinessSettings.profile.value['name'] ?? '',
    );
    if (path == null || !mounted) return;
    setState(() {
      if (type == 'logo') _logoPath = path;
      if (type == 'signature') _signaturePath = path;
      if (type == 'qr') _qrPath = path;
    });
  }

  void _removeImage(String type) => setState(() {
    if (type == 'logo') _logoPath = '';
    if (type == 'signature') _signaturePath = '';
    if (type == 'qr') _qrPath = '';
  });

  Widget _brandingTiles() => Row(
    children: [
      for (final (type, label) in const [
        ('logo', 'Logo'),
        ('signature', 'Signature'),
        ('qr', 'Payment QR'),
      ]) ...[
        if (type != 'logo') const SizedBox(width: 10),
        Expanded(
          child: BusinessImageTile(
            label: label,
            path: switch (type) {
              'logo' => _logoPath,
              'signature' => _signaturePath,
              _ => _qrPath,
            },
            onUpload: () => _pickImage(type),
            onEdit: () => _editImage(type),
            onDraw: type == 'signature' ? _drawSignature : null,
            onRemove: () => _removeImage(type),
          ),
        ),
      ],
    ],
  );

  Future<void> _drawSignature() async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => const SignaturePadDialog(),
    );
    if (path != null && mounted) setState(() => _signaturePath = path);
  }

  /// Part G: the switch is saved; show the GST fields it filled in.
  void _afterGstSwitch() {
    final profile = BusinessSettings.profile.value;
    setState(() {
      _gstRegistered = BusinessSettings.isGstRegistered.value;
      _gstinController.text = profile['gstin'] ?? '';
      _gstRegistrationType = profile['gstRegistrationType'] ?? 'Regular';
      _panController.text =
          panFromGstin(profile['gstin'] ?? '') ?? _panController.text;
    });
  }

  /// True when it saved, so the button can show its check.
  Future<bool> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the fields marked in red.')),
      );
      return false;
    }
    final registered = _gstRegistered == true;
    if (registered) {
      _panController.text =
          panFromGstin(_gstinController.text) ?? _panController.text;
    }
    // C10: one PAN = one account. Asked before anything is saved.
    final pan = _panController.text.trim().toUpperCase();
    if (pan != (BusinessSettings.profile.value['pan'] ?? '') &&
        !await panAvailable(pan)) {
      if (mounted) await showPanTaken(context);
      return false;
    }
    if (!mounted) return false;
    await BusinessSettings.setGstRegistered(registered);
    final phone = _normaliseIndianMobile(_phoneController.text);
    _phoneController.value = TextEditingValue(
      text: phone,
      selection: TextSelection.collapsed(offset: phone.length),
    );
    final before = Map<String, String>.from(BusinessSettings.profile.value);
    final after = <String, String>{
      'ownerName': _ownerController.text.trim(),
      'name': _nameController.text.trim(),
      ..._address.toProfile(),
      'gstin': registered ? _gstinController.text.trim().toUpperCase() : '',
      'phone': phone,
      'email': _emailController.text.trim(),
      'bankName': _bankNameController.text.trim(),
      'bankBranch': _branchController.text.trim(),
      'bankAccount': _accountController.text.trim(),
      'ifsc': _ifscController.text.trim(),
      'logoPath': _logoPath,
      'signaturePath': _signaturePath,
      'qrPath': _qrPath,
      'upiId': _upiController.text.trim().toLowerCase(),
      'pan': _panController.text.trim().toUpperCase(),
      'gstRegistrationType': _gstRegistrationType,
      'invoicePrefix': _invoicePrefixController.text.trim().toUpperCase(),
      'quotationPrefix': _quotationPrefixController.text.trim().toUpperCase(),
      'invoiceTheme': _invoiceTheme,
    };
    if (!mounted) return false;
    final messenger = ScaffoldMessenger.of(context);
    // R9: the days, the GST choice and the terms are saved with the rest.
    await BusinessSettings.setDefaultDueDay(
      int.parse(_dueDayController.text.trim()),
    );
    await BusinessSettings.setQuoteValidDays(
      int.parse(_quoteDaysController.text.trim()),
    );
    await BusinessSettings.setDocumentTerms(
      quotation: _quotationTermsController.text.trim(),
      invoice: _invoiceTermsController.text.trim(),
    );
    if (_pricesInclusive != BusinessSettings.pricesIncludeGst.value) {
      await BusinessSettings.setPricesIncludeGst(_pricesInclusive);
    }
    final bool offline;
    try {
      offline = await BusinessSettings.saveProfileOrKeep(after);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(profileSaveError(error))));
      return false;
    }
    if (!mounted) return true;
    _savedSnapshot = _snapshot();
    _checkDirty();
    final note = profileChangeShowsOnOldInvoices(before, after)
        ? ' ${oldInvoicesNote(gst: registered)}'
        : '';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          offline ? profileSavedOfflineMessage : 'Settings saved.$note',
        ),
        duration: Duration(seconds: note.isEmpty && !offline ? 4 : 8),
      ),
    );
    return true;
  }

  Future<void> _lookupIfsc(String value) async {
    final ifsc = value.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
      if (mounted) setState(() => _ifscLookupMessage = null);
      return;
    }
    if (_isLookingUpIfsc || _lastLookedUpIfsc == ifsc) return;
    _lastLookedUpIfsc = ifsc;
    setState(() {
      _isLookingUpIfsc = true;
      _ifscLookupMessage = null;
    });
    try {
      final response = await http.get(
        Uri.parse('https://ifsc.razorpay.com/$ifsc'),
      );
      if (response.statusCode == 404) {
        if (mounted) {
          setState(
            () =>
                _ifscLookupMessage = 'No bank branch was found for this IFSC.',
          );
        }
        return;
      }
      if (response.statusCode != 200) {
        if (mounted) {
          setState(
            () => _ifscLookupMessage = 'Unable to verify the IFSC right now.',
          );
        }
        return;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _bankNameController.text = data['BANK']?.toString() ?? '';
        _branchController.text = data['BRANCH']?.toString() ?? '';
        _ifscLookupMessage = 'Bank and branch filled from IFSC.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _ifscLookupMessage =
              'Unable to verify the IFSC right now. Check your connection.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLookingUpIfsc = false);
    }
  }

  /// R9: Save at the top right; enabled only when something changed.
  Widget _topSave() => ValueListenableBuilder<bool>(
    valueListenable: _dirty,
    builder: (context, dirty, _) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilledButton(
        key: const ValueKey('settings-save-top'),
        onPressed: dirty ? _saveProfile : null,
        child: const Text('Save'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _dirty,
      builder: (context, dirty, page) {
        // As a tab of the app frame (web), the frame asks through
        // UnsavedChanges; only a Settings page of its own pops itself.
        if (ModalRoute.of(context)?.isFirst ?? true) return page!;
        return PopScope(
          canPop: !dirty,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final navigator = Navigator.of(context);
            if (await _confirmLeave() && mounted) navigator.pop();
          },
          child: page!,
        );
      },
      child: _settingsPage(context),
    );
  }

  Widget _settingsPage(BuildContext context) {
    return Scaffold(
      appBar: _simplekAppBar(context, 'Settings', actions: [_topSave()]),
      body: ValueListenableBuilder<bool>(
        valueListenable: BusinessSettings.isGstRegistered,
        builder: (context, isGstRegistered, _) {
          return Form(
            key: _formKey,
            child: FormWidth(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SectionLabel('Invoice colour'),
                  // R9: 3 per row on phones (5 on wide screens), all the
                  // same height.
                  InvoiceColourGrid(
                    selectedId: _invoiceTheme,
                    onSelected: (id) => setState(() => _invoiceTheme = id),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${InvoicePalette.resolve(_invoiceTheme).label}. Save to use it on your invoices.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('settings-preview-sample'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _previewInvoiceTheme,
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Preview a sample invoice'),
                  ),
                  const SizedBox(height: 24),
                  SectionLabel('Business details'),
                  const SizedBox(height: 12),
                  _labeledText(
                    _ownerController,
                    'Owner name',
                    required: true,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    validator: (value) =>
                        value.trim().isEmpty ? 'Enter the owner name' : null,
                  ),
                  const SizedBox(height: 14),
                  _labeledText(
                    _nameController,
                    'Business name',
                    required: true,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    validator: (value) => value.trim().length < 2
                        ? 'Enter the business name'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  _labeledText(
                    _phoneController,
                    'Phone',
                    optional: true,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    inputFormatters: [_IndianMobileFormatter()],
                    validator: _mobileError,
                  ),
                  const SizedBox(height: 14),
                  _labeledText(
                    _emailController,
                    'Email',
                    optional: true,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    maxLength: 254,
                    validator: (value) {
                      final email = value.trim();
                      if (email.isEmpty) return null;
                      return RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(email)
                          ? null
                          : 'Enter a valid email address';
                    },
                  ),
                  const SizedBox(height: 20),
                  SectionLabel('Tax and numbering'),
                  const SizedBox(height: 12),
                  // Part G: a plain business switches to GST through its own
                  // steps; turning GST off is done by support, or by the owner before
                  // the first invoice (14 Dec 2026).
                  if (_gstRegistered == true)
                    GstRegisteredNote(onTurnedOff: _afterGstSwitch)
                  else
                    GstSwitchCard(onSwitched: _afterGstSwitch),
                  if (_gstRegistered == true) ...[
                    const SizedBox(height: 14),
                    _labeledText(
                      _gstinController,
                      'GSTIN',
                      required: true,
                      hint: '15 characters, e.g. 29ABCDE1234F1Z5',
                      inputFormatters: upperCaseCodeFormatters(15),
                      helper: _gstinState(_gstinController.text) == null
                          ? null
                          : 'State: ${_gstinState(_gstinController.text)}',
                      onChanged: (value) => setState(
                        () => _panController.text = panFromGstin(value) ?? '',
                      ),
                      validator: (value) => gstinError(value, required: true),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'GST registration type',
                      required: true,
                      child: DropdownButtonFormField<String>(
                        initialValue: _gstRegistrationType,
                        isExpanded: true,
                        items:
                            const [
                                  'Regular',
                                  'Composition',
                                  'Casual',
                                  'Non-resident',
                                ]
                                .map(
                                  (value) => DropdownMenuItem(
                                    value: value,
                                    child: Text(value),
                                  ),
                                )
                                .toList(),
                        onChanged: (value) =>
                            setState(() => _gstRegistrationType = value!),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _panField(_panController, gst: _gstRegistered == true),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _labeledText(
                          _invoicePrefixController,
                          'Invoice prefix',
                          required: true,
                          inputFormatters: upperCaseCodeFormatters(20),
                          validator: (value) => _prefixValidator(value),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _labeledText(
                          _quotationPrefixController,
                          'Quotation prefix',
                          required: true,
                          inputFormatters: upperCaseCodeFormatters(20),
                          validator: (value) => _prefixValidator(value),
                        ),
                      ),
                    ],
                  ),
                  _PrefixLengthWarning([
                    _invoicePrefixController,
                    _quotationPrefixController,
                  ]),
                  // Part O2: the main series and each phone's own series.
                  const SizedBox(height: 12),
                  const DeviceSeriesCard(),
                  const SizedBox(height: 20),
                  SectionLabel('Business address'),
                  const SizedBox(height: 8),
                  if (_addressNeedsCompleting)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: NoticeBox(
                        message:
                            'Choose your district and PIN code to complete your address.',
                      ),
                    ),
                  _BusinessAddressFields(
                    draft: _address,
                    lockedState: _gstRegistered == true
                        ? _gstinState(_gstinController.text)
                        : null,
                    onChanged: _checkDirty,
                  ),
                  const SizedBox(height: 20),
                  SectionLabel('Invoice branding'),
                  const SizedBox(height: 8),
                  _brandingTiles(),
                  const SizedBox(height: 6),
                  Text(
                    'Tap a tile to upload, crop, draw or remove.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    _upiController,
                    'UPI ID',
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) => setState(() {}),
                    validator: (value) =>
                        value.trim().isEmpty || _isValidUpiId(value)
                        ? null
                        : 'Enter a valid UPI ID',
                  ),
                  if (_isValidUpiId(_upiController.text)) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Column(
                        children: [
                          QrImageView(
                            backgroundColor: Colors.white,
                            data: _upiPaymentUri(
                              _upiController.text,
                              _nameController.text,
                            ),
                            size: 170,
                          ),
                          const Text('Automatically generated UPI payment QR'),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SectionLabel('Bank details'),
                  const SizedBox(height: 12),
                  _profileField(
                    _ifscController,
                    'IFSC code',
                    inputFormatters: upperCaseCodeFormatters(11),
                    onChanged: _lookupIfsc,
                    validator: (value) {
                      final ifsc = value.trim().toUpperCase();
                      return ifsc.isEmpty ||
                              RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)
                          ? null
                          : 'Enter a valid IFSC code';
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Enter the IFSC Code to prefill bank and branch details',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_isLookingUpIfsc || _ifscLookupMessage != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (_isLookingUpIfsc)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        if (_isLookingUpIfsc) const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _isLookingUpIfsc
                                ? 'Looking up bank and branch...'
                                : _ifscLookupMessage!,
                            style: TextStyle(
                              color:
                                  _ifscLookupMessage?.startsWith('Bank and') ==
                                      true
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.onSecondaryContainer
                                  : Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  _profileField(
                    _bankNameController,
                    'Bank name',
                    validator: (value) =>
                        value.trim().isEmpty || value.trim().length >= 2
                        ? null
                        : 'Enter a valid bank name',
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    _branchController,
                    'Branch',
                    validator: (value) =>
                        value.trim().isEmpty || value.trim().length >= 2
                        ? null
                        : 'Enter a valid branch name',
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    _accountController,
                    'Account number',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (value) {
                      final account = value.trim();
                      return account.isEmpty ||
                              RegExp(r'^[0-9]{9,18}$').hasMatch(account)
                          ? null
                          : 'Use 9 to 18 digits';
                    },
                  ),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Builder(
                        builder: (context) => LabeledField(
                          label: 'Invoices due after (days)',
                          child: TextFormField(
                            key: const ValueKey('settings-due-days'),
                            controller: _dueDayController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              helperText:
                                  'Prefilled with 7 days. Each invoice can change it.',
                              suffixText: 'days',
                            ),
                            validator: (value) {
                              final days = int.tryParse(value ?? '');
                              return days != null && days >= 0 && days <= 365
                                  ? null
                                  : 'Enter 0 to 365 days';
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Builder(
                        builder: (context) => LabeledField(
                          label: 'Quotations valid for (days)',
                          child: TextFormField(
                            key: const ValueKey('quote-valid-days'),
                            controller: _quoteDaysController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              helperText:
                                  'Prefilled with 6 days. Each quotation can change it.',
                              suffixText: 'days',
                            ),
                            validator: (value) {
                              final days = int.tryParse(value ?? '');
                              return days != null && days >= 1 && days <= 365
                                  ? null
                                  : 'Enter 1 to 365 days';
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Owner's request of 14 Dec 2026: prices with or without GST.
                  ValueListenableBuilder<bool>(
                    valueListenable: BusinessSettings.isGstRegistered,
                    builder: (context, registered, _) => !registered
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Builder(
                                  builder: (context) => LabeledField(
                                    label: 'Prices you enter',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SegmentedButton<bool>(
                                          key: const ValueKey(
                                            'settings-prices-include-gst',
                                          ),
                                          segments: const [
                                            ButtonSegment(
                                              value: false,
                                              label: Text('Exclusive of GST'),
                                            ),
                                            ButtonSegment(
                                              value: true,
                                              label: Text('Inclusive of GST'),
                                            ),
                                          ],
                                          selected: {_pricesInclusive},
                                          showSelectedIcon: false,
                                          onSelectionChanged: (choice) =>
                                              setState(
                                                () => _pricesInclusive =
                                                    choice.first,
                                              ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _pricesInclusive
                                              ? 'New items and invoice lines start with the price including GST: '
                                                    '₹3,000 at 18% is ₹2,542.37 + ₹457.63 GST. Each item and line can change it.'
                                              : 'New items and invoice lines start with GST added on top: '
                                                    '₹3,000 at 18% becomes ₹3,540. Each item and line can change it.',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Default quotation and invoice terms',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          LabeledField(
                            label: 'Quotation terms',
                            optional: true,
                            child: TextField(
                              controller: _quotationTermsController,
                              minLines: 3,
                              maxLines: 6,
                              decoration: const InputDecoration(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          LabeledField(
                            label: 'Invoice terms',
                            optional: true,
                            child: TextField(
                              controller: _invoiceTermsController,
                              minLines: 3,
                              maxLines: 6,
                              decoration: const InputDecoration(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // R9: a full-width Save under everything it covers; the
                  // preferences below apply at once.
                  ValueListenableBuilder<bool>(
                    valueListenable: _dirty,
                    builder: (context, dirty, _) => SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ProgressButton(
                        key: const ValueKey('settings-save-bottom'),
                        onPressed: dirty ? _saveProfile : null,
                        icon: Icons.save_outlined,
                        label: 'Save',
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const SectionLabel('App preferences'),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.palette_outlined,
                              size: 20,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Theme',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<ThemeMode>(
                          valueListenable: BusinessSettings.themeMode,
                          builder: (context, mode, _) => ThemeModeToggle(
                            mode: mode,
                            onChanged: BusinessSettings.setThemeMode,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'These apply to this device at once.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            AppliedTick(
                              listenable: Listenable.merge([
                                BusinessSettings.themeMode,
                                AppLock.enabled,
                                AppLock.lockAfterMinutes,
                              ]),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const AppLockSetting(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('Login'),
                  RowGroup(
                    children: [
                      ListRowTile(
                        leading: const IconTile(
                          Icons.lock_reset_outlined,
                          tone: TileTone.sky,
                          size: 40,
                        ),
                        title: 'Change password',
                        subtitle: 'The password you log in with',
                        showChevron: true,
                        onTap: () => _openPage(
                          context,
                          Builder(
                            builder: (page) => ForcedPasswordPage(
                              reason: NewPasswordReason.change,
                              onDone: () async => Navigator.of(page).pop(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('Tally'),
                  RowGroup(
                    children: [
                      ListRowTile(
                        leading: const IconTile(
                          Icons.account_balance_outlined,
                          tone: TileTone.sky,
                          size: 40,
                        ),
                        title: 'Tally settings',
                        subtitle:
                            'Company and ledger names used in the Tally file',
                        showChevron: true,
                        onTap: () =>
                            _openPage(context, const TallySettingsPage()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('Your plan'),
                  const PlanCard(),
                  const SizedBox(height: 24),
                  const SectionLabel('Your data and privacy'),
                  RowGroup(
                    children: [
                      ListRowTile(
                        leading: const IconTile(
                          Icons.privacy_tip_outlined,
                          tone: TileTone.sky,
                          size: 40,
                        ),
                        title: 'Your data and privacy',
                        subtitle:
                            'Download, correct or delete your data; nominee; concerns',
                        showChevron: true,
                        onTap: () =>
                            _openPage(context, const PrivacySettingsPage()),
                      ),
                    ],
                  ),
                  const PrivacyLinks(),
                  const SizedBox(height: 16),
                  const VersionLine(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _profileField(
    TextEditingController controller,
    String label, {
    int lines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
    String? Function(String value)? validator,
  }) => LabeledField(
    label: label,
    child: TextFormField(
      controller: controller,
      minLines: lines,
      maxLines: lines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      validator: validator == null ? null : (value) => validator(value ?? ''),
      decoration: const InputDecoration(),
    ),
  );
}

class AddProductPage extends StatefulWidget {
  const AddProductPage({
    super.key,
    this.product,
    this.initialName,
    this.returnRecord = false,
  });
  final bool returnRecord;

  final Map<String, dynamic>? product;
  final String? initialName;

  @override
  State<AddProductPage> createState() => _AddProductPageState();
}

class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key, this.initialInvoiceId});

  /// Pre-selects this invoice, e.g. from the Invoice view.
  final String? initialInvoiceId;

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();

  /// The invoice being paid, and how many invoices still have a balance
  /// (counted on the server, CR-25B B2).
  Map<String, dynamic>? _selected;
  int _unpaidCount = 0;
  String? _invoiceId;
  String _method = 'upi';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final syncedPayments = await OfflineStore.flushPayments();
      if (mounted) {
        unawaited(
          _showSyncRejections(
            context,
            'payments',
            (item) =>
                'Payment of ₹${item['p_amount']}'
                '${item['_label'] == null ? '' : ' on invoice ${item['_label']}'}',
          ),
        );
      }
      final client = Supabase.instance.client;
      final wanted = _invoiceId ?? widget.initialInvoiceId;
      final results = await Future.wait<Object?>([
        client
            .from('invoices')
            .select('id')
            .gt('balance_amount', 0)
            .neq('status', 'cancelled')
            .count(CountOption.exact),
        if (wanted != null)
          client
              .from('invoices')
              .select(_PaymentsPageState.invoiceColumns)
              .eq('id', wanted)
              .gt('balance_amount', 0)
              .maybeSingle(),
      ]);
      if (mounted) {
        setState(() {
          _unpaidCount = (results[0] as PostgrestResponse).count;
          final invoice = results.length > 1 ? results[1] : null;
          _selected = invoice == null
              ? null
              : Map<String, dynamic>.from(invoice as Map);
          _invoiceId = _selected?['id']?.toString();
        });
        if (syncedPayments > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$syncedPayments offline payment(s) synced'),
            ),
          );
        }
      }
    } catch (e) {
      // Part O4: offline, the unpaid invoices on the phone.
      final copy = OfflineSync.localFor(e);
      if (copy != null && mounted) {
        final unpaid = localInvoiceList(
          copy.rows('invoices'),
          filter: 'Unpaid',
        );
        final wanted = _invoiceId ?? widget.initialInvoiceId;
        setState(() {
          _unpaidCount = unpaid.length;
          _selected = unpaid.where((i) => i['id'] == wanted).firstOrNull;
          _invoiceId = _selected?['id']?.toString();
        });
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to load invoices: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _invoiceId == null) return;
    setState(() => _saving = true);
    // The same request id is used for the online attempt and any offline retry,
    // so a payment whose response was lost cannot be recorded twice.
    final params = <String, dynamic>{
      'p_invoice_id': _invoiceId,
      'p_amount': Paise.parse(_amountController.text).inRupees,
      'p_payment_method': _method,
      'p_payment_date': _paymentDate.toIso8601String().substring(0, 10),
      'p_client_request_id': const Uuid().v4(),
    };
    try {
      var onPhone = false;
      try {
        _queueIfWaiting('${params['p_invoice_id']}');
        await Supabase.instance.client.rpc(
          'record_invoice_payment',
          params: params,
        );
      } catch (error) {
        // Part O4: offline, recorded on the phone and uploaded later.
        onPhone =
            _keepOnPhone(error) && await OfflineWrites.recordPayment(params);
        if (!onPhone) rethrow;
      }
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      // C1: every list, the invoice and Home show the new status and dues.
      invoiceChanges.value++;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            [
              paymentRecordedMessage(
                Paise.parse(params['p_amount']),
                _selectedInvoice?['invoice_number']?.toString() ?? '',
              ),
              if (onPhone) savedOnPhoneMessage,
            ].join(' '),
          ),
        ),
      );
      // Back to the screen the user came from; the message stays there.
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop(true);
        return;
      }
      // Opened as the Payments tab: ready for the next payment.
      _amountController.clear();
      setState(() {
        _selected = null;
        _invoiceId = null;
      });
      await _load();
    } catch (e) {
      if (_isOfflineError(e)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(_NotSavedOffline.message)),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Payment was not recorded: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  DateTime _paymentDate = DateTime.now();

  static const methods = <(String, String, IconData)>[
    ('upi', 'UPI', Icons.qr_code_2),
    ('cash', 'Cash', Icons.currency_rupee),
    ('bank_transfer', 'Bank transfer', Icons.account_balance_outlined),
    ('card', 'Card', Icons.credit_card),
    ('cheque', 'Cheque', Icons.edit_note),
  ];

  static const invoiceColumns =
      'id, invoice_number, customer_name, invoice_date, balance_amount';

  Map<String, dynamic>? get _selectedInvoice => _selected;

  Paise get _balance => Paise.parse(_selectedInvoice?['balance_amount']);

  void _setAmount(Paise value) {
    final text = value.inRupees.toStringAsFixed(2);
    setState(
      () => _amountController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  Future<void> _pickPaymentDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (chosen != null && mounted) setState(() => _paymentDate = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final invoice = _selectedInvoice;
    final amount = Paise.parse(_amountController.text);
    final left = _balance - amount;
    final after = left.isNegative ? Paise.zero : left;
    return Scaffold(
      body: SafeArea(
        child: FormWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _PageHeader(title: 'Record payment'),
              Expanded(
                child: _loading
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: const [SkeletonRows(count: 3)],
                      )
                    : Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          children: [
                            if (_unpaidCount == 0 && _selected == null)
                              const EmptyState(
                                icon: Icons.check_circle_outline,
                                message:
                                    'Every invoice is paid. Nothing to record.',
                              )
                            else ...[
                              // Navy card for the chosen invoice; tap to change.
                              Pressable(
                                onTap: () => _chooseInvoice(context),
                                color: dark
                                    ? SimplekColors.navyDeep
                                    : SimplekColors.navy,
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: SimplekColors.navy2,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.receipt_long,
                                          color: SimplekColors.sky,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              invoice == null
                                                  ? 'Choose an invoice'
                                                  : '${invoice['invoice_number']}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: inter(
                                                16,
                                                FontWeight.w700,
                                                Colors.white,
                                              ),
                                            ),
                                            Text(
                                              invoice == null
                                                  ? '$_unpaidCount unpaid invoice${_unpaidCount == 1 ? '' : 's'}'
                                                  : '${invoice['customer_name']} · ${screenDate(parseStoredDate(invoice['invoice_date']))}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: inter(
                                                13,
                                                FontWeight.w500,
                                                SimplekColors.sky,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (invoice != null)
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              'Balance due',
                                              style: inter(
                                                12,
                                                FontWeight.w500,
                                                const Color(0xCCFFFFFF),
                                              ),
                                            ),
                                            Text(
                                              rupees(_balance.inRupees),
                                              style: inter(
                                                15,
                                                FontWeight.w700,
                                                Colors.white,
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                        const Icon(
                                          Icons.expand_more,
                                          color: Colors.white,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              FormField<String>(
                                key: ValueKey(_invoiceId),
                                initialValue: _invoiceId,
                                validator: (_) => _invoiceId == null
                                    ? 'Choose the invoice this payment is for'
                                    : null,
                                builder: (field) => field.hasError
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          field.errorText!,
                                          style: TextStyle(
                                            color: theme.colorScheme.error,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              const SizedBox(height: 16),
                              const FieldLabel(
                                'Amount received',
                                required: true,
                              ),
                              TextFormField(
                                controller: _amountController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                style: inter(
                                  30,
                                  FontWeight.w700,
                                  theme.colorScheme.onSurface,
                                ),
                                decoration: InputDecoration(
                                  prefixText: '₹ ',
                                  prefixStyle: inter(
                                    24,
                                    FontWeight.w600,
                                    theme.colorScheme.onSurfaceVariant,
                                  ),
                                  hintText: '0.00',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 16,
                                  ),
                                ),
                                validator: (value) {
                                  final paid = Paise.parse(value);
                                  if (paid <= Paise.zero) {
                                    return 'Enter the amount received';
                                  }
                                  return null;
                                },
                              ),
                              if (invoice != null) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    ActionChip(
                                      label: const Text('Full amount'),
                                      onPressed: () => _setAmount(_balance),
                                    ),
                                    ActionChip(
                                      label: const Text('Half'),
                                      // Half, rounded half-up to the paisa.
                                      onPressed: () =>
                                          _setAmount(_balance.half),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 16),
                              const FieldLabel('Paid by', required: true),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final width = (constraints.maxWidth - 16) / 3;
                                  return Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final method in methods)
                                        SizedBox(
                                          width: width,
                                          child: _MethodTile(
                                            icon: method.$3,
                                            label: method.$2,
                                            selected: _method == method.$1,
                                            onTap: () => setState(
                                              () => _method = method.$1,
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 16),
                              const FieldLabel('Payment date', required: true),
                              Pressable(
                                onTap: _pickPaymentDate,
                                borderRadius: BorderRadius.circular(12),
                                color: theme.inputDecorationTheme.fillColor,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    suffixIcon: Icon(Icons.expand_more),
                                  ),
                                  child: Text(
                                    screenDate(_paymentDate),
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                ),
                              ),
                              if (invoice != null) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? SimplekColors.navyDeep
                                        : SimplekColors.skyTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Balance after this payment',
                                          style: inter(
                                            14,
                                            FontWeight.w600,
                                            dark
                                                ? SimplekColors.sky
                                                : SimplekColors.skyText,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        rupees(after.inRupees),
                                        style: inter(
                                          15,
                                          FontWeight.w700,
                                          theme.colorScheme.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (amount > _balance)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      'This is more than the balance due.',
                                      style: TextStyle(
                                        color: theme.colorScheme.error,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _unpaidCount == 0 && _selected == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: FormWidth(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: SimplekColors.navy,
                              ),
                            )
                          : const Icon(Icons.check),
                      label: Text(_saving ? 'Saving…' : 'Record payment'),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Future<void> _chooseInvoice(BuildContext context) async {
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => SizedBox(
        height: MediaQuery.sizeOf(sheet).height * 0.8,
        child: const _UnpaidInvoicePicker(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        _selected = chosen;
        _invoiceId = chosen['id']?.toString();
      });
    }
  }
}

/// The invoices with a balance, searched and loaded 25 at a time from the
/// server, for Record payment.
class _UnpaidInvoicePicker extends StatefulWidget {
  const _UnpaidInvoicePicker();

  @override
  State<_UnpaidInvoicePicker> createState() => _UnpaidInvoicePickerState();
}

class _UnpaidInvoicePickerState extends State<_UnpaidInvoicePicker> {
  late final PagedRows _rows = PagedRows(_fetch)..appending = true;
  final _search = TextEditingController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _rows.addListener(_changed);
    _rows.restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rows
      ..removeListener(_changed)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<PageResult> _fetch(int from, int to) {
    var query = Supabase.instance.client
        .from('invoices')
        .select(_PaymentsPageState.invoiceColumns)
        .gt('balance_amount', 0)
        .neq('status', 'cancelled')
        .not('invoice_number', 'is', null); // C14: not a draft without one
    final term = _searchTerm(_search.text);
    if (term.isNotEmpty) {
      query = query.or(_ilikeAny(['invoice_number', 'customer_name'], term));
    }
    return _pageOf(
      query
          .order('invoice_date', ascending: false)
          .order('invoice_number', ascending: false),
      from,
      to,
    ).catchError((Object error) {
      // Part O4: offline, the unpaid invoices on the phone.
      final copy = OfflineSync.localFor(error);
      if (copy == null) throw error;
      final rows = [
        for (final row in localInvoiceList(
          copy.rows('invoices'),
          filter: 'Unpaid',
          term: term,
        ))
          if (row['invoice_number'] != null) row,
      ];
      return PageResult(
        rows.skip(from).take(to - from + 1).toList(),
        rows.length,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _rows.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            'Choose an invoice',
            style: theme.textTheme.headlineSmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: _ListSearch(
            controller: _search,
            hint: 'Search invoice number or customer',
            onChanged: (_) {
              _timer?.cancel();
              _timer = Timer(const Duration(milliseconds: 350), _rows.restart);
            },
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.extentAfter < 400) _rows.loadMore();
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (_rows.error != null && list.isEmpty)
                  _loadError(
                    _connectionMessage(
                      _rows.error!,
                      fallback: 'Unable to load invoices.',
                    ),
                    _rows.refresh,
                  )
                else if (_rows.loading && list.isEmpty)
                  const SkeletonRows()
                else if (list.isEmpty)
                  EmptyState(
                    icon: Icons.search_off,
                    message: _search.text.trim().isEmpty
                        ? 'Every invoice is paid. Nothing to record.'
                        : 'No unpaid invoices match this search.',
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${_rows.total} unpaid · '
                      '${pageOfLabel(_rows.pagesShown, _rows.pageCount)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  RowGroup(
                    children: [
                      for (final invoice in list)
                        ListRowTile(
                          title: invoice['customer_name']?.toString() ?? '',
                          subtitle:
                              '${invoice['invoice_number']} · ${screenDate(parseStoredDate(invoice['invoice_date']))}',
                          trailingTop: Text(
                            rupees(
                              Paise.parse(invoice['balance_amount']).inRupees,
                            ),
                            style: inter(
                              14.5,
                              FontWeight.w700,
                              theme.colorScheme.onSurface,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(invoice),
                        ),
                    ],
                  ),
                  if (_rows.hasMore)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One payment-method tile; the chosen one is orange-tinted.
class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        color: selected
            ? (theme.brightness == Brightness.dark
                  ? SimplekColors.navyDeep
                  : SimplekColors.orangeTint)
            : theme.colorScheme.surface,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? SimplekColors.orange
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 22,
                color: selected
                    ? SimplekColors.orangeText
                    : theme.colorScheme.onSurface,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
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
    );
  }
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  bool _loading = true;
  String? _error;
  bool _exporting = false;
  DatePeriod _period = DatePeriod.all;
  int _request = 0;

  // Worked out on the server over every counted invoice (CR-25B B2).
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _customers = const [];
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _issues = const [];

  /// Part O2: GSTR-1 "documents issued", one line per series.
  List<Map<String, dynamic>> _documents = const [];

  // The first invoices of each GSTR-1 table and the newest ten; the export
  // has all of them.
  List<Map<String, dynamic>> _b2b = const [];
  List<Map<String, dynamic>> _b2c = const [];
  List<Map<String, dynamic>> _recent = const [];
  bool _allCustomers = false;
  bool _allItems = false;

  static const _preview = 20;
  static const _shownByDefault = 10;

  @override
  void initState() {
    super.initState();
    final params = UrlState.read();
    if (params['tab'] == 'reports') _period = DatePeriod.fromUrl(params);
    invoiceChanges.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_load);
    super.dispose();
  }

  /// GST reports and tax columns only for a GST-registered business
  /// (CR-25 change 6).
  bool get _gst => BusinessSettings.isGstRegistered.value;
  String get _exportName => _gst ? 'gstr1' : 'sales';

  Map<String, dynamic> get _range => {
    'p_from': _period.fromDb,
    'p_to': _period.toDb,
  };

  /// The invoices every report counts: not drafts, not cancelled (deleted
  /// ones are never returned), within the dates.
  PostgrestFilterBuilder<PostgrestList> _counted(String columns) {
    var query = Supabase.instance.client
        .from('invoices')
        .select(columns)
        .neq('status', 'draft')
        .neq('status', 'cancelled');
    if (_period.fromDb != null) {
      query = query
          .gte('invoice_date', _period.fromDb!)
          .lte('invoice_date', _period.toDb!);
    }
    return query;
  }

  static const _listColumns =
      'id, invoice_number, customer_name, customer_gstin, invoice_date, status, total_amount';

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      List<Map<String, dynamic>> rows(Object? value) =>
          List<Map<String, dynamic>>.from(value as List);
      final results = await Future.wait<Object?>([
        client.rpc('report_summary', params: _range),
        client.rpc('report_customers', params: _range),
        client.rpc('report_items', params: _range),
        _counted(_listColumns)
            .order('invoice_date', ascending: false)
            .order('invoice_number', ascending: false)
            .limit(10),
        if (_gst) ...[
          client.rpc('report_gstr1_issues', params: _range),
          _counted(_listColumns)
              .eq('is_tax_invoice', true)
              .neq('customer_gstin', '')
              .order('invoice_date', ascending: false)
              .limit(_preview),
          _counted(_listColumns)
              .eq('is_tax_invoice', true)
              .eq('customer_gstin', '')
              .order('invoice_date', ascending: false)
              .limit(_preview),
          client
              .rpc('report_documents_issued', params: _range)
              .then<Object?>((value) => value, onError: (_) => const []),
        ],
      ]).timeout(const Duration(seconds: 30));
      if (!mounted || request != _request) return;
      setState(() {
        _summary = Map<String, dynamic>.from(results[0] as Map);
        _customers = rows(results[1]);
        _items = rows(results[2]);
        _recent = rows(results[3]);
        _issues = _gst ? rows(results[4]) : const [];
        _b2b = _gst ? rows(results[5]) : const [];
        _b2c = _gst ? rows(results[6]) : const [];
        _documents = _gst ? rows(results[7]) : const [];
      });
      OfflineSync.servedLocally.value = false;
    } catch (error) {
      // Part O3: offline, the reports are worked out on the phone with the
      // server's rules. The GSTR-1 checks and documents issued need the server.
      final copy = OfflineSync.localFor(error);
      if (copy != null && mounted && request == _request) {
        final invoices = copy.rows('invoices').toList();
        final counted = countedInvoices(
          invoices,
          from: _period.from,
          to: _period.to,
        );
        int newest(Map<String, dynamic> a, Map<String, dynamic> b) =>
            '${b['invoice_date']}'.compareTo('${a['invoice_date']}');
        final tax = counted.where((i) => i['is_tax_invoice'] != false).toList()
          ..sort(newest);
        bool hasGstin(Map<String, dynamic> i) =>
            (i['customer_gstin']?.toString().trim() ?? '').isNotEmpty;
        setState(() {
          _summary = localReportSummary(
            invoices,
            from: _period.from,
            to: _period.to,
          );
          _customers = localReportCustomers(
            invoices,
            from: _period.from,
            to: _period.to,
          );
          _items = localReportItems(
            invoices,
            from: _period.from,
            to: _period.to,
          );
          _recent = (List.of(counted)..sort(newest)).take(10).toList();
          _issues = const [];
          _documents = const [];
          _b2b = _gst ? tax.where(hasGstin).take(_preview).toList() : const [];
          _b2c = _gst
              ? tax.where((i) => !hasGstin(i)).take(_preview).toList()
              : const [];
        });
      } else if (mounted && request == _request) {
        setState(() => _error = _connectionMessage(error, fallback: '$error'));
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _setPeriod(DatePeriod period) {
    setState(() => _period = period);
    UrlState.replace({'tab': 'reports', ...period.toUrl()});
    _load();
  }

  Paise _money(String key) => Paise.parse(_summary[key]);
  int _count(String key) => (_summary[key] as num?)?.toInt() ?? 0;
  String _rupees(Object? amount) => rupees(Paise.parse(amount).inRupees);

  // --- Exports: every counted invoice in the dates -----------------------

  static const _exportColumns =
      'id, invoice_number, customer_name, customer_gstin, invoice_date, status, place_of_supply, tax_type, subtotal, tax_amount, cgst_amount, sgst_amount, igst_amount, total_amount, paid_amount, balance_amount';

  /// All counted invoices in the dates, 1,000 at a time, oldest first.
  Future<List<Map<String, dynamic>>> _exportInvoices() async {
    const chunk = 1000;
    final all = <Map<String, dynamic>>[];
    for (var from = 0; ; from += chunk) {
      var query = _counted(_exportColumns);
      // Part G: GSTR-1 has tax invoices only, never plain invoices made
      // before the business registered for GST.
      if (_gst) query = query.eq('is_tax_invoice', true);
      final page = await query
          .order('invoice_date', ascending: true)
          .order('invoice_number', ascending: true)
          .range(from, from + chunk - 1);
      all.addAll(List<Map<String, dynamic>>.from(page));
      if (page.length < chunk) return all;
    }
  }

  String get _periodSlug {
    if (_period.from == null) return 'all_dates';
    String compact(DateTime date) =>
        '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    return '${compact(_period.from!)}_${compact(_period.to!)}';
  }

  /// The lines printed above every export: what it is, the filter and when
  /// it was made.
  List<String> _exportTitle(int count) {
    final now = DateTime.now();
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return [
      _gst ? 'Simplek GSTR-1 report' : 'Simplek sales report',
      'Business: ${BusinessSettings.profile.value['name'] ?? ''}',
      'Dates: ${_period.label}',
      _gst
          ? 'Includes: all $count tax invoices in these dates, except drafts and cancelled invoices'
                '${_count('plain_count') > 0 ? '. Plain invoices made before GST registration are left out' : ''}'
          : 'Includes: all $count invoices in these dates, except drafts and cancelled invoices',
      'Made on: ${screenDate(now)}, $time',
    ];
  }

  String _csvCell(dynamic value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  List<dynamic> _exportRow(Map<String, dynamic> invoice) {
    double money(String key) => Paise.parse(invoice[key]).inRupees;
    return [
      invoice['invoice_number'],
      invoice['invoice_date'],
      invoice['customer_name'],
      if (_gst) invoice['customer_gstin'],
      if (_gst) invoice['place_of_supply'],
      // R12: the words people see (Unpaid, Part paid, Overdue…).
      invoiceStateOf(invoice).word,
      if (_gst) money('subtotal'),
      if (_gst) money('cgst_amount'),
      if (_gst) money('sgst_amount'),
      if (_gst) money('igst_amount'),
      if (_gst) money('tax_amount'),
      money('total_amount'),
      money('paid_amount'),
      money('balance_amount'),
    ];
  }

  List<String> get _exportHeaders => [
    'Invoice Number',
    'Invoice Date',
    'Customer',
    if (_gst) 'Customer GSTIN',
    if (_gst) 'Place of Supply',
    'Status',
    if (_gst) 'Taxable Value',
    if (_gst) 'CGST',
    if (_gst) 'SGST',
    if (_gst) 'IGST',
    if (_gst) 'Total Tax',
    'Invoice Total',
    'Paid',
    'Outstanding',
  ];

  Future<void> _shareExport(
    List<int> bytes, {
    required String filename,
    required String mimeType,
  }) async {
    final file = kIsWeb
        ? XFile.fromData(
            Uint8List.fromList(bytes),
            name: filename,
            mimeType: mimeType,
          )
        : XFile(await writeTempFile(filename, bytes), mimeType: mimeType);
    await SharePlus.instance.share(
      ShareParams(
        subject: 'Simplek report export',
        text: 'Simplek report: ${_period.label}.',
        files: [file],
      ),
    );
  }

  Future<void> _exportCsv(List<Map<String, dynamic>> invoices) async {
    final lines = <String>[
      for (final line in _exportTitle(invoices.length)) _csvCell(line),
      '',
      _exportHeaders.map(_csvCell).join(','),
      ...invoices.map((invoice) => _exportRow(invoice).map(_csvCell).join(',')),
    ];
    await _shareExport(
      utf8.encode('﻿${lines.join('\r\n')}'),
      filename: 'simplek_${_exportName}_$_periodSlug.csv',
      mimeType: 'text/csv',
    );
  }

  Future<void> _exportExcel(List<Map<String, dynamic>> invoices) async {
    final workbook = xlsx.Excel.createExcel();
    final sheet = workbook[_gst ? 'GSTR-1' : 'Sales'];
    for (final line in _exportTitle(invoices.length)) {
      sheet.appendRow([xlsx.TextCellValue(line)]);
    }
    sheet.appendRow([xlsx.TextCellValue('')]);
    sheet.appendRow(
      _exportHeaders.map((value) => xlsx.TextCellValue(value)).toList(),
    );
    for (final invoice in invoices) {
      sheet.appendRow(
        _exportRow(invoice)
            .map<xlsx.CellValue>(
              (value) => value is num
                  ? xlsx.DoubleCellValue(value.toDouble())
                  : xlsx.TextCellValue(value?.toString() ?? ''),
            )
            .toList(),
      );
    }
    // Part O2: GSTR-1 "documents issued", each series on its own line.
    if (_gst && _documents.isNotEmpty) {
      final documents = workbook['Documents issued'];
      documents.appendRow(
        [
          'Series',
          'From',
          'To',
          'Total',
          'Cancelled or deleted',
          'Net issued',
        ].map((value) => xlsx.TextCellValue(value)).toList(),
      );
      for (final row in _documents) {
        final total = (row['total'] as num?)?.toInt() ?? 0;
        final cancelled = (row['cancelled'] as num?)?.toInt() ?? 0;
        documents.appendRow([
          xlsx.TextCellValue('${row['series'] ?? ''}'),
          xlsx.TextCellValue('${row['first_number'] ?? ''}'),
          xlsx.TextCellValue('${row['last_number'] ?? ''}'),
          xlsx.IntCellValue(total),
          xlsx.IntCellValue(cancelled),
          xlsx.IntCellValue(total - cancelled),
        ]);
      }
    }
    // createExcel starts with an empty "Sheet1"; keep only the report.
    if (workbook.sheets.length > 1 && workbook.sheets.containsKey('Sheet1')) {
      workbook.delete('Sheet1');
    }
    final bytes = workbook.encode();
    if (bytes == null) throw StateError('Unable to create Excel workbook.');
    await _shareExport(
      bytes,
      filename: 'simplek_${_exportName}_$_periodSlug.xlsx',
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  Future<void> _exportPdf(List<Map<String, dynamic>> invoices) async {
    final title = _exportTitle(invoices.length);
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (_) => [
          pw.Text(
            title.first,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          for (final line in title.skip(1)) pw.Text(line),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: _exportHeaders.take(_exportHeaders.length - 2).toList(),
            data: invoices
                .map(
                  (invoice) => _exportRow(
                    invoice,
                  ).take(_exportHeaders.length - 2).toList(),
                )
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 7,
            ),
            cellStyle: const pw.TextStyle(fontSize: 6.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'simplek_${_exportName}_$_periodSlug.pdf',
    );
  }

  Future<void> _export(String format) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final invoices = await _exportInvoices();
      if (!mounted) return;
      if (invoices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No invoices to export in these dates.'),
          ),
        );
        return;
      }
      switch (format) {
        case 'csv':
          await _exportCsv(invoices);
        case 'xlsx':
          await _exportExcel(invoices);
        case 'pdf':
          await _exportPdf(invoices);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export report: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // --- Screen -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget exportButton(String format, String label, {bool strong = false}) {
      final child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.download_outlined, size: 20),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1)),
        ],
      );
      final onPressed = _exporting
          ? null
          : format == 'tally'
          ? () => _openPage(context, TallyExportPage(period: _period))
          : () => _export(format);
      return Expanded(
        child: strong
            ? ElevatedButton(onPressed: onPressed, child: child)
            : OutlinedButton(onPressed: onPressed, child: child),
      );
    }

    final b2bCount = _count('b2b_count');
    final b2cCount = _count('b2c_count');
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(
              title: 'Reports',
              actions: [
                PopupMenuButton<String>(
                  popUpAnimationStyle: Motion.menu,
                  tooltip: 'Export report',
                  enabled: !_exporting,
                  onSelected: (format) => format == 'tally'
                      ? _openPage(context, TallyExportPage(period: _period))
                      : _export(format),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'pdf', child: Text('Export PDF')),
                    PopupMenuItem(value: 'xlsx', child: Text('Export Excel')),
                    PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                    PopupMenuItem(
                      value: 'tally',
                      child: Text('Export for Tally'),
                    ),
                  ],
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: _exporting
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_outlined),
                  ),
                ),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    _PeriodButton(period: _period, onChanged: _setPeriod),
                    const SizedBox(height: 12),
                    if (_error != null)
                      _loadError('Unable to load reports:\n$_error', _load)
                    else if (_loading && _summary.isEmpty)
                      const SkeletonRows(count: 4)
                    else
                      ..._content(context, b2bCount, b2cCount),
                    if (_error == null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          exportButton('pdf', 'PDF'),
                          const SizedBox(width: 8),
                          exportButton('xlsx', 'Excel'),
                          const SizedBox(width: 8),
                          exportButton('tally', 'Tally', strong: true),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Exports include every invoice in these dates, with '
                        'the dates and the day they were made at the top.',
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
    );
  }

  List<Widget> _content(BuildContext context, int b2bCount, int b2cCount) {
    final theme = Theme.of(context);
    final issues = _issues.length;
    final customers = _allCustomers
        ? _customers
        : _customers.take(_shownByDefault).toList();
    final items = _allItems ? _items : _items.take(_shownByDefault).toList();
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: theme.textTheme.titleLarge),
    );
    Widget more(int shown, int total, VoidCallback onTap) => shown < total
        ? Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: onTap, child: Text('Show all $total')),
          )
        : const SizedBox.shrink();
    Widget invoiceTile(Map<String, dynamic> invoice, {bool gstin = false}) =>
        ListTile(
          title: Text(invoice['invoice_number']?.toString() ?? 'Invoice'),
          subtitle: Text(
            [
              if (gstin) invoice['customer_gstin']?.toString() ?? '',
              invoice['customer_name']?.toString() ?? '',
              screenDate(parseStoredDate(invoice['invoice_date'])),
            ].where((part) => part.isNotEmpty).join(' • '),
          ),
          trailing: Text(_rupees(invoice['total_amount'])),
        );
    Widget shownOf(int shown, int total) => total > shown
        ? ListTile(
            dense: true,
            title: Text(
              'Showing the newest $shown of $total. The export has all of them.',
              style: theme.textTheme.bodySmall,
            ),
          )
        : const SizedBox.shrink();

    return [
      const OfflineAsOfNote(),
      Row(
        children: [
          Expanded(
            child: StatTile(
              label: 'Sales',
              value: rupees(_money('sales').inRupees),
              filled: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatTile(
              label: 'Collected',
              value: rupees(_money('collected').inRupees),
              tone: TileTone.sky,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: StatTile(
              label: 'Outstanding',
              value: rupees(_money('outstanding').inRupees),
              tone: TileTone.orange,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatTile(
              label: 'Invoices',
              value: '${_count('invoice_count')}',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _WeeklySalesChart(
        weeks: List<Map<String, dynamic>>.from(
          (_summary['weeks'] as List?) ?? const [],
        ),
      ),
      if (_gst) ...[
        const SizedBox(height: 12),
        SectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconTile(
                issues == 0 ? Icons.check : Icons.warning_amber_rounded,
                tone: issues == 0 ? TileTone.sky : TileTone.orange,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      issues == 0
                          ? 'GSTR-1 is ready'
                          : 'GSTR-1 needs attention',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'B2B $b2bCount invoices · B2C $b2cCount invoices · '
                      '${issues == 0 ? 'no errors' : '$issues to fix'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      heading('Payment status'),
      SectionCard(
        child: Row(
          children: [
            Expanded(
              child: _statusMetric(
                'Paid',
                _count('paid_count'),
                SimplekColors.skyText,
              ),
            ),
            Container(
              height: 42,
              width: 1,
              color: theme.colorScheme.outlineVariant,
            ),
            Expanded(
              child: _statusMetric(
                'Pending',
                _count('pending_count'),
                SimplekColors.orangeText,
              ),
            ),
          ],
        ),
      ),
      if (_gst) ...[
        heading('GSTR-1 filing tables'),
        if (issues > 0) ...[
          for (final entry in _issues)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text(entry['invoice_number']?.toString() ?? 'Invoice'),
                subtitle: Text(
                  List<String>.from(
                    (entry['issues'] as List?) ?? const [],
                  ).join(' • '),
                ),
              ),
            ),
        ],
        Card(
          child: ExpansionTile(
            title: Text('B2B supplies ($b2bCount)'),
            subtitle: Text(
              'Registered customers with GSTIN · ${_rupees(_summary['b2b_total'])}',
            ),
            children: _b2b.isEmpty
                ? const [
                    ListTile(title: Text('No B2B invoices in these dates.')),
                  ]
                : [
                    for (final invoice in _b2b)
                      invoiceTile(invoice, gstin: true),
                    shownOf(_b2b.length, b2bCount),
                  ],
          ),
        ),
        Card(
          child: ExpansionTile(
            title: Text('B2C supplies ($b2cCount)'),
            subtitle: Text(
              'Consumers without GSTIN · ${_rupees(_summary['b2c_total'])}',
            ),
            children: _b2c.isEmpty
                ? const [
                    ListTile(title: Text('No B2C invoices in these dates.')),
                  ]
                : [
                    for (final invoice in _b2c) invoiceTile(invoice),
                    shownOf(_b2c.length, b2cCount),
                  ],
          ),
        ),
      ],
      heading('Recent invoices'),
      if (_recent.isEmpty)
        const SectionCard(
          child: Text('No invoices in these dates. Try a wider date range.'),
        )
      else
        Card(
          child: Column(
            children: [for (final invoice in _recent) invoiceTile(invoice)],
          ),
        ),
      if (_gst && _documents.isNotEmpty) ...[
        heading('Documents issued'),
        Card(
          child: Column(
            children: [
              for (final row in _documents)
                ListTile(
                  title: Text(
                    '${row['first_number']} to ${row['last_number']}',
                  ),
                  subtitle: Text(documentsIssuedLine(row)),
                ),
            ],
          ),
        ),
      ],
      if (_gst) ...[
        heading('GSTR-1 summary'),
        SectionCard(
          child: Column(
            children: [
              _reportLine('Taxable value', _money('taxable')),
              _reportLine('CGST', _money('cgst')),
              _reportLine('SGST', _money('sgst')),
              _reportLine('IGST', _money('igst')),
              const Divider(),
              _reportLine(
                'Total GST',
                _money('cgst') + _money('sgst') + _money('igst'),
                bold: true,
              ),
            ],
          ),
        ),
      ],
      heading('Customer-wise report'),
      if (_customers.isEmpty)
        const SectionCard(child: Text('No customer sales in these dates.'))
      else ...[
        for (final row in customers)
          Card(
            child: ListTile(
              title: Text(row['customer']?.toString() ?? ''),
              subtitle: Text(
                [
                  '${row['invoice_count']} invoices',
                  if (_gst) 'Tax ${_rupees(row['tax'])}',
                  'Due ${_rupees(row['outstanding'])}',
                ].join(' • '),
              ),
              trailing: Text(
                _rupees(row['sales']),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        more(
          customers.length,
          _customers.length,
          () => setState(() => _allCustomers = true),
        ),
      ],
      heading('Item-wise report'),
      if (_items.isEmpty)
        const SectionCard(child: Text('No item sales in these dates.'))
      else ...[
        for (final row in items)
          Card(
            child: ListTile(
              title: Text(row['item']?.toString() ?? ''),
              subtitle: Text(
                [
                  'Qty ${plainQuantity(num.tryParse('${row['quantity']}') ?? 0)}',
                  if (_gst) 'Taxable ${_rupees(row['taxable'])}',
                  if (_gst) 'Tax ${_rupees(row['tax'])}',
                ].join(' • '),
              ),
              trailing: Text(
                _rupees(row['sales']),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        more(
          items.length,
          _items.length,
          () => setState(() => _allItems = true),
        ),
      ],
    ];
  }

  Widget _statusMetric(String label, int value, Color color) => Column(
    children: [
      Text(
        value.toString(),
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
      Text(label),
    ],
  );

  Widget _reportLine(String label, Paise value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        const Spacer(),
        Text(
          rupees(value.inRupees),
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class QuotationsPage extends StatefulWidget {
  const QuotationsPage({super.key});

  @override
  State<QuotationsPage> createState() => _QuotationsPageState();
}

class _QuotationsPageState extends State<QuotationsPage>
    with _ServerList<QuotationsPage> {
  static const _filters = ['All', 'Draft', 'Sent', 'Accepted', 'Expired'];
  static const _sorts = [
    ('newest', 'Newest first'),
    ('oldest', 'Oldest first'),
    ('amount', 'Highest amount'),
  ];

  String _filter = 'All';
  String _sort = 'newest';
  int _accepted = 0;

  @override
  String get urlTab => 'quotations';

  @override
  Map<String, String> get urlFilters => {
    'status': _filter == 'All' ? '' : _filter.toLowerCase(),
    'sort': _sort == 'newest' ? '' : _sort,
  };

  @override
  void readUrlFilters(Map<String, String> params) {
    final status = params['status'] ?? '';
    _filter = _filters.firstWhere(
      (filter) => filter.toLowerCase() == status,
      orElse: () => 'All',
    );
    _sort = _sorts.any((sort) => sort.$1 == params['sort'])
        ? params['sort']!
        : 'newest';
    _searching = (params['q'] ?? '').isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    initServerList();
    invoiceChanges.addListener(_loadAccepted);
    _expireOld();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_loadAccepted);
    disposeServerList();
    super.dispose();
  }

  /// Marks quotations past their "valid until" date as expired, once.
  Future<void> _expireOld() async {
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await Supabase.instance.client
          .from('quotations')
          .update({'status': 'expired'})
          .inFilter('status', ['draft', 'sent'])
          .lt('valid_until', today);
    } catch (_) {
      // Shown as they are; the next visit tries again.
    }
    if (!mounted) return;
    await _loadAccepted();
    await rows.refresh();
  }

  /// Accepted quotations not yet turned into invoices, in all.
  Future<void> _loadAccepted() async {
    try {
      final response = await Supabase.instance.client
          .from('quotations')
          .select('id')
          .eq('status', 'accepted')
          .isFilter('converted_invoice_id', null)
          .count(CountOption.exact);
      if (mounted) setState(() => _accepted = response.count);
    } catch (_) {
      // The banner keeps its last count.
    }
  }

  @override
  Future<PageResult> fetchPage(int from, int to) async {
    var query = Supabase.instance.client
        .from('quotations')
        .select(
          'id, quotation_number, customer_name, quotation_date, valid_until, status, subtotal, tax_amount, total_amount, cgst_amount, sgst_amount, igst_amount, converted_invoice_id, terms, place_of_supply, is_gst_quotation',
        );
    if (_filter != 'All') {
      // A converted quotation shows as "converted", not its status.
      query = query
          .eq('status', _filter.toLowerCase())
          .isFilter('converted_invoice_id', null);
    }
    final term = _searchTerm(search.text);
    if (term.isNotEmpty) {
      query = query.or(_ilikeAny(['quotation_number', 'customer_name'], term));
    }
    return _pageOf(
      switch (_sort) {
        'oldest' =>
          query
              .order('quotation_date', ascending: true)
              .order('quotation_number', ascending: true),
        'amount' =>
          query
              .order('total_amount', ascending: false)
              .order('quotation_date', ascending: false),
        _ =>
          query
              .order('quotation_date', ascending: false)
              .order('quotation_number', ascending: false),
      },
      from,
      to,
    ).catchError((Object error) {
      // Part O3: offline, the phone's copy with the same filters and order.
      final copy = OfflineSync.localFor(error);
      if (copy == null) throw error;
      final rows = localQuotationList(
        copy.rows('quotations'),
        filter: _filter,
        term: term,
        sort: _sort,
      );
      return PageResult(
        rows.skip(from).take(to - from + 1).toList(),
        rows.length,
      );
    });
  }

  Future<void> _newQuotation() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const QuotationBuilderPage()),
    );
    await rows.refresh();
  }

  Future<void> _editQuotation(Map<String, dynamic> quotation) async {
    if (quotation['converted_invoice_id'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A converted quotation cannot be edited.'),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuotationBuilderPage(quotation: quotation),
      ),
    );
    await rows.refresh();
  }

  Future<void> _duplicateQuotation(Map<String, dynamic> quotation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            QuotationBuilderPage(quotation: quotation, duplicate: true),
      ),
    );
    await rows.refresh();
  }

  Future<void> _openPreview(Map<String, dynamic> quotation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuotationPreviewPage(quotation: quotation),
      ),
    );
  }

  Future<void> _updateStatus(
    Map<String, dynamic> quotation,
    String status,
  ) async {
    try {
      await Supabase.instance.client
          .from('quotations')
          .update({'status': status})
          .eq('id', quotation['id']);
      await rows.refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to update quotation: $error')),
        );
      }
    }
  }

  Future<void> _convertToInvoice(Map<String, dynamic> quotation) async {
    if (quotation['converted_invoice_id'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This quotation was already converted to an invoice.'),
        ),
      );
      return;
    }
    if (Supabase.instance.client.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your session has expired. Please sign in again.'),
        ),
      );
      return;
    }
    try {
      final today = DateTime.now();
      final prefix = BusinessSettings.profile.value['invoicePrefix'] ?? 'INV';
      // Part O2/O4: on the owner's phone, the invoice takes the phone's own
      // series and an id of its own, online or offline.
      final phoneNumber = await DeviceSeries.next('invoice', prefix, today);
      final params = <String, dynamic>{
        'p_quotation_id': quotation['id'],
        'p_invoice_date': today.toIso8601String().substring(0, 10),
        'p_number_prefix': prefix,
        if (phoneNumber != null) ...{
          'p_invoice_number': phoneNumber,
          'p_invoice_id': const Uuid().v4(),
        },
      };
      Map<String, dynamic> invoice;
      var onPhone = false;
      try {
        _queueIfWaiting('${quotation['id']}');
        if (phoneNumber != null) await checkPlanLimitBeforePhoneInvoice();
        invoice = Map<String, dynamic>.from(
          await Supabase.instance.client.rpc(
                'convert_quotation_to_invoice',
                params: params,
              )
              as Map,
        );
        unawaited(
          DeviceSeries.used('invoice', '${invoice['invoice_number']}', today),
        );
        OfflineSync.pullSoon();
      } catch (error) {
        final local = _keepOnPhone(error)
            ? await OfflineWrites.convertQuotation(params)
            : null;
        if (local == null) rethrow;
        invoice = local;
        onPhone = true;
      }
      final invoiceNumber = invoice['invoice_number'];
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Quotation accepted and converted to invoice $invoiceNumber'
            '${onPhone ? '. $savedOnPhoneMessage' : ''}',
          ),
        ),
      );
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              InvoiceBuilderPage(sourceInvoice: invoice, editExisting: true),
        ),
      );
      await rows.refresh();
    } catch (error) {
      if (mounted && isPlanLimitError(error)) {
        await showPlanLimitDialog(
          context,
          error is PostgrestException ? error.message : '$error',
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to convert quotation: $error')),
        );
      }
    }
  }

  bool _searching = false;

  String _statusOf(Map<String, dynamic> quote) =>
      quote['converted_invoice_id'] == null
      ? quote['status']?.toString() ?? 'draft'
      : 'converted';

  Widget _quoteRow(Map<String, dynamic> quote) {
    final readOnly = BusinessAccess.readOnly;
    final validUntil = parseStoredDate(quote['valid_until']);
    return _DocumentRow(
      title: quote['customer_name']?.toString() ?? '',
      number: [
        quote['quotation_number']?.toString() ?? 'Quotation',
        if (validUntil != null) 'till ${screenDate(validUntil)}',
      ].join(' · '),
      date: null,
      amount: Paise.parse(quote['total_amount']).inRupees,
      status: _statusOf(quote),
      waitingId: '${quote['id']}',
      onTap: () => _openPreview(quote),
      menu: PopupMenuButton<String>(
        popUpAnimationStyle: Motion.menu,
        tooltip: 'Quotation actions',
        onSelected: (value) {
          if (value == 'preview') {
            _openPreview(quote);
          } else if (value == 'edit') {
            _editQuotation(quote);
          } else if (value == 'duplicate') {
            _duplicateQuotation(quote);
          } else if (value == 'convert') {
            _convertToInvoice(quote);
          } else {
            _updateStatus(quote, value);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'preview', child: Text('Preview')),
          if (!readOnly) ...const [
            PopupMenuItem(value: 'edit', child: Text('Edit quotation')),
            PopupMenuItem(
              value: 'duplicate',
              child: Text('Duplicate quotation'),
            ),
            PopupMenuDivider(),
            PopupMenuItem(value: 'sent', child: Text('Mark as sent')),
            PopupMenuItem(value: 'accepted', child: Text('Mark as accepted')),
            PopupMenuItem(value: 'rejected', child: Text('Mark as rejected')),
            PopupMenuItem(value: 'expired', child: Text('Mark as expired')),
            PopupMenuDivider(),
            PopupMenuItem(value: 'convert', child: Text('Convert to invoice')),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: BusinessAccess.readOnly
          ? null
          : CreateButton(
              label: 'New quotation',
              onPressed: _newQuotation,
              collapsed: fabCollapsed,
            ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(
              title: 'Quotations',
              actions: [
                SquareIconButton(
                  icon: _searching ? Icons.close : Icons.search,
                  tooltip: _searching ? 'Close search' : 'Search quotations',
                  onPressed: () {
                    final hadSearch = hasSearch;
                    setState(() {
                      _searching = !_searching;
                      if (!_searching) search.clear();
                    });
                    if (!_searching && hadSearch) filtersChanged();
                  },
                ),
                _SortButton(
                  options: _sorts,
                  selected: _sort,
                  onSelected: (value) {
                    setState(() => _sort = value);
                    filtersChanged();
                  },
                ),
              ],
            ),
            Expanded(
              child: pagedListBody(
                noun: 'quotations',
                filtered: hasSearch || _filter != 'All',
                pinned: [
                  if (_searching) ...[
                    _ListSearch(
                      controller: search,
                      hint: 'Search quotations, customers',
                      onChanged: onSearchChanged,
                    ),
                    const SizedBox(height: 10),
                  ],
                  _FilterChips(
                    options: _filters,
                    selected: _filter,
                    onSelected: (value) {
                      setState(() => _filter = value);
                      filtersChanged();
                    },
                  ),
                ],
                header: [
                  if (_accepted > 0 && !BusinessAccess.readOnly) ...[
                    _AcceptedBanner(
                      count: _accepted,
                      onTap: () {
                        setState(() => _filter = 'Accepted');
                        filtersChanged();
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                empty: EmptyState(
                  icon: Icons.description_outlined,
                  message: 'No quotations yet. Send prices before you bill.',
                  actionLabel: BusinessAccess.readOnly
                      ? null
                      : 'Create quotation',
                  onAction: _newQuotation,
                ),
                noMatch: const EmptyState(
                  icon: Icons.search_off,
                  message: 'No quotations match this search or filter.',
                ),
                build: (list) => [
                  RowGroup(children: [for (final q in list) _quoteRow(q)]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "3 accepted quotations — turn them into invoices in one tap".
class _AcceptedBanner extends StatelessWidget {
  const _AcceptedBanner({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    color: SimplekColors.skyTint,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SimplekColors.skyLine),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.check, color: SimplekColors.skyText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count accepted quotation${count == 1 ? '' : 's'}',
                  style: inter(15, FontWeight.w700, SimplekColors.navy),
                ),
                Text(
                  'Turn them into invoices in one tap',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inter(13, FontWeight.w500, SimplekColors.skyText),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: SimplekColors.skyText),
        ],
      ),
    ),
  );
}

class QuotationBuilderPage extends StatefulWidget {
  const QuotationBuilderPage({
    super.key,
    this.quotation,
    this.duplicate = false,
  });

  final Map<String, dynamic>? quotation;
  final bool duplicate;

  @override
  State<QuotationBuilderPage> createState() => _QuotationBuilderPageState();
}

class _QuotationBuilderPageState extends State<QuotationBuilderPage> {
  /// A new quotation's id, the same for every try (Part O4).
  final _newQuotationId = const Uuid().v4();
  final _numberController = TextEditingController();
  String? _numberError;
  final _formKey = GlobalKey<FormState>();
  final _customerController = TextEditingController();
  final _placeOfSupplyController = TextEditingController(
    text: BusinessSettings.profile.value['businessState'] ?? '',
  );
  final _termsController = TextEditingController(
    text: BusinessSettings.quotationTerms.value,
  );
  final _descriptionController = TextEditingController();
  final List<InvoiceLineItem> _items = [
    InvoiceLineItem(
      gstApplies: BusinessSettings.isGstRegistered.value,
      priceIncludesGst: BusinessSettings.pricesIncludeGst.value,
    ),
  ];

  /// GST applies to this document: always for a registered business, and for
  /// an existing document saved with tax, so that tax is kept on edit.
  bool _usesGst = BusinessSettings.isGstRegistered.value;
  InvoiceLineItem _newItem() => InvoiceLineItem(
    gstApplies: _usesGst,
    priceIncludesGst: BusinessSettings.pricesIncludeGst.value,
  );
  late DateTime _quotationDate;
  late DateTime _validUntil;
  bool _saving = false;
  bool _loadingExisting = false;
  String _customerSubtitle = '';

  /// The customer's GSTIN, kept on the quotation so a converted invoice
  /// keeps it (owner's answer of 14 Dec 2026).
  String _customerGstin = '';

  bool get _isEditing => widget.quotation != null && !widget.duplicate;

  @override
  void initState() {
    super.initState();
    _quotationDate = DateTime.now();
    if (_isEditing) {
      _numberController.text =
          widget.quotation!['quotation_number']?.toString() ?? '';
    }
    _validUntil = DateTime.now().add(
      Duration(days: BusinessSettings.quoteValidDays.value),
    );
    if (widget.quotation != null) _loadExistingQuotation();
    if (!_isEditing) _suggestNumber();
    if (widget.quotation == null) {
      _markClean();
      // C6: a business set up later gives the minimum first.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!await ensureBusinessSetUp(context) && mounted) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  /// C14 a: the form as it was when it opened, to tell whether anything
  /// was entered or changed since.
  String? _baseline;

  void _markClean() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _baseline = _snapshot();
  });

  String _snapshot() => [
    _keptSuggestion ? '' : _numberController.text.trim(),
    _customerController.text,
    _placeOfSupplyController.text,
    _quotationDate.toIso8601String(),
    _validUntil.toIso8601String(),
    for (final item in _items) ...[
      item.productController.text,
      item.quantityController.text,
      item.rateController.text,
      item.gstRateController.text,
      '${item.priceIncludesGst}',
    ],
    _descriptionController.text,
    _termsController.text,
  ].join('\u0001');

  bool _isDirty() => _baseline != null && _snapshot() != _baseline;

  /// C13: the number the next save will take, shown in the box.
  String? _suggestedNumber;

  String get _quotationPrefix =>
      BusinessSettings.profile.value['quotationPrefix'] ?? 'QTN';

  bool get _keptSuggestion =>
      _suggestedNumber != null &&
      _numberController.text.trim().toUpperCase() ==
          _suggestedNumber!.toUpperCase();

  Future<void> _suggestNumber() async {
    final next = await previewDocumentNumber(
      'quotation',
      _quotationPrefix,
      _quotationDate,
    );
    if (!mounted || next == null) return;
    final current = _numberController.text.trim();
    if (current.isNotEmpty && !_keptSuggestion) return; // typed by the user
    setState(() {
      _numberController.text = next;
      _suggestedNumber = next;
    });
  }

  Future<void> _pickCustomer() async {
    final result = await _showRecordPicker(context, _customerPickerSource());
    if (result == null || !mounted) return;
    if (result.record != null) {
      _selectQuotationCustomer(result.record!);
    } else {
      setState(() {
        _customerController.text = result.freeText!;
        _customerSubtitle = 'Not saved in Customers';
        _customerGstin = '';
      });
    }
  }

  void _selectQuotationCustomer(Map<String, dynamic> selected) {
    setState(() {
      _customerController.text = selected['name']?.toString() ?? '';
      _customerSubtitle = _customerDetails(selected);
      _customerGstin = _usesGst
          ? (selected['gstin']?.toString() ?? '').trim().toUpperCase()
          : '';
      if (_usesGst) {
        _placeOfSupplyController.text = placeOfSupplyFor(
          customerGstin: selected['gstin']?.toString() ?? '',
          customerState: selected['state']?.toString() ?? '',
          businessState: BusinessSettings.profile.value['businessState'] ?? '',
        );
      }
    });
  }

  Future<void> _pickProduct(InvoiceLineItem item) async {
    final result = await _showRecordPicker(
      context,
      _productPickerSource(),
      initialQuery: item.productId == null ? item.productController.text : '',
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.record != null) {
        final selected = result.record!;
        item.selectProduct(selected);
        item.rateController.text = rateText(selected['selling_price']);
        item.gstRateController.text = selected['gst_rate']?.toString() ?? '0';
      } else {
        item.useFreeText(result.freeText!);
      }
    });
    item.quantityFocus.requestFocus();
  }

  @override
  void dispose() {
    _numberController.dispose();
    _customerController.dispose();
    _placeOfSupplyController.dispose();
    _termsController.dispose();
    _descriptionController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  DocumentMoney get _money => DocumentMoney([
    for (final item in _items) item.money,
  ], intraState: _isIntraState);
  Paise get _subtotal => _money.subtotal;
  Paise get _tax => _money.tax;
  Paise get _exactTotal => _money.exactTotal;

  /// Rounded to the nearest rupee; the difference shows as Round off.
  Paise get _total => _money.payable;
  bool get _isIntraState =>
      _placeOfSupplyController.text.trim().isEmpty ||
      sameGstState(
        _placeOfSupplyController.text,
        BusinessSettings.profile.value['businessState'] ?? '',
      );
  Paise get _cgst => _money.cgst;
  Paise get _sgst => _money.sgst;
  Paise get _igst => _money.igst;
  String _dbDate(DateTime value) => value.toIso8601String().substring(0, 10);

  Future<void> _loadExistingQuotation() async {
    setState(() => _loadingExisting = true);
    try {
      final quotation = widget.quotation!;
      _customerController.text = quotation['customer_name']?.toString() ?? '';
      _customerGstin = quotation['customer_gstin']?.toString() ?? '';
      _termsController.text = quotation['terms']?.toString() ?? '';
      _descriptionController.text = quotation['description']?.toString() ?? '';
      _placeOfSupplyController.text =
          quotation['place_of_supply']?.toString() ??
          BusinessSettings.profile.value['businessState'] ??
          '';
      final originalDate =
          DateTime.tryParse(quotation['quotation_date']?.toString() ?? '') ??
          DateTime.now();
      final originalValidUntil =
          DateTime.tryParse(quotation['valid_until']?.toString() ?? '') ??
          originalDate.add(const Duration(days: 30));
      _quotationDate = widget.duplicate ? DateTime.now() : originalDate;
      _validUntil = widget.duplicate
          ? _quotationDate.add(originalValidUntil.difference(originalDate))
          : originalValidUntil;
      final rows = await documentItems('quotations', '${quotation['id']}');
      if (!widget.duplicate) {
        // Part G: a quotation keeps the kind it was made as.
        final saved = quotation['is_gst_quotation'];
        _usesGst = saved is bool
            ? saved
            : BusinessSettings.isGstRegistered.value ||
                  List<Map<String, dynamic>>.from(
                    rows,
                  ).any((row) => _asDouble(row['gst_rate']) > 0);
      }
      for (final item in _items) {
        item.dispose();
      }
      _items.clear();
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final item = _newItem();
        item.productId = row['product_id']?.toString();
        item.readProduct(row['products'] as Map<String, dynamic>?);
        item.uqcCode = row['uqc_code']?.toString();
        item.productController.text = row['item_name']?.toString() ?? '';
        item.quantityController.text = _asDouble(row['quantity']).toString();
        item.rateController.text = rateText(row['unit_price']);
        item.gstRateController.text = _asDouble(row['gst_rate']).toString();
        item.readLine(row);
        _items.add(item);
      }
      if (_items.isEmpty) _items.add(_newItem());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to load quotation: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loadingExisting = false);
        _markClean();
      }
    }
  }

  double _asDouble(dynamic value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;

  Future<void> _pickDate(bool validUntil) async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: validUntil ? _validUntil : _quotationDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (chosen != null && mounted) {
      setState(() {
        if (validUntil) {
          _validUntil = chosen;
        } else {
          _quotationDate = chosen;
        }
      });
      // A date in another financial year has its own series.
      if (!validUntil && !_isEditing) _suggestNumber();
    }
  }

  Future<void> _save({required bool openPreview}) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _numberError = null;
    });
    try {
      final data = {
        'customer_name': _customerController.text.trim(),
        'quotation_date': _dbDate(_quotationDate),
        'valid_until': _dbDate(_validUntil),
        'subtotal': _subtotal.inRupees,
        'tax_amount': _tax.inRupees,
        'total_amount': _total.inRupees,
        'terms': _termsController.text.trim(),
        'description': _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        'place_of_supply': _usesGst ? _placeOfSupplyController.text.trim() : '',
        'customer_gstin': _usesGst ? _customerGstin.trim().toUpperCase() : '',
        'tax_type': _tax.isZero
            ? 'none'
            : (_isIntraState ? 'cgst_sgst' : 'igst'),
        'cgst_amount': _cgst.inRupees,
        'sgst_amount': _sgst.inRupees,
        'igst_amount': _igst.inRupees,
      };
      late final String number;
      late final Map<String, dynamic> quote;
      var kept = false;
      var onPhone = false;
      final suggested = _suggestedNumber;
      final id = _isEditing ? '${widget.quotation!['id']}' : _newQuotationId;
      if (_isEditing) {
        number = _numberController.text.trim().isNotEmpty
            ? _numberController.text.trim().toUpperCase()
            : widget.quotation!['quotation_number'].toString();
      } else {
        kept = _keptSuggestion;
        // Part O2: a number from this phone's own series is used as shown.
        number =
            _numberController.text.trim().isNotEmpty &&
                (!kept || isDeviceSeriesNumber(suggested))
            ? _numberController.text.trim().toUpperCase()
            : await Supabase.instance.client.rpc(
                    'next_quotation_number',
                    params: {
                      'p_prefix':
                          BusinessSettings.profile.value['quotationPrefix'] ??
                          'QTN',
                      'p_quotation_date': _dbDate(_quotationDate),
                      'p_financial_year': '',
                    },
                  )
                  as String;
      }
      final items = <Map<String, dynamic>>[
        ..._items.map(
          (item) => {
            'quotation_id': quote['id'],
            'product_id': item.productId,
            'item_name': item.productController.text.trim(),
            'quantity': item.quantity,
            'uqc_code': item.uqcCode,
            'unit_price': item.rate.inRupees,
            'price_includes_gst': item.includesGst,
            'taxable_amount': item.taxableAmount.inRupees,
            'gst_rate': item.gstRate,
            'tax_amount': item.taxAmount.inRupees,
            'cgst_amount': item.money.cgst(intraState: _isIntraState).inRupees,
            'sgst_amount': item.money.sgst(intraState: _isIntraState).inRupees,
            'igst_amount': item.money.igst(intraState: _isIntraState).inRupees,
            'total_amount': item.total.inRupees,
          },
        ),
      ];
      try {
        _queueIfWaiting(id);
        quote = await saveQuotationOnServer(
          id: id,
          isEditing: _isEditing,
          data: data,
          number: number,
          items: items,
        );
      } catch (error) {
        // Part O4: offline, saved on the phone and uploaded later.
        final local = _keepOnPhone(error)
            ? await OfflineWrites.saveQuotation(
                id: id,
                isEditing: _isEditing,
                data: data,
                number: number,
                items: items,
              )
            : null;
        if (local == null) rethrow;
        quote = local;
        onPhone = true;
      }
      unawaited(DeviceSeries.used('quotation', number, _quotationDate));
      OfflineSync.pullSoon();
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            onPhone
                ? 'Quotation $number saved on this phone. '
                      "It uploads by itself when you're back online."
                : kept && suggested != null && number != suggested
                ? numberTakenMessage(suggested, number, 'quotation')
                : 'Quotation $number ${_isEditing ? 'updated' : 'saved'} successfully',
          ),
        ),
      );
      if (openPreview) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => QuotationPreviewPage(quotation: quote),
          ),
        );
      } else {
        _returnToDashboard(context);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PostgrestException && error.code == '23505'
                  ? 'This quotation number is already used. Please use a different number.'
                  : 'Unable to save quotation: $error',
            ),
            backgroundColor:
                error is PostgrestException && error.code == '23505'
                ? Colors.red.shade800
                : null,
          ),
        );
        if (error is PostgrestException && error.code == '23505') {
          setState(
            () => _numberError =
                'This quotation number is already used. Please use a different number.',
          );
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: _isDirty,
    // A quotation is saved as a draft quotation.
    onSaveDraft: () => _save(openPreview: false),
    child: _page(context),
  );

  Widget _page(BuildContext context) => Scaffold(
    appBar: _simplekAppBar(
      context,
      _isEditing ? 'Edit quotation' : 'New quotation',
      subtitle: _isEditing ? _numberController.text : null,
    ),
    bottomNavigationBar: DesignSettings.modern.value && !_loadingExisting
        ? DocumentSaveBar(
            saving: _saving,
            onClose: () => _save(openPreview: false),
            onNext: () => _save(openPreview: true),
          )
        : null,
    body: _loadingExisting
        ? const Center(child: CircularProgressIndicator())
        : Form(
            key: _formKey,
            child: ListView(
              padding: _formPadding(context),
              children: [
                LabeledField(
                  label: 'Quotation number',
                  optional: _suggestedNumber == null,
                  child: TextFormField(
                    controller: _numberController,
                    enabled: !_saving,
                    validator: validateDocumentNumber,
                    decoration: InputDecoration(errorText: _numberError),
                    onChanged: (_) => setState(() => _numberError = null),
                  ),
                ),
                const SizedBox(height: 12),
                _PickedRecordField(
                  label: 'Customer',
                  placeholder: 'Choose a customer',
                  title: _customerController.text,
                  subtitle: _customerSubtitle,
                  icon: Icons.person_outline,
                  emptyError: 'Choose a customer',
                  onPick: _pickCustomer,
                ),
                if (_usesGst) ...[
                  const SizedBox(height: 12),
                  SearchableStateField(
                    label: 'Place of supply',
                    required: true,
                    value: _placeOfSupplyController.text,
                    onChanged: (state) => setState(
                      () => _placeOfSupplyController.text = state ?? '',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Place of supply is required'
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                _DatePair(
                  first: _DateField(
                    label: 'Quotation date',
                    date: _quotationDate,
                    onTap: () => _pickDate(false),
                  ),
                  second: _DateField(
                    label: 'Valid until',
                    date: _validUntil,
                    onTap: () => _pickDate(true),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Items',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => _items.add(_newItem())),
                      icon: const Icon(Icons.add),
                      label: const Text('Add item'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...List.generate(_items.length, _itemRow),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _items.add(_newItem())),
                  icon: const Icon(Icons.add),
                  label: const Text('Add another item'),
                ),
                const SizedBox(height: 16),
                _DescriptionField(controller: _descriptionController),
                const SizedBox(height: 16),
                _TotalsCard(
                  taxable: _subtotal,
                  cgst: _cgst,
                  sgst: _sgst,
                  igst: _igst,
                  usesGst: _usesGst,
                  intraState: _isIntraState,
                  exactTotal: _exactTotal,
                  total: _total,
                  totalLabel: 'Quotation total',
                ),
                const SizedBox(height: 16),
                DesignSettings.modern.value
                    ? EditableTerms(controller: _termsController)
                    : LabeledField(
                        label: 'Terms and conditions',
                        optional: true,
                        child: TextField(
                          controller: _termsController,
                          minLines: 3,
                          maxLines: 6,
                          decoration: const InputDecoration(),
                        ),
                      ),
                const SizedBox(height: 24),
                if (!DesignSettings.modern.value)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _save(openPreview: false),
                          icon: const Icon(Icons.close_outlined),
                          label: const Text('Save & Close'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _save(openPreview: true),
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward_outlined),
                          label: Text(_saving ? 'Saving...' : 'Save & Next'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
  );

  Widget _itemRow(int index) {
    final item = _items[index];
    return _LineItemCard(
      item: item,
      index: index,
      usesGst: _usesGst,
      onPick: () => _pickProduct(item),
      onChanged: () => setState(() {}),
      onRemove: _items.length > 1
          ? () => setState(() {
              final removed = _items.removeAt(index);
              removed.dispose();
            })
          : null,
    );
  }
}

class QuotationPreviewPage extends StatefulWidget {
  const QuotationPreviewPage({super.key, required this.quotation});

  final Map<String, dynamic> quotation;

  @override
  State<QuotationPreviewPage> createState() => _QuotationPreviewPageState();
}

class _QuotationPreviewPageState extends State<QuotationPreviewPage> {
  List<Map<String, dynamic>> _items = [];
  String? _error;
  String _customerPhone = '';
  String _customerEmail = '';
  String _customerAddress = '';
  String _customerGstin = '';
  String get _savedGstin =>
      widget.quotation['customer_gstin']?.toString().trim() ?? '';

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    try {
      final results = await Future.wait([
        Supabase.instance.client
            .from('quotation_items')
            .select(
              'item_name, quantity, uqc_code, unit_price, gst_rate, '
              'taxable_amount, tax_amount, total_amount, price_includes_gst, '
              'products(hsn_sac_code, product_type)',
            )
            .eq('quotation_id', widget.quotation['id']),
        Supabase.instance.client
            .from('customers')
            .select('phone, email, address, gstin')
            .eq('name', widget.quotation['customer_name'])
            .limit(1),
      ]);
      final contacts = List<Map<String, dynamic>>.from(results[1] as List);
      if (mounted) {
        setState(() {
          _items = List<Map<String, dynamic>>.from(results[0] as List);
          if (contacts.isNotEmpty) {
            _customerPhone = contacts.first['phone']?.toString() ?? '';
            _customerEmail = contacts.first['email']?.toString() ?? '';
            _customerAddress = contacts.first['address']?.toString() ?? '';
            _customerGstin = _savedGstin.isNotEmpty
                ? _savedGstin
                : contacts.first['gstin']?.toString() ?? '';
          }
        });
      }
    } catch (error) {
      // Part O3: offline, the items and customer from the phone's copy.
      final copy = OfflineSync.localFor(error);
      final local = copy?.byId('quotations', '${widget.quotation['id']}');
      if (copy != null && local != null && mounted) {
        final customer = copy
            .rows('customers')
            .where((c) => c['name'] == widget.quotation['customer_name'])
            .firstOrNull;
        setState(() {
          _items = [
            for (final item in (local['items'] as List? ?? const []))
              {
                ...Map<String, dynamic>.from(item as Map),
                'products': copy.byId('products', '${item['product_id']}'),
              },
          ];
          if (customer != null) {
            _customerPhone = customer['phone']?.toString() ?? '';
            _customerEmail = customer['email']?.toString() ?? '';
            _customerAddress = customer['address']?.toString() ?? '';
            _customerGstin = _savedGstin.isNotEmpty
                ? _savedGstin
                : customer['gstin']?.toString() ?? '';
          }
        });
      } else if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  double _amount(dynamic value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;

  Future<Uint8List> _pdf(PdfPageFormat format) {
    final quotation = widget.quotation;
    final items = [
      for (final row in _items)
        PdfLineItem(
          description: row['item_name']?.toString() ?? '',
          hsn: (row['products'] as Map?)?['hsn_sac_code']?.toString() ?? '',
          quantity: _amount(row['quantity']),
          unit: row['uqc_code']?.toString() ?? '',
          rate: pdfRateExclGst(
            quantity: _amount(row['quantity']),
            rate: _amount(row['unit_price']),
            taxable: _amount(row['taxable_amount']),
            includesGst: row['price_includes_gst'] == true,
          ),
          gstRate: _amount(row['gst_rate']),
          taxable: row['taxable_amount'] == null
              ? _amount(row['quantity']) * _amount(row['unit_price'])
              : _amount(row['taxable_amount']),
          tax: _amount(row['tax_amount']),
        ),
    ];
    final hasTax = items.any((item) => item.tax > 0);
    final saved = quotation['is_gst_quotation'];
    final gst = saved is bool
        ? saved
        : BusinessSettings.isGstRegistered.value || hasTax;
    return buildDocumentPdf(
      PdfDocumentData(
        kind: PdfDocumentKind.quotation,
        number: quotation['quotation_number']?.toString() ?? '',
        date: parseStoredDate(quotation['quotation_date']) ?? DateTime.now(),
        secondDate: parseStoredDate(quotation['valid_until']),
        placeOfSupply: quotation['place_of_supply']?.toString() ?? '',
        customerName: quotation['customer_name']?.toString() ?? '',
        customerAddress: _customerAddress,
        customerGstin: gst ? _customerGstin : '',
        customerPhone: _customerPhone,
        items: items,
        total: _amount(quotation['total_amount']),
        terms: quotation['terms']?.toString() ?? '',
        description: quotation['description']?.toString() ?? '',
        gstDocument: gst,
      ),
      BusinessSettings.profile.value,
      format: format,
    );
  }

  Future<void> _share() async {
    final number =
        widget.quotation['quotation_number']?.toString() ?? 'quotation';
    await Printing.sharePdf(
      bytes: await _pdf(PdfPageFormat.a4),
      filename: documentPdfFilename(
        'quotation',
        number,
        customer: widget.quotation['customer_name']?.toString() ?? '',
      ),
      subject: 'Quotation $number',
      body: _message,
    );
  }

  /// C3: the same layout as the invoice message, with the validity.
  String _text({bool forEmail = false}) => quotationMessage(
    customerName: widget.quotation['customer_name']?.toString() ?? '',
    number: widget.quotation['quotation_number']?.toString() ?? '',
    from: businessMessageSender(),
    total: Paise.parse(widget.quotation['total_amount']),
    quotationDate: parseStoredDate(widget.quotation['quotation_date']),
    validUntil: parseStoredDate(widget.quotation['valid_until']),
    forEmail: forEmail,
  );

  String get _message => _text();

  Future<void> _openWhatsApp() async {
    final phone = _customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A saved WhatsApp number is not available for this customer.',
          ),
        ),
      );
      return;
    }
    final uri = Uri.parse(
      'https://wa.me/$phone?text=${Uri.encodeComponent(_message)}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Unable to open WhatsApp.')));
    }
  }

  Future<void> _openEmail() async {
    if (_customerEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A saved email address is not available for this customer.',
          ),
        ),
      );
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: _customerEmail,
      queryParameters: {
        'subject': 'Quotation ${widget.quotation['quotation_number'] ?? ''}',
        'body': _text(forEmail: true),
      },
    );
    if (!await launchUrl(uri) && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Unable to open email.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Quotation Preview'),
      actions: [
        TextButton(
          onPressed: () => _returnToDashboard(context),
          child: const Text('Close'),
        ),
      ],
    ),
    body: _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Unable to load quotation: $_error',
                textAlign: TextAlign.center,
              ),
            ),
          )
        : _items.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : _SavedDocumentPreview(
            buildPdf: _pdf,
            addNewLabel: 'Save & Add New Quotation',
            onAddNew: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const QuotationBuilderPage(),
              ),
            ),
          ),
    bottomNavigationBar: DesignSettings.modern.value
        ? DocumentShareBar(
            onWhatsApp: _items.isEmpty ? null : _openWhatsApp,
            onEmail: _items.isEmpty ? null : _openEmail,
            onShare: _items.isEmpty ? null : _share,
          )
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _items.isEmpty ? null : _openWhatsApp,
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('WhatsApp'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _items.isEmpty ? null : _openEmail,
                      icon: const Icon(Icons.email_outlined),
                      label: const Text('Email'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _items.isEmpty ? null : _share,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Share PDF'),
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}

class InvoiceHistoryPage extends StatefulWidget {
  const InvoiceHistoryPage({super.key});

  @override
  State<InvoiceHistoryPage> createState() => _InvoiceHistoryPageState();
}

class _InvoiceHistoryPageState extends State<InvoiceHistoryPage>
    with _ServerList<InvoiceHistoryPage> {
  // R13: the states (with counts on the chips) and the sort menu.
  static const _states = [
    ('all', 'All'),
    ('unpaid', 'Unpaid'),
    ('overdue', 'Overdue'),
    ('part_paid', 'Part paid'),
    ('paid', 'Paid'),
    ('draft', 'Draft'),
  ];
  static const _sorts = [
    ('newest', 'Newest first'),
    ('oldest', 'Oldest first'),
    ('amount_desc', 'Amount: high to low'),
    ('amount_asc', 'Amount: low to high'),
    ('due', 'Due date: soonest'),
    ('customer', 'Customer A–Z'),
  ];

  // R13: filters and sort stay while the app is open.
  static String _lastState = 'all';
  static String _lastSort = 'newest';
  static DatePeriod _lastPeriod = DatePeriod.all;
  static String _lastCustomer = '';
  static String _lastSearch = '';

  String _filter = _lastState;
  String _sort = _lastSort;
  DatePeriod _period = _lastPeriod;
  String _customer = _lastCustomer;
  Map<String, int> _counts = const {};
  ({int count, Paise amount, Paise due})? _summary;

  @override
  String get urlTab => 'invoices';

  @override
  Map<String, String> get urlFilters => {
    'status': _filter == 'all' ? '' : _filter,
    'sort': _sort == 'newest' ? '' : _sort,
    'customer': _customer,
    ..._period.toUrl(),
  };

  @override
  void readUrlFilters(Map<String, String> params) {
    // Older addresses said "partial" and "drafts".
    final status = switch (params['status'] ?? '') {
      'partial' => 'part_paid',
      'drafts' => 'draft',
      final other => other,
    };
    _filter = _states.any((s) => s.$1 == status) ? status : 'all';
    _sort = _sorts.any((sort) => sort.$1 == params['sort'])
        ? params['sort']!
        : 'newest';
    _customer = params['customer'] ?? '';
    _period = DatePeriod.fromUrl(params);
    _remember();
  }

  void _remember() {
    _lastState = _filter;
    _lastSort = _sort;
    _lastPeriod = _period;
    _lastCustomer = _customer;
  }

  @override
  void initState() {
    super.initState();
    search.text = _lastSearch;
    initServerList();
    _syncDrafts();
  }

  @override
  void dispose() {
    _lastSearch = search.text;
    disposeServerList();
    super.dispose();
  }

  void _changed(VoidCallback change) {
    setState(change);
    _remember();
    filtersChanged();
  }

  /// Sends invoices saved offline, then shows the list again.
  Future<void> _syncDrafts() async {
    try {
      final synced = await OfflineStore.flushInvoiceDrafts();
      if (!mounted) return;
      unawaited(
        _showSyncRejections(
          context,
          'invoice_drafts',
          (item) =>
              'Invoice for ${(item['header'] as Map?)?['customer_name'] ?? 'a customer'}',
        ),
      );
      if (synced > 0) {
        await rows.refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$synced offline invoice(s) synced')),
        );
      }
    } catch (_) {
      // The list loads anyway; the drafts stay queued for the next try.
    }
  }

  @override
  Future<PageResult> fetchPage(int from, int to) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final term = _searchTerm(search.text);
    final gst = BusinessSettings.isGstRegistered.value;
    Map<String, dynamic> result;
    try {
      final reply = await Supabase.instance.client
          .rpc(
            'invoice_list',
            params: {
              'p_state': _filter,
              'p_from': _period.fromDb,
              'p_to': _period.toDb,
              'p_customer': _customer.isEmpty ? null : _customer,
              'p_term': term.isEmpty ? null : term,
              'p_with_gstin': gst,
              'p_today': DatePeriod.dbDate(today),
              'p_sort': _sort,
              'p_offset': from,
              'p_limit': to - from + 1,
            },
          )
          .timeout(const Duration(seconds: 15));
      OfflineSync.servedLocally.value = false;
      result = Map<String, dynamic>.from(reply as Map);
    } catch (error) {
      // Part O3: offline, the phone's copy with the same rules.
      final copy = OfflineSync.localFor(error);
      if (copy == null) rethrow;
      result = localInvoicePage(
        copy.rows('invoices'),
        state: _filter,
        from: _period.from,
        to: _period.to,
        customer: _customer,
        term: term,
        gst: gst,
        today: today,
        sort: _sort,
        offset: from,
        limit: to - from + 1,
      );
    }
    final counts = Map<String, dynamic>.from(result['counts'] as Map? ?? {});
    final total = (result['total'] as num?)?.toInt() ?? 0;
    if (mounted) {
      setState(() {
        _counts = {
          for (final e in counts.entries) e.key: (e.value as num).toInt(),
        };
        _summary = (
          count: total,
          amount: Paise.parse(result['amount']),
          due: Paise.parse(result['due']),
        );
      });
    }
    return PageResult([
      for (final row in (result['rows'] as List? ?? const []))
        Map<String, dynamic>.from(row as Map),
    ], total);
  }

  /// "4 unpaid invoices · ₹28,100 due", for the chips and filters chosen.
  String _summaryText() {
    final summary = _summary;
    if (summary == null) return '';
    final word = switch (_filter) {
      'unpaid' => 'unpaid ',
      'overdue' => 'overdue ',
      'part_paid' => 'part-paid ',
      'paid' => 'paid ',
      'draft' => 'draft ',
      _ => '',
    };
    final count =
        '${summary.count} $word'
        'invoice${summary.count == 1 ? '' : 's'}';
    if (_filter == 'draft') return count;
    if (summary.due.value > 0 && _filter != 'paid') {
      return '$count · ${wholeRupees(summary.due.inRupees)} due';
    }
    return '$count · ${wholeRupees(summary.amount.inRupees)}';
  }

  /// The customers to filter by: every saved customer, by name.
  Future<void> _chooseCustomer() async {
    List<String> names;
    try {
      final rows = await Supabase.instance.client
          .from('customers')
          .select('name')
          .order('name')
          .timeout(const Duration(seconds: 15));
      names = [for (final row in rows) '${row['name'] ?? ''}'.trim()];
    } catch (error) {
      final copy = OfflineSync.localFor(error);
      if (copy == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _connectionMessage(
                  error,
                  fallback: 'Unable to load customers.',
                ),
              ),
            ),
          );
        }
        return;
      }
      names = [
        for (final row in copy.rows('customers')) '${row['name'] ?? ''}'.trim(),
      ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }
    names = names.where((name) => name.isNotEmpty).toSet().toList();
    if (!mounted) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CustomerFilterSheet(names: names),
    );
    if (chosen == null || !mounted) return;
    _changed(() => _customer = chosen);
  }

  Future<void> _newInvoice() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const InvoiceBuilderPage()));
    await rows.refresh();
  }

  Future<void> _openInvoice(Map<String, dynamic> invoice) async {
    final id = invoice['id']?.toString();
    if (id == null) return;
    // C14: a draft opens where it can be finished.
    if (invoice['status'] == 'draft' && !BusinessAccess.readOnly) {
      await _editInvoice(invoice);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => InvoiceViewPage(invoiceId: id)),
    );
    if (mounted) await rows.refresh();
  }

  Future<void> _duplicateInvoice(Map<String, dynamic> invoice) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoiceBuilderPage(sourceInvoice: invoice),
      ),
    );
    await rows.refresh();
  }

  Future<void> _editInvoice(Map<String, dynamic> invoice) async {
    // A draft was never issued, so no GST warning.
    if (invoice['status'] != 'draft' &&
        (!await confirmEditInvoice(context, invoice) || !mounted)) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            InvoiceBuilderPage(sourceInvoice: invoice, editExisting: true),
      ),
    );
    await rows.refresh();
  }

  Future<void> _deleteInvoice(Map<String, dynamic> invoice) async {
    final id = invoice['id']?.toString();
    if (id == null) return;
    await deleteInvoiceWithUndo(
      context,
      invoiceId: id,
      number: invoice['invoice_number']?.toString() ?? '',
      taxInvoice: invoice['is_tax_invoice'] is bool
          ? invoice['is_tax_invoice'] as bool
          : null,
    );
  }

  Widget _row(Map<String, dynamic> invoice) {
    final readOnly = BusinessAccess.readOnly;
    return Padding(
      key: ValueKey('invoice-row-${invoice['id']}'),
      padding: const EdgeInsets.only(left: 14, right: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InvoiceListRow(
            row: invoice,
            today: DateUtils.dateOnly(DateTime.now()),
            showDueDate: true,
            onTap: () => _openInvoice(invoice),
            trailing: SizedBox(
              width: 36,
              height: 36,
              child: PopupMenuButton<String>(
                popUpAnimationStyle: Motion.menu,
                tooltip: 'Invoice actions',
                padding: EdgeInsets.zero,
                iconSize: 20,
                onSelected: (value) {
                  if (value == 'preview') {
                    _openInvoice(invoice);
                  } else if (value == 'edit') {
                    _editInvoice(invoice);
                  } else if (value == 'duplicate') {
                    _duplicateInvoice(invoice);
                  } else if (value == 'delete') {
                    _deleteInvoice(invoice);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'preview', child: Text('Preview')),
                  if (!readOnly) ...const [
                    PopupMenuItem(value: 'edit', child: Text('Edit invoice')),
                    PopupMenuItem(
                      value: 'duplicate',
                      child: Text('Duplicate invoice'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete invoice'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          WaitingFor('${invoice['id']}'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final filtered =
        hasSearch ||
        _filter != 'all' ||
        _customer.isNotEmpty ||
        _period.preset != DatePreset.all;
    final sortLabel = _sorts.firstWhere((s) => s.$1 == _sort).$2;
    final summary = _summaryText();
    return Scaffold(
      floatingActionButton: BusinessAccess.readOnly
          ? null
          : CreateButton(
              label: 'Create',
              onPressed: _newInvoice,
              collapsed: fabCollapsed,
            ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(
              title: 'Invoices',
              actions: [
                PopupMenuButton<String>(
                  key: const ValueKey('invoices-sort'),
                  tooltip: 'Sort: $sortLabel',
                  onSelected: (value) => _changed(() => _sort = value),
                  itemBuilder: (_) => [
                    const PopupMenuItem<String>(
                      enabled: false,
                      height: 32,
                      child: Text('SORT BY'),
                    ),
                    for (final (value, label) in _sorts)
                      CheckedPopupMenuItem(
                        value: value,
                        checked: value == _sort,
                        child: Text(label),
                      ),
                  ],
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sort, size: 20),
                        const SizedBox(width: 6),
                        Text(sortLabel, style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Expanded(
              child: pagedListBody(
                noun: 'invoices',
                filtered: filtered,
                pinned: [
                  _ListSearch(
                    controller: search,
                    hint: 'Search customer or invoice no.',
                    onChanged: (text) {
                      _lastSearch = text;
                      onSearchChanged(text);
                    },
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (value, label) in _states)
                        ChoiceChip(
                          key: ValueKey('invoice-state-$value'),
                          label: Text(
                            _counts.containsKey(value)
                                ? '$label ${_counts[value]}'
                                : label,
                          ),
                          selected: value == _filter,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            _changed(() => _filter = value);
                          },
                        ),
                      _ListFilterChip(
                        key: const ValueKey('invoice-dates'),
                        icon: Icons.calendar_month_outlined,
                        label: _period.preset == DatePreset.all
                            ? 'All dates'
                            : _period.preset == DatePreset.custom
                            ? _period.rangeText
                            : _period.preset.label,
                        active: _period.preset != DatePreset.all,
                        onTap: () async {
                          final chosen = await pickDatePeriod(context, _period);
                          if (chosen != null) _changed(() => _period = chosen);
                        },
                        onClear: () => _changed(() => _period = DatePeriod.all),
                        clearTooltip: 'Show all dates',
                      ),
                      _ListFilterChip(
                        key: const ValueKey('invoice-customer'),
                        icon: Icons.person_outline,
                        label: _customer.isEmpty ? 'Customer' : _customer,
                        active: _customer.isNotEmpty,
                        onTap: _chooseCustomer,
                        onClear: () => _changed(() => _customer = ''),
                        clearTooltip: 'Show all customers',
                      ),
                    ],
                  ),
                ],
                header: [
                  if (summary.isNotEmpty && rows.rows.isNotEmpty) ...[
                    Container(
                      key: const ValueKey('invoice-summary'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0x337CCBFF)
                            : SimplekColors.skyTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        summary,
                        style: inter(
                          14,
                          FontWeight.w600,
                          dark ? Colors.white : SimplekColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
                empty: EmptyState(
                  icon: Icons.receipt_long_outlined,
                  message: 'No invoices yet. Create your first invoice.',
                  actionLabel: BusinessAccess.readOnly
                      ? null
                      : 'Create invoice',
                  onAction: _newInvoice,
                ),
                noMatch: const EmptyState(
                  icon: Icons.search_off,
                  message: 'No invoices match this search or filter.',
                ),
                build: (list) => _sort == 'newest' || _sort == 'oldest'
                    ? _monthGroups(list, 'invoice_date', _row)
                    : [
                        RowGroup(children: [for (final row in list) _row(row)]),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// R13: a small filter chip with an icon and ▾ ("This month ▾",
/// "Customer ▾"); once set, a ✕ clears it.
class _ListFilterChip extends StatelessWidget {
  const _ListFilterChip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    required this.onClear,
    required this.clearTooltip,
  });
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final String clearTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colour = active
        ? (dark ? SimplekColors.sky : SimplekColors.skyText)
        : theme.colorScheme.onSurface;
    return Container(
      decoration: BoxDecoration(
        color: active
            ? (dark ? const Color(0x337CCBFF) : SimplekColors.skyTint)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active
              ? (dark ? SimplekColors.sky : SimplekColors.skyLine)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 6, active ? 4 : 10, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: colour),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        label,
                        style: inter(14, FontWeight.w600, colour),
                      ),
                    ),
                    if (!active)
                      Icon(Icons.expand_more, size: 18, color: colour),
                  ],
                ),
              ),
            ),
          ),
          if (active)
            IconButton(
              tooltip: clearTooltip,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              iconSize: 18,
              color: colour,
              onPressed: onClear,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

/// R13: pick one customer to see only their invoices.
class _CustomerFilterSheet extends StatefulWidget {
  const _CustomerFilterSheet({required this.names});
  final List<String> names;

  @override
  State<_CustomerFilterSheet> createState() => _CustomerFilterSheetState();
}

class _CustomerFilterSheetState extends State<_CustomerFilterSheet> {
  String _term = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = [
      for (final name in widget.names)
        if (name.toLowerCase().contains(_term.toLowerCase())) name,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Show invoices for',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: false,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search customers',
                ),
                onChanged: (text) => setState(() => _term = text.trim()),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        widget.names.isEmpty
                            ? 'No customers yet.'
                            : 'No customers match this search.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    )
                  : ListView.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) => ListTile(
                        title: Text(shown[index]),
                        onTap: () => Navigator.of(context).pop(shown[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class InvoiceLineItem {
  InvoiceLineItem({this.gstApplies = true, this.priceIncludesGst = false})
    : productController = TextEditingController(),
      quantityController = TextEditingController(text: '1'),
      rateController = TextEditingController(),
      gstRateController = TextEditingController(text: '0') {
    // "110" becomes "110.00" when the Rate box loses focus (C15 c).
    rateFocus.addListener(() {
      if (rateFocus.hasFocus) return;
      final text = rateController.text.trim();
      if (text.isNotEmpty &&
          double.tryParse(text.replaceAll(',', '')) != null) {
        rateController.text = rateText(text);
      }
    });
  }

  final TextEditingController productController;
  final TextEditingController quantityController;
  final TextEditingController rateController;
  final TextEditingController gstRateController;
  final quantityFocus = FocusNode();
  final rateFocus = FocusNode();
  String? productId;
  String? uqcCode;

  /// 'product' or 'service' for a saved item; null for a name typed for
  /// this document only. Picks the card's icon and colour (C15 b).
  String? productType;

  /// False for a business not registered under GST: no tax is charged.
  bool gstApplies;
  String hsn = '';

  /// The typed rate already includes GST (owner's request, 14 Dec 2026).
  /// Only counts when GST applies.
  bool priceIncludesGst;
  bool get includesGst => gstApplies && priceIncludesGst;

  double get quantity => double.tryParse(quantityController.text.trim()) ?? 0;
  Paise get rate => Paise.parse(rateController.text);
  double get gstRate =>
      gstApplies ? double.tryParse(gstRateController.text.trim()) ?? 0 : 0;

  /// This line's amounts under the rounding rule in lib/money.dart.
  LineMoney get money => LineMoney.of(
    quantity: quantityController.text,
    rate: rateController.text,
    gstRate: gstApplies ? gstRateController.text : 0,
    includesGst: includesGst,
  );
  Paise get taxableAmount => money.taxable;
  Paise get taxAmount => money.tax;
  Paise get total => money.total;

  /// Fills HSN/SAC from a product row, or a row that embeds one.
  void readProduct(Map<String, dynamic>? product) {
    if (product == null) return;
    hsn = product['hsn_sac_code']?.toString() ?? '';
    productType = product['product_type']?.toString() ?? productType;
  }

  /// Links this line to a saved product and fills its details.
  void selectProduct(Map<String, dynamic> product) {
    productId = product['id']?.toString();
    uqcCode = product['uqc_code']?.toString();
    readProduct(product);
    productController.text = product['name']?.toString() ?? '';
    // The item's own choice; an item saved before it existed follows the
    // business's setting.
    priceIncludesGst = product.containsKey('price_includes_gst')
        ? product['price_includes_gst'] == true
        : BusinessSettings.pricesIncludeGst.value;
  }

  /// Reads a saved line's own choice (lines saved before it are exclusive).
  void readLine(Map row) =>
      priceIncludesGst = row['price_includes_gst'] == true;

  /// A name used on this document only: no saved product, no HSN/SAC.
  void useFreeText(String name) {
    productId = null;
    uqcCode = null;
    productType = null;
    hsn = '';
    productController.text = name;
  }

  /// "SAC 998314 · GST 18% · ₹1,500.00" for the selected-item card.
  String get summary {
    if (productController.text.trim().isEmpty) return '';
    if (productId == null) return 'Not a saved item';
    return [
      if (gstApplies && hsn.isNotEmpty) 'HSN/SAC $hsn',
      if (gstApplies) 'GST ${percent(gstRate)}',
      includesGst
          ? '${rupees(rate.inRupees)} incl. GST'
          : rupees(rate.inRupees),
    ].join(' · ');
  }

  PdfLineItem toPdf() => PdfLineItem(
    description: productController.text.trim(),
    hsn: hsn,
    quantity: quantity,
    unit: uqcCode ?? '',
    rate: pdfRateExclGst(
      quantity: quantity,
      rate: rate.inRupees,
      taxable: taxableAmount.inRupees,
      includesGst: includesGst,
    ),
    gstRate: gstRate,
    taxable: taxableAmount.inRupees,
    tax: taxAmount.inRupees,
  );

  void dispose() {
    quantityFocus.dispose();
    rateFocus.dispose();
    productController.dispose();
    quantityController.dispose();
    rateController.dispose();
    gstRateController.dispose();
  }
}

class InvoiceBuilderPage extends StatefulWidget {
  const InvoiceBuilderPage({
    super.key,
    this.sourceInvoice,
    this.editExisting = false,
  });

  final Map<String, dynamic>? sourceInvoice;
  final bool editExisting;

  @override
  State<InvoiceBuilderPage> createState() => _InvoiceBuilderPageState();
}

class _InvoiceBuilderPageState extends State<InvoiceBuilderPage> {
  /// Lets a retry of this save find the invoice instead of creating another.
  final String _newInvoiceId = const Uuid().v4();

  final _numberController = TextEditingController();
  String? _numberError;
  String _customerAddress = '';
  String _customerSubtitle = '';
  final _formKey = GlobalKey<FormState>();
  final _customerController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _customerEmailController = TextEditingController();
  final _customerGstinController = TextEditingController();
  final _placeOfSupplyController = TextEditingController(
    text: BusinessSettings.profile.value['businessState'] ?? '',
  );
  final _termsController = TextEditingController(
    text: BusinessSettings.invoiceTerms.value,
  );
  final _descriptionController = TextEditingController();
  late DateTime _invoiceDate;
  DateTime? _dueDate;
  final List<InvoiceLineItem> _items = [
    InvoiceLineItem(
      gstApplies: BusinessSettings.isGstRegistered.value,
      priceIncludesGst: BusinessSettings.pricesIncludeGst.value,
    ),
  ];

  /// GST applies to this document: always for a registered business, and for
  /// an existing document saved with tax, so that tax is kept on edit.
  bool _usesGst = BusinessSettings.isGstRegistered.value;
  InvoiceLineItem _newItem() => InvoiceLineItem(
    gstApplies: _usesGst,
    priceIncludesGst: BusinessSettings.pricesIncludeGst.value,
  );
  bool _isSavingDraft = false;
  bool _loadingSource = false;

  bool get _isEditing => widget.sourceInvoice != null && widget.editExisting;

  /// C14: editing a draft. It can be saved as a draft again or as an
  /// invoice; one without a number gets the next number then.
  bool get _isDraft =>
      _isEditing && widget.sourceInvoice!['status']?.toString() == 'draft';
  bool get _numberless =>
      _isDraft &&
      (widget.sourceInvoice!['invoice_number']?.toString().trim() ?? '')
          .isEmpty;

  /// The number box shows the next number: a new invoice or a draft
  /// without one.
  bool get _numberFromServer => !_isEditing || _numberless;

  @override
  void initState() {
    super.initState();
    _invoiceDate = DateTime.now();
    if (_isEditing) {
      _numberController.text =
          widget.sourceInvoice!['invoice_number']?.toString() ?? '';
    }
    _dueDate = _defaultDueDate(
      _invoiceDate,
      BusinessSettings.defaultDueDay.value,
    );
    if (widget.sourceInvoice != null) _loadSourceInvoice();
    if (_numberFromServer) _suggestNumber();
    if (widget.sourceInvoice == null) {
      _markClean();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // C6: a business set up later gives the minimum first.
        if (!await ensureBusinessSetUp(context)) {
          if (mounted) Navigator.of(context).pop();
          return;
        }
        if (!mounted) return;
        // C10: a business without a PAN adds it before a new invoice.
        if (!await ensureBusinessPan(context) && mounted) {
          Navigator.of(context).pop();
          return;
        }
        if (mounted) await _offerUnfinished();
      });
    }
    // C14 c: a new invoice is kept on the device every few seconds.
    if (!_isEditing) {
      _autosave = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _keepOnDevice(),
      );
    }
  }

  Timer? _autosave;

  void _keepOnDevice() {
    if (_isDirty()) unawaited(UnfinishedInvoice.save(_formJson()));
  }

  /// Stops keeping this invoice on the device and forgets the copy: it was
  /// saved, or the user chose Discard.
  Future<void> _forgetUnfinished() async {
    _autosave?.cancel();
    _autosave = null;
    await UnfinishedInvoice.clear();
  }

  Map<String, dynamic> _formJson() => {
    'number': _keptSuggestion ? '' : _numberController.text.trim(),
    'customer': _customerController.text,
    'customerSubtitle': _customerSubtitle,
    'customerAddress': _customerAddress,
    'gstin': _customerGstinController.text,
    'placeOfSupply': _placeOfSupplyController.text,
    'phone': _customerPhoneController.text,
    'email': _customerEmailController.text,
    'invoiceDate': _invoiceDate.toIso8601String(),
    'dueDate': _dueDate?.toIso8601String(),
    'items': [
      for (final item in _items)
        {
          'productId': item.productId,
          'uqc': item.uqcCode,
          'hsn': item.hsn,
          'type': item.productType,
          'name': item.productController.text,
          'quantity': item.quantityController.text,
          'rate': item.rateController.text,
          'gst': item.gstRateController.text,
          'inclGst': item.priceIncludesGst,
        },
    ],
    'description': _descriptionController.text,
    'terms': _termsController.text,
    'savedAt': DateTime.now().toIso8601String(),
  };

  /// "You have an unfinished invoice for {customer} ({n} items)."
  Future<void> _offerUnfinished() async {
    final form = await UnfinishedInvoice.load();
    if (form == null || !mounted) return;
    final carryOn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: const Text('Unfinished invoice'),
        content: Text(UnfinishedInvoice.sentence(form)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Discard'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (carryOn == true) {
      _restore(form);
    } else {
      await UnfinishedInvoice.clear();
    }
  }

  void _restore(Map<String, dynamic> form) {
    String text(String key) => form[key]?.toString() ?? '';
    setState(() {
      if (text('number').isNotEmpty) _numberController.text = text('number');
      _customerController.text = text('customer');
      _customerSubtitle = text('customerSubtitle');
      _customerAddress = text('customerAddress');
      _customerGstinController.text = text('gstin');
      if (text('placeOfSupply').isNotEmpty) {
        _placeOfSupplyController.text = text('placeOfSupply');
      }
      _customerPhoneController.text = text('phone');
      _customerEmailController.text = text('email');
      _invoiceDate = DateTime.tryParse(text('invoiceDate')) ?? _invoiceDate;
      _dueDate = DateTime.tryParse(text('dueDate')) ?? _dueDate;
      final rows = (form['items'] as List? ?? const []).cast<Map>();
      if (rows.isNotEmpty) {
        for (final item in _items) {
          item.dispose();
        }
        _items
          ..clear()
          ..addAll([
            for (final row in rows)
              _newItem()
                ..productId = row['productId']?.toString()
                ..uqcCode = row['uqc']?.toString()
                ..hsn = row['hsn']?.toString() ?? ''
                ..productType = row['type']?.toString()
                ..productController.text = row['name']?.toString() ?? ''
                ..quantityController.text = row['quantity']?.toString() ?? '1'
                ..rateController.text = row['rate']?.toString() ?? ''
                ..gstRateController.text = row['gst']?.toString() ?? '0'
                ..priceIncludesGst = row['inclGst'] == true,
          ]);
      }
      _descriptionController.text = text('description');
      if (form.containsKey('terms')) _termsController.text = text('terms');
    });
  }

  /// C14 a: the form as it was when it opened, to tell whether anything
  /// was entered or changed since.
  String? _baseline;

  void _markClean() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _baseline = _snapshot();
  });

  String _snapshot() => [
    _keptSuggestion ? '' : _numberController.text.trim(),
    _customerController.text,
    _customerGstinController.text,
    _placeOfSupplyController.text,
    _customerPhoneController.text,
    _customerEmailController.text,
    _invoiceDate.toIso8601String(),
    _dueDate?.toIso8601String() ?? '',
    for (final item in _items) ...[
      item.productController.text,
      item.quantityController.text,
      item.rateController.text,
      item.gstRateController.text,
      '${item.priceIncludesGst}',
    ],
    _descriptionController.text,
    _termsController.text,
  ].join('\u0001');

  bool _isDirty() => _baseline != null && _snapshot() != _baseline;

  /// C13: the number the next save will take, shown in the box.
  String? _suggestedNumber;

  String get _invoicePrefix =>
      BusinessSettings.profile.value['invoicePrefix'] ?? 'INV';

  bool get _keptSuggestion =>
      _suggestedNumber != null &&
      _numberController.text.trim().toUpperCase() ==
          _suggestedNumber!.toUpperCase();

  Future<void> _suggestNumber() async {
    final next = await previewDocumentNumber(
      'invoice',
      _invoicePrefix,
      _invoiceDate,
    );
    if (!mounted || next == null) return;
    final current = _numberController.text.trim();
    if (current.isNotEmpty && !_keptSuggestion) return; // typed by the user
    setState(() {
      _numberController.text = next;
      _suggestedNumber = next;
    });
    if (isDeviceSeriesNumber(next)) {
      unawaited(DeviceSeries.showNoticeOnce(context, next));
    }
  }

  Future<void> _pickCustomer() async {
    final result = await _showRecordPicker(context, _customerPickerSource());
    if (result == null || !mounted) return;
    if (result.record != null) {
      _selectInvoiceCustomer(result.record!);
    } else {
      setState(() {
        _customerController.text = result.freeText!;
        _customerSubtitle = 'Not saved in Customers';
        _customerAddress = '';
        _customerPhoneController.clear();
        _customerEmailController.clear();
        _customerGstinController.clear();
      });
    }
  }

  void _selectInvoiceCustomer(Map<String, dynamic> selected) {
    setState(() {
      _customerAddress = selected['address']?.toString() ?? '';
      _customerController.text = selected['name']?.toString() ?? '';
      _customerSubtitle = _customerDetails(selected);
      _customerPhoneController.text = selected['phone']?.toString() ?? '';
      _customerEmailController.text = selected['email']?.toString() ?? '';
      _customerGstinController.text = _usesGst
          ? selected['gstin']?.toString() ?? ''
          : '';
      if (_usesGst) {
        _placeOfSupplyController.text = placeOfSupplyFor(
          customerGstin: _customerGstinController.text,
          customerState: selected['state']?.toString() ?? '',
          businessState: BusinessSettings.profile.value['businessState'] ?? '',
        );
      }
    });
  }

  Future<void> _pickProduct(InvoiceLineItem item) async {
    final result = await _showRecordPicker(
      context,
      _productPickerSource(),
      initialQuery: item.productId == null ? item.productController.text : '',
    );
    if (result == null || !mounted) return;
    if (result.record != null) {
      await _selectInvoiceProduct(item, result.record!);
    } else {
      setState(() => item.useFreeText(result.freeText!));
    }
    if (mounted) item.quantityFocus.requestFocus();
  }

  Future<void> _selectInvoiceProduct(
    InvoiceLineItem item,
    Map<String, dynamic> selected,
  ) async {
    final catalogPrice = selected['selling_price'];
    num? lastSellingPrice;
    bool? lastIncludesGst;
    final productId = selected['id']?.toString();
    if (productId != null) {
      try {
        final history = await Supabase.instance.client
            .from('invoice_items')
            .select(
              'unit_price, price_includes_gst, invoices!inner(invoice_date)',
            )
            .eq('product_id', productId)
            .order(
              'invoice_date',
              referencedTable: 'invoices',
              ascending: false,
            )
            .limit(1)
            .maybeSingle();
        lastSellingPrice = history?['unit_price'] as num?;
        if (history != null) {
          lastIncludesGst = history['price_includes_gst'] == true;
        }
      } catch (_) {
        // Use the catalogue price when invoice history is unavailable.
      }
    }
    if (!mounted) return;
    setState(() {
      item.selectProduct(selected);
      // The last price charged keeps the way it was entered.
      if (lastSellingPrice != null && lastIncludesGst != null) {
        item.priceIncludesGst = lastIncludesGst;
      }
      final suggestedPrice = lastSellingPrice ?? catalogPrice;
      if (suggestedPrice != null) {
        item.rateController.text = rateText(suggestedPrice);
      }
      if (selected['gst_rate'] != null) {
        item.gstRateController.text = selected['gst_rate'].toString();
      }
    });
  }

  Future<void> _loadSourceInvoice() async {
    setState(() => _loadingSource = true);
    try {
      final source = widget.sourceInvoice!;
      _customerController.text = source['customer_name']?.toString() ?? '';
      final contacts = await Supabase.instance.client
          .from('customers')
          .select('phone, email, address')
          .eq('name', _customerController.text)
          .limit(2);
      if (!mounted) return;
      if (contacts.length == 1) {
        _customerAddress = contacts.first['address']?.toString() ?? '';
        _customerPhoneController.text =
            contacts.first['phone']?.toString() ?? '';
        _customerEmailController.text =
            contacts.first['email']?.toString() ?? '';
      }
      _customerSubtitle = _customerPhoneController.text;
      _customerGstinController.text =
          source['customer_gstin']?.toString() ?? '';
      _placeOfSupplyController.text =
          source['place_of_supply']?.toString() ??
          BusinessSettings.profile.value['businessState'] ??
          '';
      _termsController.text =
          source['terms']?.toString() ?? BusinessSettings.invoiceTerms.value;
      _descriptionController.text = source['description']?.toString() ?? '';
      if (_isEditing) {
        _invoiceDate =
            DateTime.tryParse(source['invoice_date']?.toString() ?? '') ??
            _invoiceDate;
        _dueDate = DateTime.tryParse(source['due_date']?.toString() ?? '');
      }
      final rows = await documentItems('invoices', '${source['id']}');
      if (_isEditing) {
        // Part G: an invoice keeps the kind it was made as; an old plain
        // invoice stays plain after the business switched to GST.
        final saved = source['is_tax_invoice'];
        _usesGst = saved is bool
            ? saved
            : BusinessSettings.isGstRegistered.value ||
                  List<Map<String, dynamic>>.from(
                    rows,
                  ).any((row) => (num.tryParse('${row['gst_rate']}') ?? 0) > 0);
      }
      for (final item in _items) {
        item.dispose();
      }
      _items.clear();
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final item = _newItem();
        item.productId = row['product_id']?.toString();
        item.readProduct(row['products'] as Map<String, dynamic>?);
        item.uqcCode = row['uqc_code']?.toString();
        item.productController.text = row['item_name']?.toString() ?? '';
        item.quantityController.text = row['quantity']?.toString() ?? '1';
        item.rateController.text = rateText(row['unit_price']);
        item.gstRateController.text = row['gst_rate']?.toString() ?? '0';
        item.readLine(row);
        _items.add(item);
      }
      if (_items.isEmpty) _items.add(_newItem());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to load invoice: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loadingSource = false);
        _markClean();
      }
    }
  }

  DateTime? _defaultDueDate(DateTime invoiceDate, int? dueDay) {
    if (dueDay == null) return null;
    return DateUtils.dateOnly(invoiceDate).add(Duration(days: dueDay));
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _numberController.dispose();
    _customerController.dispose();
    _customerPhoneController.dispose();
    _customerEmailController.dispose();
    _customerGstinController.dispose();
    _placeOfSupplyController.dispose();
    _termsController.dispose();
    _descriptionController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  DocumentMoney get _money => DocumentMoney([
    for (final item in _items) item.money,
  ], intraState: _isIntraState);
  Paise get _subtotal => _money.subtotal;
  Paise get _taxTotal => _money.tax;
  Paise get _exactTotal => _money.exactTotal;

  /// Rounded to the nearest rupee; the difference shows as Round off.
  Paise get _grandTotal => _money.payable;

  /// CGST + SGST when the place of supply is the business's state, compared
  /// by GST state code (BUILD-STANDARDS 8.1); IGST otherwise.
  bool get _isIntraState =>
      _placeOfSupplyController.text.trim().isEmpty ||
      sameGstState(
        _placeOfSupplyController.text,
        BusinessSettings.profile.value['businessState'] ?? '',
      );
  Paise get _cgstTotal => _money.cgst;
  Paise get _sgstTotal => _money.sgst;
  Paise get _igstTotal => _money.igst;

  String _dateForDatabase(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// The fields of this invoice the server accepts. Status, balance and paid
  /// amount are always decided by the server.
  Map<String, dynamic> _invoiceHeaderPayload() => {
    'invoice_number':
        _numberFromServer &&
            _keptSuggestion &&
            !isDeviceSeriesNumber(_suggestedNumber)
        ? ''
        : _numberController.text.trim().toUpperCase(),
    'customer_name': _customerController.text.trim(),
    'customer_gstin': _usesGst
        ? _customerGstinController.text.trim().toUpperCase()
        : '',
    'invoice_date': _dateForDatabase(_invoiceDate),
    'due_date': _dueDate == null ? null : _dateForDatabase(_dueDate!),
    'subtotal': _subtotal.inRupees,
    'tax_amount': _taxTotal.inRupees,
    'total_amount': _grandTotal.inRupees,
    'terms': _termsController.text.trim(),
    'place_of_supply': _usesGst ? _placeOfSupplyController.text.trim() : '',
    'tax_type': _taxTotal.isZero
        ? 'none'
        : (_isIntraState ? 'cgst_sgst' : 'igst'),
    'cgst_amount': _cgstTotal.inRupees,
    'sgst_amount': _sgstTotal.inRupees,
    'igst_amount': _igstTotal.inRupees,
    // Tells save_invoice these amounts follow the paise rounding rule, so it
    // checks them strictly (older app versions are recalculated instead).
    'money_rule': moneyRuleVersion,
  };

  List<Map<String, dynamic>> _invoiceItemsPayload() => _items
      .map(
        (item) => <String, dynamic>{
          'product_id': item.productId,
          'item_name': item.productController.text.trim(),
          'quantity': item.quantity,
          'uqc_code': item.uqcCode,
          'unit_price': item.rate.inRupees,
          'price_includes_gst': item.includesGst,
          'taxable_amount': item.taxableAmount.inRupees,
          'gst_rate': item.gstRate,
          'tax_amount': item.taxAmount.inRupees,
          'cgst_amount': item.money.cgst(intraState: _isIntraState).inRupees,
          'sgst_amount': item.money.sgst(intraState: _isIntraState).inRupees,
          'igst_amount': item.money.igst(intraState: _isIntraState).inRupees,
          'total_amount': item.total.inRupees,
        },
      )
      .toList();

  Future<void> _saveDraft({
    required bool openPreview,
    bool asDraft = false,
  }) async {
    if (_isSavingDraft) return;
    if (!_formKey.currentState!.validate()) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your session has expired. Please sign in again.'),
        ),
      );
      return;
    }
    setState(() {
      _isSavingDraft = true;
      _numberError = null;
    });
    var saved = false;
    String savedNumber = 'Pending sync';
    final kept = _numberFromServer && _keptSuggestion;
    final suggested = _suggestedNumber;
    final invoiceId =
        '${_isEditing ? widget.sourceInvoice!['id'] : _newInvoiceId}';
    final header = _invoiceHeaderPayload();
    final items = _invoiceItemsPayload();
    final prefix = BusinessSettings.profile.value['invoicePrefix'] ?? 'INV';
    final description = _descriptionController.text.trim();
    try {
      Map<String, dynamic> invoice;
      var onPhone = false;
      try {
        _queueIfWaiting(invoiceId);
        if (!asDraft &&
            (!_isEditing || _isDraft) &&
            isDeviceSeriesNumber(header['invoice_number']?.toString())) {
          await checkPlanLimitBeforePhoneInvoice();
        }
        invoice = Map<String, dynamic>.from(
          await Supabase.instance.client.rpc(
                'save_invoice',
                params: {
                  'p_invoice_id': invoiceId,
                  'p_header': header,
                  'p_items': items,
                  'p_is_edit': _isEditing,
                  'p_number_prefix': prefix,
                  'p_description': description,
                  if (asDraft) 'p_as_draft': true,
                },
              )
              as Map,
        );
      } catch (error) {
        // Part O4: offline, saved on the phone with its own number and
        // uploaded later.
        final local = _keepOnPhone(error)
            ? await OfflineWrites.saveInvoice(
                id: invoiceId,
                header: header,
                items: [
                  for (final item in items) Map<String, dynamic>.from(item),
                ],
                isEdit: _isEditing,
                prefix: prefix,
                description: description,
                asDraft: asDraft,
              )
            : null;
        if (local == null) rethrow;
        invoice = local;
        onPhone = true;
      }
      final invoiceNumber = invoice['invoice_number']?.toString() ?? 'Draft';
      unawaited(DeviceSeries.used('invoice', invoiceNumber, _invoiceDate));
      OfflineSync.pullSoon();
      invoiceChanges.value++;
      if (!mounted) return;
      // A firmer buzz for a finished task (app-feel rule 4, 13 Dec 2026).
      unawaited(HapticFeedback.mediumImpact());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            onPhone
                ? '${asDraft ? 'Draft' : 'Invoice ${invoice['invoice_number'] ?? ''}'} saved on this phone. '
                      "It uploads by itself when you're back online."
                : asDraft
                ? 'Draft saved. It gets its number when you save it as an invoice.'
                : _isEditing && !_isDraft
                ? 'Invoice $invoiceNumber updated successfully'
                : kept && suggested != null && invoiceNumber != suggested
                ? numberTakenMessage(suggested, invoiceNumber, 'invoice')
                : 'Invoice $invoiceNumber saved successfully',
          ),
        ),
      );
      saved = true;
      savedNumber = invoiceNumber;
      if (!_isEditing) unawaited(_forgetUnfinished());
    } catch (e) {
      if (_isOfflineError(e)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No internet connection. The invoice is not saved yet. '
                'Keep this screen open, connect, and save again.',
              ),
            ),
          );
        }
      } else if (mounted && isPlanLimitError(e)) {
        // Super admin S4: at the plan limit while limits are enforced.
        await showPlanLimitDialog(
          context,
          e is PostgrestException ? e.message : '$e',
        );
      } else if (mounted) {
        String? next;
        if (e is PostgrestException && e.code == '23505') {
          setState(
            () => _numberError =
                'This invoice number is already used. Please use a different number.',
          );
          if (!_isEditing) {
            // Part O2: never offer this phone-series number again.
            await DeviceSeries.used(
              'invoice',
              _numberController.text,
              _invoiceDate,
            );
            next = await previewDocumentNumber(
              'invoice',
              _invoicePrefix,
              _invoiceDate,
            );
          }
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_numberError ?? 'Unable to save invoice: $e'),
            backgroundColor: _numberError == null ? null : Colors.red.shade800,
            action: next == null
                ? null
                : SnackBarAction(
                    label: 'Use $next',
                    textColor: Colors.white,
                    onPressed: () => setState(() {
                      _numberController.text = next!;
                      _suggestedNumber = next;
                      _numberError = null;
                    }),
                  ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingDraft = false);
    }
    if (!saved || !mounted) return;
    if (openPreview && !asDraft) {
      final addNew = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => InvoicePreviewPage(
            invoiceNumber: savedNumber,
            balanceDue: () {
              final balance =
                  _grandTotal -
                  Paise.parse(
                    _isEditing ? widget.sourceInvoice!['paid_amount'] : 0,
                  );
              return balance.isNegative ? 0.0 : balance.inRupees;
            }(),
            total: _grandTotal.inRupees,
            gstDocument: _usesGst,
            customerName: _customerController.text.trim(),
            customerAddress: _customerAddress,
            customerGstin: _usesGst ? _customerGstinController.text.trim() : '',
            customerPhone: _customerPhoneController.text.trim(),
            customerEmail: _customerEmailController.text.trim(),
            placeOfSupply: _usesGst ? _placeOfSupplyController.text.trim() : '',
            invoiceDate: _invoiceDate,
            dueDate: _dueDate,
            terms: _termsController.text.trim(),
            description: _descriptionController.text.trim(),
            items: _items,
          ),
        ),
      );
      if (!mounted) return;
      if (addNew == true) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const InvoiceBuilderPage()),
        );
        return;
      }
    }
    _returnToDashboard(context);
  }

  Future<void> _pickDate({required bool isDueDate}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isDueDate ? (_dueDate ?? _invoiceDate) : _invoiceDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (isDueDate) {
        _dueDate = selected;
      } else {
        _invoiceDate = selected;
      }
    });
    // A date in another financial year has its own series.
    if (!isDueDate && _numberFromServer) _suggestNumber();
  }

  Future<void> _addCustomer() async {
    final saved = await _showCustomerForm(context);
    if (saved != null && mounted) _selectInvoiceCustomer(saved);
  }

  void _addItem() => setState(() => _items.add(_newItem()));

  void _removeItem(int index) {
    if (_items.length == 1) return;
    setState(() {
      final item = _items.removeAt(index);
      item.dispose();
    });
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: _isDirty,
    onSaveDraft: !_isEditing || _isDraft
        ? () => _saveDraft(openPreview: false, asDraft: true)
        : null,
    onDiscard: _isEditing ? null : _forgetUnfinished,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    return Scaffold(
      appBar: _simplekAppBar(
        context,
        _isDraft
            ? 'Edit draft'
            : _isEditing
            ? 'Edit invoice'
            : widget.sourceInvoice == null
            ? 'New invoice'
            : 'Duplicate invoice',
        subtitle: _isEditing && !_numberless ? _numberController.text : null,
      ),
      bottomNavigationBar: DesignSettings.modern.value && !_loadingSource
          ? DocumentSaveBar(
              saving: _isSavingDraft,
              onClose: () => _saveDraft(openPreview: false),
              onNext: () => _saveDraft(openPreview: true),
              onDraft: !_isEditing || _isDraft
                  ? () => _saveDraft(openPreview: false, asDraft: true)
                  : null,
            )
          : null,
      body: _loadingSource
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: _formPadding(context),
                children: [
                  if (_isEditing &&
                      !_usesGst &&
                      BusinessSettings.isGstRegistered.value) ...[
                    const PlainInvoiceNote(),
                    const SizedBox(height: 12),
                  ],
                  LabeledField(
                    label: 'Invoice number',
                    optional: _suggestedNumber == null,
                    child: TextFormField(
                      controller: _numberController,
                      enabled: !_isSavingDraft,
                      validator: validateDocumentNumber,
                      decoration: InputDecoration(errorText: _numberError),
                      onChanged: (_) => setState(() => _numberError = null),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _PickedRecordField(
                    label: 'Customer',
                    placeholder: 'Choose a customer',
                    title: _customerController.text,
                    subtitle: _customerSubtitle,
                    icon: Icons.person_outline,
                    emptyError: 'Choose a customer',
                    onPick: _pickCustomer,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _addCustomer,
                      icon: const Icon(Icons.person_add_outlined),
                      label: const Text('Add new customer'),
                    ),
                  ),
                  if (_usesGst) ...[
                    const SizedBox(height: 12),
                    _labeledText(
                      _customerGstinController,
                      'Customer GSTIN',
                      optional: true,
                      hint: '15 characters',
                      inputFormatters: upperCaseCodeFormatters(15),
                      validator: (value) => gstinError(value),
                      onChanged: (value) {
                        final state = _gstinState(value);
                        if (state != null) {
                          setState(() => _placeOfSupplyController.text = state);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    SearchableStateField(
                      label: 'Place of supply',
                      required: true,
                      value: _placeOfSupplyController.text,
                      onChanged: (state) => setState(
                        () => _placeOfSupplyController.text = state ?? '',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Place of supply is required'
                          : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  LabeledField(
                    label: 'WhatsApp number',
                    optional: true,
                    child: TextFormField(
                      controller: _customerPhoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LabeledField(
                    label: 'Email',
                    optional: true,
                    child: TextFormField(
                      controller: _customerEmailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _DatePair(
                    first: _DateField(
                      label: 'Invoice date',
                      date: _invoiceDate,
                      onTap: () => _pickDate(isDueDate: false),
                    ),
                    second: _DateField(
                      label: 'Due date',
                      date: _dueDate,
                      emptyText: 'No due date',
                      onTap: () => _pickDate(isDueDate: true),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Items',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addItem,
                        icon: const Icon(Icons.add),
                        label: const Text('Add item'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...List.generate(_items.length, _buildItemRow),
                  OutlinedButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(Icons.add),
                    label: const Text('Add another item'),
                  ),
                  const SizedBox(height: 16),
                  _DescriptionField(controller: _descriptionController),
                  const SizedBox(height: 16),
                  _TotalsCard(
                    taxable: _subtotal,
                    cgst: _cgstTotal,
                    sgst: _sgstTotal,
                    igst: _igstTotal,
                    usesGst: _usesGst,
                    intraState: _isIntraState,
                    exactTotal: _exactTotal,
                    total: _grandTotal,
                    totalLabel: 'Total payable',
                  ),
                  const SizedBox(height: 16),
                  DesignSettings.modern.value
                      ? EditableTerms(controller: _termsController)
                      : LabeledField(
                          label: 'Terms and conditions',
                          optional: true,
                          child: TextField(
                            controller: _termsController,
                            minLines: 3,
                            maxLines: 6,
                            decoration: const InputDecoration(
                              helperText:
                                  'Prefilled from Business Settings. Editable for this invoice.',
                            ),
                          ),
                        ),
                  const SizedBox(height: 24),
                  if (!DesignSettings.modern.value)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isSavingDraft
                                ? null
                                : () => _saveDraft(openPreview: false),
                            icon: const Icon(Icons.close_outlined),
                            label: const Text('Save & Close'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isSavingDraft
                                ? null
                                : () => _saveDraft(openPreview: true),
                            icon: _isSavingDraft
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.arrow_forward_outlined),
                            label: Text(
                              _isSavingDraft ? 'Saving...' : 'Save & Next',
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildItemRow(int index) {
    final item = _items[index];
    return _LineItemCard(
      item: item,
      index: index,
      usesGst: _usesGst,
      onPick: () => _pickProduct(item),
      onChanged: () => setState(() {}),
      onRemove: _items.length > 1 ? () => _removeItem(index) : null,
    );
  }
}

class _SavedDocumentPreview extends StatelessWidget {
  const _SavedDocumentPreview({
    required this.buildPdf,
    required this.addNewLabel,
    required this.onAddNew,
  });
  final Future<Uint8List> Function(PdfPageFormat) buildPdf;
  final String addNewLabel;
  final VoidCallback onAddNew;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: PdfPreview(
          build: buildPdf,
          useActions: false,
          canDebug: false,
          canChangePageFormat: false,
          canChangeOrientation: false,
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onAddNew,
            icon: const Icon(Icons.add),
            label: Text(addNewLabel),
          ),
        ),
      ),
      SizedBox(
        width: double.infinity,
        child: TextButton.icon(
          onPressed: () async {
            try {
              await Printing.layoutPdf(onLayout: buildPdf);
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Unable to print: $error')),
                );
              }
            }
          },
          icon: const Icon(Icons.print),
          label: const Text('Print'),
        ),
      ),
    ],
  );
}

/// What the Invoice view screen shows and can do for a saved invoice.
class InvoiceViewActions {
  const InvoiceViewActions({
    required this.status,
    required this.total,
    required this.paid,
    this.dueDate,
    this.onEdit,
    this.onDuplicate,
    this.onRecordPayment,
    this.onDelete,
  });
  final String status;
  final double total;
  final double paid;
  final DateTime? dueDate;
  final Future<void> Function()? onEdit;
  final Future<void> Function()? onDuplicate;
  final Future<void> Function()? onRecordPayment;
  final Future<void> Function()? onDelete;
  double get balance => total - paid < 0 ? 0 : total - paid;
}

/// Opens a saved invoice by id: its PDF, payment summary and every action.
class InvoiceViewPage extends StatefulWidget {
  const InvoiceViewPage({super.key, required this.invoiceId});
  final String invoiceId;

  @override
  State<InvoiceViewPage> createState() => _InvoiceViewPageState();
}

class _InvoiceViewPageState extends State<InvoiceViewPage> {
  Map<String, dynamic>? _invoice;
  List<InvoiceLineItem> _items = [];
  Map<String, dynamic> _contact = const {};
  String? _error;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  static double _num(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  Future<void> _load() async {
    final client = Supabase.instance.client;
    try {
      Map<String, dynamic> invoice;
      List<Object?> results;
      try {
        invoice = await client
            .from('invoices')
            .select()
            .eq('id', widget.invoiceId)
            .single();
        results = await Future.wait([
          client
              .from('invoice_items')
              .select(
                'product_id, item_name, quantity, uqc_code, unit_price, price_includes_gst, '
                'gst_rate, products(hsn_sac_code, product_type)',
              )
              .eq('invoice_id', widget.invoiceId),
          client
              .from('customers')
              .select('phone, email, address')
              .eq('name', invoice['customer_name'] ?? '')
              .limit(1),
        ]);
      } catch (error) {
        // Part O3: offline, the invoice from the phone's copy.
        final copy = OfflineSync.localFor(error);
        final local = copy?.byId('invoices', widget.invoiceId);
        if (copy == null || local == null) rethrow;
        invoice = Map<String, dynamic>.from(local)..remove('items');
        results = [
          [
            for (final item in (local['items'] as List? ?? const []))
              {
                ...Map<String, dynamic>.from(item as Map),
                'products': copy.byId('products', '${item['product_id']}'),
              },
          ],
          [
            for (final customer in copy.rows('customers'))
              if (customer['name'] == invoice['customer_name']) customer,
          ].take(1).toList(),
        ];
      }
      final items = [
        for (final row in List<Map<String, dynamic>>.from(results[0] as List))
          InvoiceLineItem()
            ..productId = row['product_id']?.toString()
            ..uqcCode = row['uqc_code']?.toString()
            ..readProduct(row['products'] as Map<String, dynamic>?)
            ..productController.text = row['item_name']?.toString() ?? ''
            ..quantityController.text = _num(row['quantity']).toString()
            ..rateController.text = rateText(row['unit_price'])
            ..gstRateController.text = _num(row['gst_rate']).toString()
            ..readLine(row),
      ];
      final contacts = List<Map<String, dynamic>>.from(results[1] as List);
      if (!mounted) {
        for (final item in items) {
          item.dispose();
        }
        return;
      }
      final old = _items;
      setState(() {
        _invoice = invoice;
        _items = items;
        _contact = contacts.isEmpty ? const {} : contacts.first;
        _error = null;
        _version++;
      });
      for (final item in old) {
        item.dispose();
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _connectionMessage(
            error,
            fallback: 'Unable to open this invoice.',
          ),
        );
      }
    }
  }

  Future<void> _then(Widget page) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
    invoiceChanges.value++;
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;
    if (invoice == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Invoice')),
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
        ),
      );
    }
    final total = _num(invoice['total_amount']);
    final paid = _num(invoice['paid_amount']);
    final readOnly = BusinessAccess.readOnly;
    final gst = savedDocumentIsGst(invoice);
    return InvoicePreviewPage(
      key: ValueKey(_version),
      invoiceNumber: invoiceNumberOrDraft(invoice),
      customerName: invoice['customer_name']?.toString() ?? '',
      customerAddress: _contact['address']?.toString() ?? '',
      customerGstin: invoice['customer_gstin']?.toString() ?? '',
      customerPhone: _contact['phone']?.toString() ?? '',
      customerEmail: _contact['email']?.toString() ?? '',
      placeOfSupply: invoice['place_of_supply']?.toString() ?? '',
      invoiceDate: parseStoredDate(invoice['invoice_date']) ?? DateTime.now(),
      dueDate: parseStoredDate(invoice['due_date']),
      terms: invoice['terms']?.toString() ?? '',
      description: invoice['description']?.toString() ?? '',
      items: _items,
      balanceDue: _num(invoice['balance_amount']),
      total: total,
      paid: paid,
      gstDocument: gst,
      view: InvoiceViewActions(
        status: invoice['status']?.toString() ?? 'sent',
        total: total,
        paid: paid,
        dueDate: parseStoredDate(invoice['due_date']),
        onEdit: readOnly
            ? null
            : () async {
                if (!await confirmEditInvoice(context, invoice) || !mounted) {
                  return;
                }
                await _then(
                  InvoiceBuilderPage(
                    sourceInvoice: invoice,
                    editExisting: true,
                  ),
                );
              },
        onDelete: readOnly
            ? null
            : () async {
                final deleted = await deleteInvoiceWithUndo(
                  context,
                  invoiceId: widget.invoiceId,
                  number: invoice['invoice_number']?.toString() ?? '',
                  taxInvoice: gst,
                );
                if (deleted && context.mounted) Navigator.of(context).pop();
              },
        onDuplicate: readOnly
            ? null
            : () => _then(InvoiceBuilderPage(sourceInvoice: invoice)),
        onRecordPayment: readOnly || _num(invoice['balance_amount']) <= 0
            ? null
            : () => _then(PaymentsPage(initialInvoiceId: widget.invoiceId)),
      ),
    );
  }
}

/// One row in the invoice or quotation list, in the Home "Recent" style.
class _DocumentRow extends StatelessWidget {
  const _DocumentRow({
    super.key,
    required this.title,
    required this.number,
    required this.date,
    required this.amount,
    this.status,
    required this.onTap,
    this.menu,
    this.waitingId,
  });

  /// Part O5: the document's id, for the "Waiting" mark until it uploads.
  final String? waitingId;
  final String title;
  final String number;
  final DateTime? date;
  final double amount;
  final String? status;
  final VoidCallback onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = title.trim();
    return ListRowTile(
      title: name.isEmpty ? 'Customer' : name,
      subtitle: [
        if (number.isNotEmpty) number,
        if (date != null) screenDate(date),
      ].join(' · '),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                rupees(amount),
                maxLines: 1,
                style: inter(
                  15.5,
                  FontWeight.w700,
                  theme.colorScheme.onSurface,
                ),
              ),
              if (status != null) ...[
                const SizedBox(height: 5),
                StatusChip(status!),
              ],
              if (waitingId != null) WaitingFor(waitingId!),
            ],
          ),
          ?menu,
        ],
      ),
    );
  }
}

/// Rows grouped under month headings ("NOVEMBER 2026"), newest first.
List<Widget> _monthGroups(
  List<Map<String, dynamic>> rows,
  String dateField,
  Widget Function(Map<String, dynamic> row) build,
) {
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final row in rows) {
    final date = parseStoredDate(row[dateField]);
    groups
        .putIfAbsent(date == null ? 'NO DATE' : monthHeading(date), () => [])
        .add(row);
  }
  return [
    for (final entry in groups.entries) ...[
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: SectionLabel(entry.key, muted: true),
      ),
      RowGroup(children: [for (final row in entry.value) build(row)]),
      const SizedBox(height: 8),
    ],
  ];
}

/// The "All / Unpaid / Partial / Paid" style filter chips.
class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.options,
    required this.selected,
    required this.onSelected,
  });
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final option in options) ...[
          ChoiceChip(
            label: Text(option),
            selected: option == selected,
            showCheckmark: false,
            onSelected: (_) {
              HapticFeedback.selectionClick();
              onSelected(option);
            },
          ),
          const SizedBox(width: 8),
        ],
      ],
    ),
  );
}

/// The search box at the top of a list.
class _ListSearch extends StatelessWidget {
  const _ListSearch({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    style: const TextStyle(fontSize: 16),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.clear),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}

/// A list page's title row: Fraunces title and square action buttons.
class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, this.actions = const []});
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
    child: Row(
      children: [
        if (Navigator.of(context).canPop()) ...[
          SquareIconButton(
            icon: Icons.arrow_back,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        for (final action in actions) ...[const SizedBox(width: 8), action],
      ],
    ),
  );
}

/// The message shown when a list can't load, with Try again.
Widget _loadError(String message, VoidCallback retry) => Padding(
  padding: const EdgeInsets.all(16),
  child: SectionCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      children: [
        const IconTile(Icons.cloud_off_outlined, size: 52),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  ),
);

class InvoicePreviewPage extends StatefulWidget {
  const InvoicePreviewPage({
    super.key,
    required this.customerName,
    required this.customerPhone,
    required this.customerEmail,
    required this.placeOfSupply,
    required this.invoiceDate,
    required this.dueDate,
    required this.terms,
    required this.items,
    required this.invoiceNumber,
    required this.balanceDue,
    this.previewProfile,
    this.customerAddress = '',
    this.customerGstin = '',
    this.total,
    this.paid,
    this.gstDocument,
    this.view,
    this.description = '',
  });

  final String customerName;
  final String description;
  final String customerAddress;
  final String customerGstin;
  final String customerPhone;
  final String customerEmail;
  final String placeOfSupply;
  final DateTime invoiceDate;
  final DateTime? dueDate;
  final String terms;
  final List<InvoiceLineItem> items;
  final String invoiceNumber;
  final double balanceDue;
  final Map<String, String>? previewProfile;

  /// The saved total. Defaults to the items' total rounded to the rupee.
  final double? total;

  /// Amount already received. Defaults to total minus [balanceDue].
  final double? paid;

  /// Whether this is a GST document. Defaults to the business setting, or
  /// true when any item carries tax.
  final bool? gstDocument;

  /// Set for a saved invoice opened from a list: shows its status, payment
  /// summary and actions instead of the after-save buttons.
  final InvoiceViewActions? view;

  @override
  State<InvoicePreviewPage> createState() => _InvoicePreviewPageState();
}

class InvoicePdfRenderer {
  InvoicePdfRenderer(this.widget);
  final InvoicePreviewPage widget;
  Map<String, String> get _profile =>
      widget.previewProfile ?? BusinessSettings.profile.value;

  Future<Uint8List> build(PdfPageFormat format) {
    final items = [for (final item in widget.items) item.toPdf()];
    final exact = Paise.sum(
      items.map((item) => Paise.parse(item.taxable) + Paise.parse(item.tax)),
    );
    final total = widget.total ?? exact.roundedToRupee().inRupees;
    final paid = widget.paid ?? (total - widget.balanceDue).clamp(0, total);
    final gst =
        widget.gstDocument ??
        (BusinessSettings.isGstRegistered.value ||
            items.any((item) => item.tax > 0));
    return buildDocumentPdf(
      PdfDocumentData(
        kind: PdfDocumentKind.invoice,
        number: widget.invoiceNumber,
        date: widget.invoiceDate,
        secondDate: widget.dueDate,
        placeOfSupply: widget.placeOfSupply,
        customerName: widget.customerName,
        customerAddress: widget.customerAddress,
        customerGstin: gst ? widget.customerGstin : '',
        customerPhone: widget.customerPhone,
        items: items,
        total: total,
        paid: paid.toDouble(),
        terms: widget.terms,
        description: widget.description,
        gstDocument: gst,
        sample: widget.previewProfile != null,
      ),
      _profile,
      format: format,
    );
  }
}

class _InvoicePreviewPageState extends State<InvoicePreviewPage> {
  bool _sharing = false;
  String get _invoiceNumber => widget.invoiceNumber;

  /// C2: each part on its own line, the important parts in WhatsApp bold.
  /// The share sheet (and so SMS) gets the same text; email drops the marks.
  String _text({bool forEmail = false}) {
    final paid = Paise.parse(widget.paid ?? 0);
    return invoiceMessage(
      customerName: widget.customerName,
      number: _invoiceNumber,
      from: businessMessageSender(),
      total: widget.total != null
          ? Paise.parse(widget.total)
          : Paise.parse(widget.balanceDue) + paid,
      paid: paid,
      dueDate: widget.dueDate,
      forEmail: forEmail,
    );
  }

  String get _message => _text();
  String get _emailMessage => _text(forEmail: true);

  Future<void> _sendAttachment(String target, String recipient) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final bytes = await _generatePdf(PdfPageFormat.a4);
      // Part O5: said once on this phone when sharing offline.
      if (mounted) await tellOfflineShareOnce(context);
      await sharePdfAttachment(
        bytes: bytes,
        number: _invoiceNumber,
        customer: widget.customerName,
        subject: 'Invoice $_invoiceNumber',
        target: target,
        recipient: recipient,
        body: target == 'email' ? _emailMessage : _message,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to attach invoice: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<Uint8List> _generatePdf(PdfPageFormat format) =>
      InvoicePdfRenderer(widget).build(format);

  Future<void> _sharePdf() async {
    await _sendAttachment('share', '');
  }

  Future<void> _openWhatsApp() async {
    final phone = whatsappNumber(widget.customerPhone);
    if (phone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid customer WhatsApp number, including country code for international numbers.',
          ),
        ),
      );
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WhatsApp: ${widget.customerName}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('+$phone'),
                const SizedBox(height: 12),
                const Text(
                  'Try opening the client with the PDF attached. Some WhatsApp versions instead ask you to select the client. The message is also copied so you can paste it if WhatsApp omits the caption. You still choose when to send.',
                ),
                const SizedBox(height: 12),
                SelectableText(_message),
                ListTile(
                  leading: const Icon(Icons.chat_outlined),
                  title: const Text('Open client chat with message'),
                  onTap: () => Navigator.pop(context, 'chat'),
                ),
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: const Text('Open client with PDF'),
                  onTap: () => Navigator.pop(context, 'pdf'),
                ),
                ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: const Text('Choose WhatsApp contact for PDF'),
                  onTap: () => Navigator.pop(context, 'picker'),
                ),
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: const Text('Copy message'),
                  onTap: () => Navigator.pop(context, 'copy'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    try {
      if (action == 'pdf' || action == 'picker') {
        await Clipboard.setData(ClipboardData(text: _message));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message copied. Select the client in WhatsApp and paste it if the caption is empty.',
            ),
          ),
        );
        await _sendAttachment(
          action == 'pdf' ? 'whatsapp' : 'whatsapp_picker',
          phone,
        );
      } else if (action == 'copy') {
        await Clipboard.setData(ClipboardData(text: _message));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Message copied')));
        }
      } else {
        final uri = whatsappChatUri(phone, _message);
        if (isAndroidDevice) {
          await const MethodChannel(
            'simplek/document_share',
          ).invokeMethod('openChat', {'url': uri.toString()});
        } else if (!await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        )) {
          throw StateError('WhatsApp could not be opened.');
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open WhatsApp: $error')),
        );
      }
    }
  }

  Future<void> _openEmail() async {
    if (widget.customerEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add the customer email first.')),
      );
      return;
    }
    await _sendAttachment('email', widget.customerEmail.trim());
  }

  Future<void> _print() async {
    try {
      await Printing.layoutPdf(
        onLayout: _generatePdf,
        name: documentPdfFilename(
          'invoice',
          _invoiceNumber,
          customer: widget.customerName,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to print: $error')));
      }
    }
  }

  Future<void> _download() async {
    try {
      await Printing.sharePdf(
        bytes: await _generatePdf(PdfPageFormat.a4),
        filename: documentPdfFilename(
          'invoice',
          _invoiceNumber,
          customer: widget.customerName,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to download: $error')));
      }
    }
  }

  Widget _summary(InvoiceViewActions view) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget cell(
      String label,
      String value, {
      Color? background,
      Color? color,
    }) => Expanded(
      child: Container(
        color: background,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: inter(
                13,
                FontWeight.w500,
                color ?? theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: inter(
                  16.5,
                  FontWeight.w700,
                  theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            padding: EdgeInsets.zero,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cell('Total', rupees(view.total)),
                  VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                  cell(
                    'Paid',
                    rupees(view.paid),
                    color: dark ? SimplekColors.sky : SimplekColors.skyText,
                  ),
                  cell(
                    'Balance due',
                    rupees(view.balance),
                    background: view.balance > 0
                        ? (dark
                              ? SimplekColors.navyDeep
                              : SimplekColors.orangeTint)
                        : null,
                    color: view.balance > 0
                        ? (dark
                              ? SimplekColors.orangeOnDark
                              : SimplekColors.orangeText)
                        : null,
                  ),
                ],
              ),
            ),
          ),
          if (widget.description.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.description.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _viewBody(InvoiceViewActions view) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _summary(view),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionCard(
            padding: EdgeInsets.zero,
            child: PdfPreview(
              build: _generatePdf,
              useActions: false,
              canDebug: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              scrollViewDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
              ),
              pdfPreviewPageDecoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x1A0B1A33), blurRadius: 6)],
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        child: Text(
          view.dueDate == null
              ? 'Tap the page to zoom'
              : 'Due on ${screenDate(view.dueDate)} · tap the page to zoom',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );

  /// WhatsApp, Share PDF, Print and Email, then Record payment.
  Widget _viewActions(InvoiceViewActions view) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget tile(
      IconData icon,
      String label,
      VoidCallback? onTap, {
      Color? background,
      Color? foreground,
      Color? border,
    }) => Expanded(
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Pressable(
          onTap: onTap,
          semanticLabel: label,
          borderRadius: BorderRadius.circular(12),
          color: background ?? theme.colorScheme.surface,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: border ?? theme.colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: foreground ?? theme.colorScheme.onSurface,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: inter(
                      13.5,
                      FontWeight.w600,
                      foreground ?? theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  tile(
                    Icons.chat_outlined,
                    'WhatsApp',
                    _sharing ? null : _openWhatsApp,
                    background: dark
                        ? SimplekColors.navyDeep
                        : SimplekColors.skyTint,
                    border: dark ? null : SimplekColors.skyLine,
                  ),
                  const SizedBox(width: 8),
                  tile(
                    Icons.share_outlined,
                    'Share PDF',
                    _sharing ? null : _sharePdf,
                    background: dark
                        ? SimplekColors.navyDeep
                        : SimplekColors.navy,
                    foreground: Colors.white,
                    border: Colors.transparent,
                  ),
                  const SizedBox(width: 8),
                  tile(Icons.print_outlined, 'Print', _print),
                  const SizedBox(width: 8),
                  tile(
                    Icons.mail_outline,
                    'Email',
                    _sharing ? null : _openEmail,
                  ),
                ],
              ),
              if (view.onRecordPayment != null && view.balance > 0) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => view.onRecordPayment!(),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('Record payment'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    if (view != null) {
      final theme = Theme.of(context);
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    SquareIconButton(
                      icon: Icons.arrow_back,
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            _invoiceNumber,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(
                              20,
                              FontWeight.w700,
                              theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(view.status),
                    const SizedBox(width: 8),
                    PopupMenuButton<String>(
                      popUpAnimationStyle: Motion.menu,
                      tooltip: 'More actions',
                      onSelected: (value) async {
                        switch (value) {
                          case 'edit':
                            await view.onEdit?.call();
                          case 'duplicate':
                            await view.onDuplicate?.call();
                          case 'payment':
                            await view.onRecordPayment?.call();
                          case 'download':
                            await _download();
                          case 'delete':
                            await view.onDelete?.call();
                        }
                      },
                      itemBuilder: (_) => [
                        if (view.onEdit != null)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit invoice'),
                          ),
                        if (view.onDuplicate != null)
                          const PopupMenuItem(
                            value: 'duplicate',
                            child: Text('Duplicate invoice'),
                          ),
                        if (view.onRecordPayment != null)
                          const PopupMenuItem(
                            value: 'payment',
                            child: Text('Record payment'),
                          ),
                        if (kIsWeb)
                          const PopupMenuItem(
                            value: 'download',
                            child: Text('Download PDF'),
                          ),
                        if (view.onDelete != null)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete invoice'),
                          ),
                      ],
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: const Icon(Icons.more_horiz),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: _viewBody(view)),
            ],
          ),
        ),
        bottomNavigationBar: _viewActions(view),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.previewProfile != null
              ? 'Sample invoice format'
              : 'Invoice Preview',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              widget.previewProfile != null ? 'Close' : 'Save & Close',
            ),
          ),
        ],
      ),
      body: widget.previewProfile != null
          ? PdfPreview(
              build: _generatePdf,
              canChangePageFormat: false,
              canChangeOrientation: false,
              allowPrinting: false,
              allowSharing: false,
            )
          : _SavedDocumentPreview(
              buildPdf: _generatePdf,
              addNewLabel: 'Save & Add New Invoice',
              onAddNew: () => Navigator.of(context).pop(true),
            ),
      bottomNavigationBar: widget.previewProfile != null
          ? null
          : DocumentShareBar(
              onWhatsApp: _sharing ? null : _openWhatsApp,
              onEmail: _sharing ? null : _openEmail,
              onShare: _sharing ? null : _sharePdf,
            ),
    );
  }
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage>
    with _ServerList<ProductsPage> {
  static const _filters = ['All', 'Products', 'Services'];
  static const _sorts = [
    ('name', 'Name A–Z'),
    ('newest', 'Newest first'),
    ('price', 'Highest price'),
  ];

  String _filter = 'All';
  String _sort = 'name';
  bool _showingCached = false;
  int _products = 0;
  int _services = 0;

  @override
  String get urlTab => 'items';

  @override
  Map<String, String> get urlFilters => {
    'status': _filter == 'All' ? '' : _filter.toLowerCase(),
    'sort': _sort == 'name' ? '' : _sort,
  };

  @override
  void readUrlFilters(Map<String, String> params) {
    final status = params['status'] ?? '';
    _filter = _filters.firstWhere(
      (filter) => filter.toLowerCase() == status,
      orElse: () => 'All',
    );
    _sort = _sorts.any((sort) => sort.$1 == params['sort'])
        ? params['sort']!
        : 'name';
  }

  @override
  void initState() {
    super.initState();
    initServerList();
    invoiceChanges.addListener(_loadCounts);
    _loadCounts();
  }

  @override
  void dispose() {
    invoiceChanges.removeListener(_loadCounts);
    disposeServerList();
    super.dispose();
  }

  /// How many products and services there are in all.
  Future<void> _loadCounts() async {
    Future<int> count(String type) async =>
        (await Supabase.instance.client
                .from('products')
                .select('id')
                .eq('is_active', true)
                .eq('product_type', type)
                .count(CountOption.exact))
            .count;
    try {
      final counts = await Future.wait([count('product'), count('service')]);
      if (mounted) {
        setState(() {
          _products = counts[0];
          _services = counts[1];
        });
      }
    } catch (_) {
      // The tiles keep their last values.
    }
  }

  static const _columns =
      'id, name, product_type, selling_price, uqc_code, hsn_sac_id, hsn_sac_code, hsn_sac_description, gst_rate, is_active';

  @override
  Future<PageResult> fetchPage(int from, int to) async {
    final term = _searchTerm(search.text);
    try {
      await OfflineStore.flush('products', 'products');
      if (mounted) {
        unawaited(
          _showSyncRejections(
            context,
            'products',
            (item) => 'Product or service "${item['name'] ?? ''}"',
          ),
        );
      }
      var query = Supabase.instance.client
          .from('products')
          .select(_columns)
          .eq('is_active', true);
      if (_filter != 'All') {
        query = query.eq(
          'product_type',
          _filter == 'Services' ? 'service' : 'product',
        );
      }
      if (term.isNotEmpty) {
        query = query.or(_ilikeAny(['name', 'uqc_code', 'hsn_sac_code'], term));
      }
      final page = await _pageOf(
        switch (_sort) {
          'newest' => query.order('created_at', ascending: false),
          'price' =>
            query
                .order('selling_price', ascending: false, nullsFirst: false)
                .order('name'),
          _ => query.order('name'),
        },
        from,
        to,
      );
      unawaited(OfflineStore.mergeCached('products', page.rows));
      _showingCached = false;
      return page;
    } catch (error) {
      // Offline: the items this device has seen, filtered here.
      if (from != 0) rethrow;
      final query = term.toLowerCase();
      final cached = (await OfflineStore.readList('products')).where((row) {
        if (_filter == 'Services' && row['product_type'] != 'service') {
          return false;
        }
        if (_filter == 'Products' && row['product_type'] == 'service') {
          return false;
        }
        return '${row['name'] ?? ''} ${row['uqc_code'] ?? ''} '
                '${row['hsn_sac_code'] ?? ''}'
            .toLowerCase()
            .contains(query);
      }).toList();
      if (cached.isEmpty) rethrow;
      _showingCached = true;
      return PageResult(cached, cached.length);
    }
  }

  Future<void> _addProduct() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddProductPage()),
    );
    if (saved == true) {
      await rows.refresh();
      await _loadCounts();
    }
  }

  Future<void> _editProduct(Map<String, dynamic> product) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => AddProductPage(product: product)),
    );
    if (saved == true) await rows.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: BusinessAccess.readOnly
          ? null
          : CreateButton(
              label: 'Add item',
              onPressed: _addProduct,
              collapsed: fabCollapsed,
            ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(
              title: _showingCached ? 'Items (offline)' : 'Items',
              actions: [
                _SortButton(
                  options: _sorts,
                  selected: _sort,
                  onSelected: (value) {
                    setState(() => _sort = value);
                    filtersChanged();
                  },
                ),
              ],
            ),
            Expanded(
              child: pagedListBody(
                noun: 'items',
                filtered: hasSearch || _filter != 'All',
                // R6: the search and the All / Products / Services chips
                // stay in full under the title.
                pinned: [
                  _ListSearch(
                    controller: search,
                    hint: BusinessSettings.isGstRegistered.value
                        ? 'Search name, unit or HSN/SAC'
                        : 'Search name or unit',
                    onChanged: onSearchChanged,
                  ),
                  const SizedBox(height: 10),
                  _FilterChips(
                    options: _filters,
                    selected: _filter,
                    onSelected: (value) {
                      setState(() => _filter = value);
                      filtersChanged();
                    },
                  ),
                ],
                header: [
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Products',
                          value: '$_products',
                          tone: TileTone.orange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Services',
                          value: '$_services',
                          tone: TileTone.sky,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                empty: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  message:
                      'No products or services yet. Add one to use it in invoices.',
                  actionLabel: BusinessAccess.readOnly ? null : 'Add item',
                  onAction: _addProduct,
                ),
                noMatch: const EmptyState(
                  icon: Icons.inventory_2_outlined,
                  message: 'No items match this search or filter.',
                ),
                build: (list) => [
                  RowGroup(
                    children: [for (final product in list) _row(product)],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> product) {
    final gst = BusinessSettings.isGstRegistered.value;
    final service = product['product_type'] == 'service';
    final price = product['selling_price'];
    final unit = product['uqc_code']?.toString().trim() ?? '';
    // R11: "Service · ₹2,500 · 18% GST", "Product · NOS · ₹450 · 5% GST".
    final details = [
      service ? 'Service' : 'Product',
      if (!service && unit.isNotEmpty) unit,
      if (price != null) rupees(Paise.parse(price).inRupees),
      if (gst && product['gst_rate'] != null)
        '${percent(num.tryParse('${product['gst_rate']}') ?? 0)} GST',
    ].join(' · ');
    return ListRowTile(
      title: product['name']?.toString() ?? 'Unnamed item',
      subtitle: details,
      // An accountant (view only) opens the item's invoices instead.
      onTap: BusinessAccess.readOnly
          ? () => _viewItemDocuments(context, product)
          : () => _editProduct(product),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!BusinessAccess.readOnly)
            PopupMenuButton<String>(
              popUpAnimationStyle: Motion.menu,
              tooltip: 'Item actions',
              onSelected: (value) => switch (value) {
                'invoices' => _viewItemDocuments(context, product),
                'edit' => _editProduct(product),
                _ => _removeCatalogEntry(
                  context,
                  'products',
                  product,
                  rows.refresh,
                ),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'invoices',
                  child: Text('View invoices for this item'),
                ),
                PopupMenuItem(value: 'edit', child: Text('Edit item')),
                PopupMenuItem(value: 'delete', child: Text('Delete item')),
              ],
            ),
        ],
      ),
    );
  }
}

class _AddProductPageState extends State<AddProductPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _sellingPriceController = TextEditingController();

  /// Owner's request of 14 Dec 2026: whether the selling price includes GST;
  /// a new item starts with the business's setting.
  bool _priceIncludesGst = BusinessSettings.pricesIncludeGst.value;
  final _gstRateController = TextEditingController();
  final _hsnSearchController = TextEditingController();
  String _itemType = 'product';
  String? _uqcCode;
  Map<String, dynamic>? _selectedHsnSac;
  List<Map<String, dynamic>> _hsnSacResults = [];
  bool _isSearchingHsnSac = false;
  bool _hsnSacMasterUnavailable = false;
  bool _isSaving = false;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _fill();
    _baseline = _snapshot();
  }

  /// C14 a: the form as it opened, to tell whether anything changed.
  late final String _baseline;

  String _snapshot() => [
    _nameController.text,
    _sellingPriceController.text,
    '$_priceIncludesGst',
    _gstRateController.text,
    _itemType,
    _uqcCode ?? '',
    '${_selectedHsnSac?['id'] ?? ''}',
  ].join('\u0001');

  void _fill() {
    final product = widget.product;
    if (product == null) {
      _nameController.text = widget.initialName?.trim() ?? '';
      return;
    }
    _nameController.text = product['name']?.toString() ?? '';
    _sellingPriceController.text = product['selling_price']?.toString() ?? '';
    _priceIncludesGst = product['price_includes_gst'] == true;
    _gstRateController.text = product['gst_rate']?.toString() ?? '';
    _itemType = product['product_type']?.toString() ?? 'product';
    _uqcCode = product['uqc_code']?.toString();
    final hsnSacId = product['hsn_sac_id'];
    if (hsnSacId != null) {
      _selectedHsnSac = {
        'id': hsnSacId,
        'code': product['hsn_sac_code'],
        'description': product['hsn_sac_description'] ?? '',
        'code_type': _itemType == 'product' ? 'HSN' : 'SAC',
      };
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sellingPriceController.dispose();
    _gstRateController.dispose();
    _hsnSearchController.dispose();
    super.dispose();
  }

  bool get _isProduct => _itemType == 'product';

  double? _amountValue(String value) {
    final text = value.trim().replaceAll(',', '');
    return text.isEmpty ? null : double.tryParse(text);
  }

  String? _amountValidator(String? value, {required String label}) {
    if (value == null || value.trim().isEmpty) return null;
    final amount = _amountValue(value);
    if (amount == null || amount < 0) return 'Enter a valid $label';
    return null;
  }

  String? _taxRateValidator(String? value, {required bool required}) {
    if (value == null || value.trim().isEmpty) {
      return required ? 'Enter the GST rate' : null;
    }
    final rate = _amountValue(value);
    if (rate == null || rate < 0 || rate > 100) {
      return 'Enter a rate from 0 to 100';
    }
    return null;
  }

  Future<void> _searchHsnSac(String value) async {
    final query = value.trim();
    if (query.length < 3) {
      setState(() => _hsnSacResults = []);
      return;
    }

    final safeQuery = query.replaceAll(RegExp(r'[,()]'), ' ');
    setState(() => _isSearchingHsnSac = true);
    try {
      final type = _isProduct ? 'HSN' : 'SAC';
      final rows = await Supabase.instance.client
          .from('hsn_sac_master')
          .select('id, code, code_type, description')
          .eq('is_active', true)
          .eq('code_type', type)
          .or(
            'code.ilike.%$safeQuery%,description.ilike.%$safeQuery%,search_keywords.ilike.%$safeQuery%',
          )
          .limit(20);
      if (!mounted || _hsnSearchController.text.trim() != query) return;
      setState(() {
        _hsnSacMasterUnavailable = false;
        _hsnSacResults = List<Map<String, dynamic>>.from(rows);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hsnSacResults = [];
        _hsnSacMasterUnavailable = e.toString().contains('PGRST205');
      });
      if (!_hsnSacMasterUnavailable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to search HSN/SAC master: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSearchingHsnSac = false);
    }
  }

  void _selectHsnSac(Map<String, dynamic> entry) {
    setState(() {
      _selectedHsnSac = entry;
      _hsnSacResults = [];
      _hsnSearchController.clear();
    });
  }

  Future<void> _saveProduct(bool isGstRegistered) async {
    if (!_formKey.currentState!.validate()) return;
    if (isGstRegistered && _selectedHsnSac == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Select a valid ${_isProduct ? 'HSN' : 'SAC'} code from the master',
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw const AuthException(
          'Your session has expired. Please sign in again.',
        );
      }
      final gstRate = isGstRegistered
          ? _amountValue(_gstRateController.text)!
          : null;
      final product = <String, dynamic>{
        if (!_isEditing) 'id': const Uuid().v4(),
        'user_id': user.id,
        'name': _nameController.text.trim(),
        'product_type': _itemType,
        if (_sellingPriceController.text.trim().isNotEmpty)
          'selling_price': _amountValue(_sellingPriceController.text)!,
        if (_isProduct) 'uqc_code': _uqcCode,
        if (isGstRegistered) ...{
          'price_includes_gst': _priceIncludesGst,
          'hsn_sac_id': _selectedHsnSac!['id'],
          'hsn_sac_code': _selectedHsnSac!['code'],
          'hsn_sac_description': _selectedHsnSac!['description'],
          // Rates are entered by the business, not inferred from the master.
          'gst_rate': gstRate,
          'cgst_rate': gstRate! / 2,
          'sgst_rate': gstRate / 2,
          'igst_rate': gstRate,
          'cess_rate': 0,
        } else ...{
          'hsn_sac_id': null,
          'hsn_sac_code': null,
          'hsn_sac_description': null,
          'gst_rate': null,
          'cgst_rate': null,
          'sgst_rate': null,
          'igst_rate': null,
          'cess_rate': null,
        },
      };
      late final Map<String, dynamic> saved;
      try {
        if (_isEditing) _queueIfWaiting('${widget.product!['id']}');
        // Return the saved row, with its id, so a document can link to it.
        saved = Map<String, dynamic>.from(
          _isEditing
              ? await Supabase.instance.client
                    .from('products')
                    .update(product)
                    .eq('id', widget.product!['id'])
                    .select()
                    .single()
              : await Supabase.instance.client
                    .from('products')
                    .insert(product)
                    .select()
                    .single(),
        );
      } catch (error) {
        if (error is PostgrestException || error is AuthException) rethrow;
        // Part O4: offline, saved on the phone and uploaded later.
        final local = await OfflineWrites.saveRecord('products', {
          ...product,
          if (!_isEditing) 'id': const Uuid().v4(),
        }, editingId: _isEditing ? '${widget.product!['id']}' : null);
        if (local == null) {
          if (_isEditing) rethrow;
          throw const _NotSavedOffline();
        }
        saved = local;
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final note =
          _isEditing && productChangeShowsOnOldInvoices(widget.product, saved)
          ? ' ${oldInvoicesNote(gst: isGstRegistered)}'
          : '';
      Navigator.of(context).pop(widget.returnRecord ? saved : true);
      invoiceChanges.value++;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${_isProduct ? 'Product' : 'Service'} saved successfully.$note',
          ),
          duration: Duration(seconds: note.isEmpty ? 4 : 8),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save product: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: () => _snapshot() != _baseline,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: BusinessSettings.isGstRegistered,
      builder: (context, isGstRegistered, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              _isEditing ? 'Edit Product / Service' : 'Add Product / Service',
            ),
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (DesignSettings.modern.value)
                  const EditorSection(
                    'Item details',
                    'Set up an item once and reuse it in your documents.',
                  ),
                // C11: the item's invoices, from its own page.
                if (_isEditing && widget.product!['id'] != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _viewItemDocuments(context, widget.product!),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('View invoices for this item'),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                LabeledField(
                  label: 'Item Type',
                  child: DropdownButtonFormField<String>(
                    initialValue: _itemType,
                    decoration: const InputDecoration(),
                    items: const [
                      DropdownMenuItem(
                        value: 'product',
                        child: Text('Product'),
                      ),
                      DropdownMenuItem(
                        value: 'service',
                        child: Text('Service'),
                      ),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _itemType = value;
                              _uqcCode = null;
                              _selectedHsnSac = null;
                              _hsnSacResults = [];
                              _hsnSearchController.clear();
                            });
                          },
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: _isProduct ? 'Product Name' : 'Service Name',
                  child: TextFormField(
                    controller: _nameController,
                    enabled: !_isSaving,
                    decoration: InputDecoration(),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? '${_isProduct ? 'Product' : 'Service'} name is required'
                        : null,
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Selling price',
                  child: TextFormField(
                    controller: _sellingPriceController,
                    enabled: !_isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(prefixText: '₹ '),
                    validator: (value) =>
                        _amountValidator(value, label: 'selling price'),
                  ),
                ),
                if (isGstRegistered) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Price is',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: SegmentedButton<bool>(
                          key: const ValueKey('item-price-includes-gst'),
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Exclusive of GST'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Inclusive of GST'),
                            ),
                          ],
                          selected: {_priceIncludesGst},
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                          ),
                          onSelectionChanged: _isSaving
                              ? null
                              : (choice) => setState(
                                  () => _priceIncludesGst = choice.first,
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_isProduct) ...[
                  const SizedBox(height: 16),
                  _UqcSelector(
                    value: _uqcCode,
                    enabled: !_isSaving,
                    onChanged: (value) => setState(() => _uqcCode = value),
                  ),
                ],
                if (isGstRegistered) ...[
                  const SizedBox(height: 24),
                  Text(
                    'GST classification',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _hsnSearchController,
                    enabled: !_isSaving,
                    onChanged: _searchHsnSac,
                    decoration: InputDecoration(
                      hintText: 'Search ${_isProduct ? 'HSN' : 'SAC'} master',
                      helperText: 'Enter at least 3 characters to search',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _isSearchingHsnSac
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  if (_hsnSacMasterUnavailable) ...[
                    const SizedBox(height: 8),
                    Text(
                      'The HSN/SAC master has not been created in Supabase yet. Apply the project migration, then import the official GSTN master before using GST classification.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  if (_selectedHsnSac != null) ...[
                    const SizedBox(height: 12),
                    _HsnSacSelection(entry: _selectedHsnSac!),
                  ],
                  if (_hsnSacResults.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Card(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _hsnSacResults.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final entry = _hsnSacResults[index];
                          return ListTile(
                            title: Text(
                              '${entry['code']} - ${entry['code_type']}',
                            ),
                            subtitle: Text(entry['description'].toString()),
                            onTap: () => _selectHsnSac(entry),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'GST rate (%)',
                    child: TextFormField(
                      controller: _gstRateController,
                      enabled: !_isSaving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        helperText:
                            'Enter the rate manually; it is not taken from the HSN/SAC master.',
                      ),
                      validator: (value) =>
                          _taxRateValidator(value, required: true),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _isSaving
                      ? null
                      : () => _saveProduct(isGstRegistered),
                  child: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_isEditing ? 'Update' : 'Save'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UqcSelector extends StatefulWidget {
  const _UqcSelector({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String? value;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  State<_UqcSelector> createState() => _UqcSelectorState();
}

class _UqcSelectorState extends State<_UqcSelector> {
  List<Map<String, dynamic>> _units = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUnits();
  }

  Future<void> _loadUnits() async {
    try {
      final rows = await Supabase.instance.client
          .from('uqc_master')
          .select('code, description')
          .eq('is_active', true)
          .order('code');
      if (mounted) {
        setState(() => _units = List<Map<String, dynamic>>.from(rows));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _units
        .where((unit) => unit['code'] == widget.value)
        .firstOrNull;
    return FormField<String>(
      initialValue: widget.value,
      validator: (value) =>
          value == null ? 'Select a valid unit of measurement' : null,
      builder: (field) => LabeledField(
        label: 'Unit of Measurement',
        child: InputDecorator(
          decoration: InputDecoration(errorText: field.errorText),
          child: InkWell(
            onTap: widget.enabled && !_isLoading
                ? () async {
                    final unit = await _showPicker();
                    if (unit == null) return;
                    field.didChange(unit['code'] as String);
                    widget.onChanged(unit['code'] as String);
                  }
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _isLoading
                        ? 'Loading approved units...'
                        : selected == null
                        ? 'Select unit'
                        : '${selected['code']} - ${selected['description']}',
                  ),
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _showPicker() {
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        var query = '';
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final visibleUnits = _units.where((unit) {
              final searchable = '${unit['code']} ${unit['description']}'
                  .toLowerCase();
              return searchable.contains(query);
            }).toList();
            return AlertDialog(
              title: const Text('Select Unit of Measurement'),
              content: SizedBox(
                width: double.maxFinite,
                height: (MediaQuery.sizeOf(context).height * 0.6).clamp(
                  200,
                  420,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      autofocus: true,
                      onChanged: (value) => setDialogState(
                        () => query = value.trim().toLowerCase(),
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search code or description',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: visibleUnits.length,
                        itemBuilder: (context, index) {
                          final unit = visibleUnits[index];
                          return ListTile(
                            title: Text(
                              '${unit['code']} - ${unit['description']}',
                            ),
                            onTap: () => Navigator.of(context).pop(unit),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _HsnSacSelection extends StatelessWidget {
  const _HsnSacSelection({required this.entry});

  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${entry['code']} (${entry['code_type']})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(entry['description'] as String),
            const SizedBox(height: 4),
            const Text('The GST rate is entered manually below.'),
          ],
        ),
      ),
    );
  }
}

/// R9: the invoice colours, 3 per row on phones and 5 on wide screens.
/// Each row is as tall as its tallest tile, so large text never overflows.
class InvoiceColourGrid extends StatelessWidget {
  const InvoiceColourGrid({
    super.key,
    required this.selectedId,
    required this.onSelected,
  });
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow = constraints.maxWidth >= 560 ? 5 : 3;
      final width = (constraints.maxWidth - 10 * (perRow - 1)) / perRow;
      final options = InvoicePalette.options;
      return Column(
        children: [
          for (var start = 0; start < options.length; start += perRow) ...[
            if (start > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, palette)
                      in options.skip(start).take(perRow).indexed) ...[
                    if (index > 0) const SizedBox(width: 10),
                    InvoiceColourSwatch(
                      palette: palette,
                      width: width,
                      selected: selectedId == palette.id,
                      onTap: () => onSelected(palette.id),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// One invoice colour theme as a small white invoice (C9): the name bar in
/// the main colour, the title in the accent, a tinted row and the total
/// bar, with the theme's name under it; an orange border and tick when
/// chosen.
class InvoiceColourSwatch extends StatelessWidget {
  const InvoiceColourSwatch({
    super.key,
    required this.palette,
    required this.selected,
    required this.onTap,
    this.width = 104,
  });
  final InvoicePalette palette;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: palette.label,
    child: Semantics(
      selected: selected,
      label: palette.label,
      child: Stack(
        // The row's height reaches the tile, so tiles in a row are even.
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Pressable(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            color: palette.paperColor,
            child: Container(
              width: width,
              // The thicker border of the chosen tile comes out of its
              // padding, so every tile is the same height (R9).
              padding: selected
                  ? const EdgeInsets.fromLTRB(6.5, 6.5, 6.5, 4.5)
                  : const EdgeInsets.fromLTRB(8, 8, 8, 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? SimplekColors.orange
                      : Theme.of(context).colorScheme.outlineVariant,
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      border: Border.all(color: palette.mainColor, width: 1.2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 26,
                              height: 4,
                              color: palette.mainColor,
                            ),
                            const Spacer(),
                            Container(
                              width: 20,
                              height: 4,
                              color: palette.accentColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Container(height: 5, color: palette.mainColor),
                        Container(height: 4, color: Colors.white),
                        Container(height: 4, color: palette.tintColor),
                        Container(height: 4, color: Colors.white),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 6,
                                color: palette.tintColor,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Container(
                                height: 6,
                                color: palette.mainColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  // R9: the name (up to two lines) and the tag; the row
                  // makes every tile the same height.
                  SizedBox(
                    width: double.infinity,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          palette.label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2430),
                          ),
                        ),
                        if (palette.tag != null) ...[
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: SimplekColors.navyTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              palette.tag!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 9.5,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: SimplekColors.navy2,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (selected)
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: SimplekColors.orange,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check,
                  size: 13,
                  color: SimplekColors.navy,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// "UPI", "Cash", "Bank transfer", "Card" or "Cheque" for a stored
/// `payment_method`.
String paymentMethodLabel(Object? method) {
  for (final (value, label, _) in _PaymentsPageState.methods) {
    if (value == method) return label;
  }
  return 'Payment';
}
