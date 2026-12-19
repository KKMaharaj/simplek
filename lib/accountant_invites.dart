part of 'main.dart';

// C5 (change request 13 Dec 2026): accountant invites and "My clients".
// The links, emails and removal run in the accountant-invite Edge Function;
// what an accountant can see is decided by the server (viewing_business()).

/// "Invited, not joined yet", "Joined on 10 Dec" or "Last opened 12 Dec".
String accountantStatus(Map<String, dynamic> row) {
  String day(DateTime date) {
    final local = date.toLocal();
    return '${local.day} ${screenDate(local).split(' ')[1]}';
  }

  final opened = DateTime.tryParse('${row['last_opened_at'] ?? ''}');
  if (opened != null) return 'Last opened ${day(opened)}';
  final joined = DateTime.tryParse('${row['joined_at'] ?? ''}');
  if (joined != null) return 'Joined on ${day(joined)}';
  return 'Invited, not joined yet';
}

/// The WhatsApp and SMS invite, with the same single-use link as the email.
String accountantInviteMessage(String business, String link) =>
    'Hi, I have added you as the accountant for $business on Simplek, so you '
    'can view our invoices, GST reports and Tally export. Open this link to '
    'start (it works once, within 7 days): $link';

/// The accountant-invite Edge Function and the owner's list.
abstract final class AccountantInvites {
  static Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final response = await Supabase.instance.client.functions.invoke(
      'accountant-invite',
      body: body,
    );
    final data = Map<String, dynamic>.from((response.data as Map?) ?? const {});
    if (data['error'] != null) throw StateError(data['error'].toString());
    return data;
  }

  /// Emails the invite (a new link with [resend]). Returns link, emailed.
  static Future<Map<String, dynamic>> send(String id, {bool resend = false}) =>
      _call({'action': 'send', 'access_id': id, 'resend': resend});

  /// The web app's address; invite links open it with `?accept=`.
  static const appUrl = 'https://simplek.in/app/';

  /// The current link, for WhatsApp and SMS. Made in the database when the
  /// Edge Function can't be reached.
  static Future<Map<String, dynamic>> link(String id) async {
    try {
      return await _call({'action': 'link', 'access_id': id});
    } catch (_) {
      final made = Map<String, dynamic>.from(
        await Supabase.instance.client.rpc(
              'accountant_invite_link',
              params: {'p_access_id': id},
            )
            as Map,
      );
      return {
        'link': '$appUrl?accept=${made['token']}',
        'business_name': made['business_name'],
        'existing': made['has_account'],
      };
    }
  }

  /// Ends access at once and emails the accountant. When the Edge Function
  /// can't be reached, access still ends (without the email).
  static Future<Map<String, dynamic>> remove(String id) async {
    try {
      return await _call({'action': 'remove', 'access_id': id});
    } on PostgrestException {
      rethrow;
    } catch (_) {
      await Supabase.instance.client.rpc(
        'remove_accountant',
        params: {'p_access_id': id},
      );
      return {'removed': true, 'emailed': false};
    }
  }

  static Future<Map<String, dynamic>> accept(String token) =>
      _call({'action': 'accept', 'token': token});

  /// The owner's accountants, with invited / joined / last opened.
  static Future<List<Map<String, dynamic>>> mine() async =>
      List<Map<String, dynamic>>.from(
        await Supabase.instance.client.rpc('my_accountants') as List,
      );
}

/// What AuthGate knows about the businesses shared with this account.
abstract final class MyClients {
  /// How many businesses have added this account as their accountant.
  static final count = ValueNotifier(0);

  /// False for an accountant without a business of their own: My clients is
  /// then their start page.
  static final hasOwnBusiness = ValueNotifier(true);
}

/// Where the sign-in link for an invite returns: the web app with the same
/// invite, so it is used once the accountant is signed in. Off the web the
/// link opens the app, which has no invite to carry.
String inviteReturnUrl(String base, String token) {
  if (!base.startsWith('http')) return base;
  final uri = Uri.parse(base);
  return uri
      .replace(queryParameters: {...uri.queryParameters, 'accept': token})
      .toString();
}

/// The invite code in a link's `accept` value. A link copied from a
/// message can pick up a full stop or other text at its end.
String inviteToken(String raw) =>
    RegExp(r'[0-9a-f]{64}').firstMatch(raw.toLowerCase())?.group(0) ?? raw;

/// An invite link opened in the web app (`?accept=<token>`).
Future<void> openAccountantInvite(BuildContext context, String raw) async {
  UrlState.drop('accept');
  final token = inviteToken(raw);
  Future<void> tell(String title, String message) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  Map<String, dynamic> result;
  try {
    result = await AccountantInvites.accept(token);
  } catch (error) {
    if (context.mounted) {
      await tell(
        'Could not open the invite',
        _connectionMessage(
          error,
          fallback: 'Please open the link again in a minute.',
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  final business = result['business_name']?.toString() ?? 'the business';
  final email = result['email']?.toString() ?? '';
  switch (result['status']) {
    case 'ok':
      // Back from the sign-in link, as the invited email: the server has
      // asked for a password; AuthGate shows "Set a new password", then My
      // clients. (An older server answers 'ok' to anyone: then there's no
      // session here, and nothing is let in.)
      if (Supabase.instance.client.auth.currentSession == null) {
        await tell(
          'Could not open the invite',
          'Please open the link again in a minute.',
        );
        return;
      }
      await Supabase.instance.client.auth.refreshSession();
    case 'verify':
      // 19 Dec 2026: the link alone lets nobody in. A sign-in link goes to
      // the invited inbox and comes back here with the invite.
      final send = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Confirm your email'),
          content: Text(
            "To keep $business's data safe, we'll email a sign-in link to "
            '$email. Open it on this device to finish.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Send link'),
            ),
          ],
        ),
      );
      if (send != true || !context.mounted) return;
      final auth = Supabase.instance.client.auth;
      try {
        if (auth.currentUser != null) {
          await auth.signOut(scope: SignOutScope.local);
        }
        await auth.signInWithOtp(
          email: email,
          shouldCreateUser: true,
          emailRedirectTo: inviteReturnUrl(_authRedirectUrl, token),
        );
      } catch (error) {
        if (context.mounted) {
          await tell('Could not send the email', signupEmailError(error));
        }
        return;
      }
      if (context.mounted) {
        await tell(
          'Check your email',
          'We sent a sign-in link to $email. Open it on this device, in this '
              'browser, to join $business on Simplek.',
        );
      }
    case 'existing':
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('auth_remembered_email', email);
      if (context.mounted) {
        await tell(
          'You already have a Simplek account',
          'Log in as $email. $business is in My clients.',
        );
      }
    case 'expired':
      await tell(
        'This invite has expired',
        'Invite links work for 7 days. Ask $business to resend the invite.',
      );
    case 'used':
      await tell(
        'This invite link has already been used',
        'If you have set your password, log in with your email. If not, ask '
            '$business to resend the invite.',
      );
    default:
      await tell(
        'This invite link is not valid',
        'It may be an older link: when an invite is resent, only the newest '
            'link works. Ask the business owner for the newest link.',
      );
  }
}

/// C5 e: every business that has added this account as its accountant.
class MyClientsPage extends StatefulWidget {
  const MyClientsPage({
    super.key,
    this.home = false,
    this.onOwnBusinessAdded,
    this.loader,
  });

  /// The start page of an accountant without a business of their own.
  final bool home;
  final Future<void> Function()? onOwnBusinessAdded;

  /// For tests: rows as shared_businesses() returns them.
  final Future<List<Map<String, dynamic>>> Function()? loader;

  @override
  State<MyClientsPage> createState() => _MyClientsPageState();
}

class _MyClientsPageState extends State<MyClientsPage> {
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await (widget.loader ?? BusinessAccess.sharedWithMe)();
      if (!mounted) return;
      setState(() {
        _rows = [
          for (final row in rows)
            if (row['support'] != true) row,
        ];
        _error = null;
        _loading = false;
      });
      MyClients.count.value = _rows.length;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _connectionMessage(
          error,
          fallback: 'Could not load your clients. Please try again.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _addOwnBusiness() async {
    if (BusinessAccess.readOnly) {
      await BusinessAccess.view(null);
      await BusinessSettings.syncFromCloud(clearIfMissing: true);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (route) => _setUpPage(
          minimal: false,
          onFinished: () async {
            await BusinessSettings.syncFromCloud();
            MyClients.hasOwnBusiness.value = true;
            if (route.mounted) Navigator.of(route).pop();
          },
        ),
      ),
    );
    await widget.onOwnBusinessAdded?.call();
  }

  String _details(Map<String, dynamic> row) {
    final gstin = '${row['gstin'] ?? ''}'.trim();
    final city = '${row['city'] ?? ''}'.trim();
    final count = (row['invoices_this_month'] as num?)?.toInt() ?? 0;
    final last = DateTime.tryParse('${row['last_invoice'] ?? ''}');
    return [
      [
        if (gstin.isNotEmpty) 'GSTIN $gstin',
        if (city.isNotEmpty) city,
      ].join(' · '),
      '$count invoice${count == 1 ? '' : 's'} this month · '
          '${last == null ? 'No invoices yet' : 'Last invoice ${screenDate(last)}'}',
    ].where((line) => line.isNotEmpty).join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final viewing = BusinessAccess.viewing.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My clients'),
        automaticallyImplyLeading: !widget.home,
        actions: [
          if (widget.home)
            TextButton(
              onPressed: () => signOutEverywhereOnThisDevice(context),
              child: const Text('Log out'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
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
                  Text(
                    'Businesses that have added you as their accountant. '
                    'Choose one to open it, view only: invoices, quotations, '
                    'customers, payments, reports, GSTR-1 and the Tally '
                    'export.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 14),
                  if (_rows.isEmpty && _error == null)
                    Text(
                      'No business has added you yet. When a business owner '
                      'adds your email in Accountant access, it shows here.',
                      style: TextStyle(color: muted),
                    )
                  else
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (index, row) in _rows.indexed) ...[
                            if (index > 0) const Divider(indent: 72),
                            ListTile(
                              key: ValueKey('client-${row['owner_id']}'),
                              leading: const TintedIcon(
                                Icons.storefront_outlined,
                                color: SimplekColors.violet,
                              ),
                              title: Text(
                                row['business_name']?.toString() ?? 'Business',
                              ),
                              subtitle: Text(_details(row)),
                              isThreeLine: true,
                              trailing: viewing?.ownerId == '${row['owner_id']}'
                                  ? const Text('Viewing')
                                  : const Icon(Icons.chevron_right),
                              onTap: () => _switchBusiness(
                                context,
                                row['owner_id'].toString(),
                                name:
                                    row['business_name']?.toString() ??
                                    'Business',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (MyClients.hasOwnBusiness.value && viewing != null)
                    OutlinedButton.icon(
                      onPressed: () => _switchBusiness(context, null),
                      icon: const Icon(Icons.home_outlined),
                      label: const Text('Back to my own business'),
                    )
                  else if (!MyClients.hasOwnBusiness.value)
                    OutlinedButton.icon(
                      key: const ValueKey('add-own-business'),
                      onPressed: _addOwnBusiness,
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Add my own business'),
                    ),
                ],
              ),
            ),
    );
  }
}
