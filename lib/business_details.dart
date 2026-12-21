part of 'main.dart';

// Round 2, R8 (20 Dec 2026): the pencil on the More page opens this short
// screen, not the whole Settings page. Name, phone, WhatsApp and address can
// be changed here; the login email, GSTIN and PAN are shown read-only.

/// The words under the read-only login email.
const loginEmailNote = 'Contact support to change your login email';

/// R9: what Save says when the profile waits on this device to upload.
const profileSavedOfflineMessage =
    "You're offline. Your changes are saved on this phone and will upload "
    "when you're back online.";

/// The words for a profile save the server refused.
String profileSaveError(Object error) => error is StateError
    ? error.message
    : "Couldn't save your business details. Try again.";

class BusinessDetailsPage extends StatefulWidget {
  const BusinessDetailsPage({super.key, this.loginEmail});

  /// The login email to show; null reads the signed-in account's.
  final String? loginEmail;

  @override
  State<BusinessDetailsPage> createState() => _BusinessDetailsPageState();
}

class _BusinessDetailsPageState extends State<BusinessDetailsPage> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, String> _profile = Map.of(
    BusinessSettings.profile.value,
  );
  late final _name = TextEditingController(text: _profile['name'] ?? '');
  late final _phone = TextEditingController(
    text: _normaliseIndianMobile(_profile['phone'] ?? ''),
  );
  late final _whatsapp = TextEditingController(
    text: _normaliseIndianMobile(_profile['whatsapp'] ?? ''),
  );
  late final _loginEmail = TextEditingController(
    text: widget.loginEmail ?? _signedInEmail(),
  );
  late final _gstin = TextEditingController(text: _profile['gstin'] ?? '');
  late final _pan = TextEditingController(text: _profile['pan'] ?? '');
  late final _address = _AddressDraft.fromProfile(_profile);
  bool _saving = false;
  bool _above5Crore = BusinessSettings.turnoverAbove5Crore.value;

  bool get _registered => BusinessSettings.isGstRegistered.value;

  static String _signedInEmail() {
    try {
      return Supabase.instance.client.auth.currentUser?.email ?? '';
    } catch (_) {
      return ''; // Supabase not started (tests).
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _whatsapp,
      _loginEmail,
      _gstin,
      _pan,
    ]) {
      controller.dispose();
    }
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the fields marked in red.')),
      );
      return;
    }
    setState(() => _saving = true);
    final before = Map<String, String>.from(BusinessSettings.profile.value);
    final after = <String, String>{
      ...before,
      'name': _name.text.trim(),
      'phone': _normaliseIndianMobile(_phone.text),
      'whatsapp': _normaliseIndianMobile(_whatsapp.text),
      ..._address.toProfile(),
    };
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_above5Crore != BusinessSettings.turnoverAbove5Crore.value) {
        await BusinessSettings.setTurnoverAbove5Crore(_above5Crore);
      }
      final offline = await BusinessSettings.saveProfileOrKeep(after);
      final note = profileChangeShowsOnOldInvoices(before, after)
          ? ' ${oldInvoicesNote(gst: _registered)}'
          : '';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            offline
                ? profileSavedOfflineMessage
                : 'Business details saved.$note',
          ),
          duration: Duration(seconds: note.isEmpty && !offline ? 4 : 8),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(profileSaveError(error))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lock = Icon(
      Icons.lock_outline,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Business details')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _labeledText(
                    _name,
                    'Business name',
                    key: const ValueKey('details-name'),
                    required: true,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    validator: (value) => value.trim().length < 2
                        ? 'Enter the business name'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  _labeledText(
                    _phone,
                    'Phone',
                    key: const ValueKey('details-phone'),
                    optional: true,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    inputFormatters: [_IndianMobileFormatter()],
                    validator: _mobileError,
                  ),
                  const SizedBox(height: 14),
                  _labeledText(
                    _whatsapp,
                    'WhatsApp number',
                    key: const ValueKey('details-whatsapp'),
                    optional: true,
                    helper: 'Leave it empty if it is the same as your phone.',
                    keyboardType: TextInputType.phone,
                    inputFormatters: [_IndianMobileFormatter()],
                    validator: _mobileError,
                  ),
                  const SizedBox(height: 20),
                  SectionLabel('Business address'),
                  const SizedBox(height: 12),
                  _BusinessAddressFields(
                    draft: _address,
                    lockedState: _registered ? _gstinState(_gstin.text) : null,
                  ),
                  const SizedBox(height: 20),
                  SectionLabel('Login and tax details'),
                  const SizedBox(height: 12),
                  _labeledText(
                    _loginEmail,
                    'Login email',
                    key: const ValueKey('details-login-email'),
                    readOnly: true,
                    helper: loginEmailNote,
                    suffix: lock,
                  ),
                  if (_registered && _gstin.text.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _labeledText(
                      _gstin,
                      'GSTIN',
                      readOnly: true,
                      helper: 'Change it in All business settings.',
                      suffix: lock,
                    ),
                  ],
                  if (_pan.text.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _labeledText(
                      _pan,
                      'PAN',
                      readOnly: true,
                      helper: _registered
                          ? 'Taken from your GSTIN.'
                          : 'Change it in All business settings.',
                      suffix: lock,
                    ),
                  ],
                  if (_registered) ...[
                    const SizedBox(height: 14),
                    // R15: decides how many HSN digits GSTR-1 needs.
                    SwitchListTile(
                      key: const ValueKey('details-turnover'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Turnover above ₹5 crore last year'),
                      subtitle: const Text(
                        'For GSTR-1: HSN needs at least 6 digits above ₹5 '
                        'crore, and 4 digits up to ₹5 crore.',
                      ),
                      value: _above5Crore,
                      onChanged: (value) =>
                          setState(() => _above5Crore = value),
                    ),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    key: const ValueKey('details-save'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save'),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      key: const ValueKey('details-all-settings'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => const BusinessSettingsPage(),
                        ),
                      ),
                      child: const Text('All business settings →'),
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
}

/// R8: the top card on More: the business's logo (initials only without
/// one), the full name on up to 2 lines, the GSTIN or city under it, and a
/// pencil that opens [BusinessDetailsPage].
class MoreBusinessCard extends StatelessWidget {
  const MoreBusinessCard({super.key, required this.profile, this.onEdit});

  final Map<String, String> profile;

  /// Null for an accountant's view-only login: no pencil.
  final VoidCallback? onEdit;

  static String initialsOf(String business) => business.trim().isEmpty
      ? 'S'
      : business
            .trim()
            .split(RegExp(r'\s+'))
            .where((word) => word.isNotEmpty)
            .take(2)
            .map((word) => word[0].toUpperCase())
            .join();

  /// The small line under the name: the GSTIN for a registered business,
  /// else the town.
  static String subtitleOf(Map<String, String> profile, {required bool gst}) {
    final gstin = (profile['gstin'] ?? '').trim();
    if (gst && gstin.isNotEmpty) return 'GSTIN $gstin';
    final city = (profile['city'] ?? '').trim();
    return city.isNotEmpty ? city : (profile['district'] ?? '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final business = (profile['name'] ?? '').trim();
    final subtitle = subtitleOf(
      profile,
      gst: BusinessSettings.isGstRegistered.value,
    );
    return Container(
      key: const ValueKey('more-business-card'),
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? SimplekColors.navyDeep
            : SimplekColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          BusinessLogo(profile: profile),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  business.isEmpty ? 'Your business' : business,
                  // Wraps (two lines for most names); never cut with '…'.
                  softWrap: true,
                  style: inter(17, FontWeight.w700, Colors.white),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: inter(13, FontWeight.w500, const Color(0xCCFFFFFF)),
                  ),
                ],
              ],
            ),
          ),
          if (onEdit != null)
            IconButton(
              key: const ValueKey('more-edit-business'),
              tooltip: 'Edit business profile',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(Icons.edit_outlined, color: Colors.white),
              onPressed: onEdit,
            ),
        ],
      ),
    );
  }
}

/// R8: the business's logo, or its initials when no logo is uploaded.
class BusinessLogo extends StatelessWidget {
  const BusinessLogo({
    super.key,
    required this.profile,
    this.size = 56,
    this.radius = 14,
    this.fontSize = 19,
  });

  final Map<String, String> profile;
  final double size;
  final double radius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final logo = profile['logoPath'] ?? '';
    final hasLogo = localFileExists(logo);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: hasLogo ? Colors.white : SimplekColors.orange,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: hasLogo
          ? Padding(
              key: const ValueKey('business-logo'),
              padding: EdgeInsets.all(size / 14),
              child: localImage(logo),
            )
          : Text(
              MoreBusinessCard.initialsOf(profile['name'] ?? ''),
              style: inter(fontSize, FontWeight.w700, SimplekColors.navy),
            ),
    );
  }
}
