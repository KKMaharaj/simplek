part of 'main.dart';

// Pieces shared by onboarding and Business Settings (CR-25 changes 1 to 4
// and 11): labelled text fields, the GSTIN lookup, and the business address
// with PIN code, State and District.

/// A text field with its label above the box (UI-25: no floating labels).
Widget _labeledText(
  TextEditingController controller,
  String label, {
  Key? key,
  bool required = false,
  bool optional = false,
  String? hint,
  String? helper,
  int lines = 1,
  int? maxLength,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
  Iterable<String>? autofillHints,
  TextCapitalization textCapitalization = TextCapitalization.none,
  ValueChanged<String>? onChanged,
  String? Function(String value)? validator,
  Widget? suffix,
  bool enabled = true,
  bool readOnly = false,
}) => LabeledField(
  key: key,
  label: label,
  required: required,
  optional: optional,
  child: Builder(
    builder: (context) => TextFormField(
      controller: controller,
      enabled: enabled,
      readOnly: readOnly,
      minLines: lines,
      maxLines: lines,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      style: const TextStyle(fontSize: 16),
      inputFormatters: [
        ...?inputFormatters,
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      autovalidateMode: AutovalidateMode.onUnfocus,
      onChanged: onChanged,
      validator: validator == null ? null : (value) => validator(value ?? ''),
      decoration: InputDecoration(
        hintText: hint,
        helperText: helper,
        suffixIcon: suffix,
        filled: true,
        fillColor: readOnly
            ? SimplekColors.lockedFieldFor(
                Theme.of(context).brightness == Brightness.dark,
              )
            : null,
      ),
    ),
  ),
);

/// Looks a GSTIN up through the `gstin-lookup` edge function. Returns the
/// provider's data, or throws a [StateError] with words for the user.
Future<Map<String, dynamic>> _lookupGstin(String gstin) async {
  try {
    final response = await Supabase.instance.client.functions
        .invoke('gstin-lookup', body: {'gstin': gstin})
        .timeout(const Duration(seconds: 15));
    final body = response.data;
    if (body is! Map || body['success'] != true || body['data'] is! Map) {
      throw StateError(
        body is Map
            ? body['error']?.toString() ?? 'GSTIN lookup failed.'
            : 'GSTIN lookup failed.',
      );
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  } on FunctionException catch (error) {
    throw StateError(
      error.details is Map
          ? error.details['error']?.toString() ?? 'GSTIN lookup failed.'
          : 'GSTIN lookup failed.',
    );
  } on TimeoutException {
    throw StateError('The GSTIN service did not answer. Please try again.');
  } catch (error) {
    // R9: say plainly that this needs internet.
    if (error is! StateError && _isOfflineError(error)) {
      throw StateError(gstinOffline);
    }
    rethrow;
  }
}

/// R9: a GSTIN check offline.
const gstinOffline =
    "Checking a GSTIN needs internet. Try again when you're online.";

/// The post offices for [pincode], from the `pincode-lookup` edge function.
/// R5: gives up after 5 seconds; any failure (no internet, not found, the
/// service down) throws a [StateError] with [pincodeNotFound].
Future<List<PostOffice>> _lookupPincode(String pincode) async {
  // R16: the demo reaches nothing outside the app.
  if (DemoMode.on) throw StateError(DemoMode.signUpMessage);
  try {
    final response = await Supabase.instance.client.functions
        .invoke('pincode-lookup', body: {'pincode': pincode})
        .timeout(const Duration(seconds: 5));
    final body = response.data;
    if (body is! Map || body['success'] != true || body['offices'] is! List) {
      throw StateError(pincodeNotFound);
    }
    final offices = [
      for (final office in (body['offices'] as List).cast<Map>())
        PostOffice(
          office['name']?.toString() ?? '',
          office['block']?.toString() ?? '',
          office['district']?.toString() ?? '',
          office['state']?.toString() ?? '',
        ),
    ];
    if (offices.isEmpty) throw StateError(pincodeNotFound);
    return offices;
  } catch (error) {
    if (error is StateError) rethrow;
    // R9: offline, say the lookup needs internet.
    throw StateError(_isOfflineError(error) ? pincodeOffline : pincodeNotFound);
  }
}

/// R9: the PIN code lookup offline.
const pincodeOffline =
    'The PIN code lookup needs internet. Choose the state and district yourself.';

/// R5: the one message for a PIN code that can't be looked up.
const pincodeNotFound =
    "Couldn't find this PIN code. Choose the state and district yourself.";

String? _pincodeError(String value, {bool required = true}) {
  final pin = value.trim();
  if (pin.isEmpty) return required ? 'Enter the PIN code' : null;
  return RegExp(r'^[1-9][0-9]{5}$').hasMatch(pin)
      ? null
      : 'Enter a 6-digit PIN code that does not start with 0';
}

/// The business address being edited, split into the fields of
/// BUILD-STANDARDS section 2. Country is always India.
class _AddressDraft {
  _AddressDraft.fromProfile(Map<String, String> profile)
    : line1 = TextEditingController(
        text: (profile['addressLine1'] ?? '').trim().isNotEmpty
            ? profile['addressLine1']
            // Businesses set up before 25 Nov 2026 had one free-text box.
            : profile['address'],
      ),
      line2 = TextEditingController(text: profile['addressLine2']),
      landmark = TextEditingController(text: profile['landmark']),
      city = TextEditingController(text: profile['city']),
      pincode = TextEditingController(text: profile['pincode']),
      state = stateNamed(profile['businessState'] ?? '')?.name,
      district = (profile['district'] ?? '').trim().isEmpty
          ? null
          : profile['district']!.trim();

  final TextEditingController line1, line2, landmark, city, pincode;
  String? state;
  String? district;

  /// True for a business that set up before the address was split: the
  /// district or PIN code still has to be chosen.
  bool get incomplete =>
      (district ?? '').isEmpty || pincode.text.trim().isEmpty;

  Map<String, String> toProfile() => {
    'addressLine1': line1.text.trim(),
    'addressLine2': line2.text.trim(),
    'landmark': landmark.text.trim(),
    'city': city.text.trim(),
    'district': district ?? '',
    'pincode': pincode.text.trim(),
    'businessState': state ?? '',
    'address': composeBusinessAddress(
      line1: line1.text,
      line2: line2.text,
      landmark: landmark.text,
      city: city.text,
      district: district ?? '',
      state: state ?? '',
      pincode: pincode.text,
    ),
  };

  void dispose() {
    for (final controller in [line1, line2, landmark, city, pincode]) {
      controller.dispose();
    }
  }
}

/// PIN code first, then address lines, City, State and District
/// (CR-25 change 11). [lockedState] is the state from a registered
/// business's GSTIN: shown read-only.
class _BusinessAddressFields extends StatefulWidget {
  const _BusinessAddressFields({
    required this.draft,
    this.lockedState,
    this.onChanged,
  });

  final _AddressDraft draft;
  final String? lockedState;

  /// R9: told after the state or district changes (Settings' Save).
  final VoidCallback? onChanged;

  @override
  State<_BusinessAddressFields> createState() => _BusinessAddressFieldsState();
}

class _BusinessAddressFieldsState extends State<_BusinessAddressFields> {
  bool _lookingUp = false;
  String? _lookupMessage;
  bool _lookupFailed = false;
  String _lastLookedUp = '';

  /// Used when the state has no district list loaded: the district is typed.
  late final _districtText = TextEditingController(text: widget.draft.district);

  _AddressDraft get _draft => widget.draft;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.onChanged?.call();
  }

  @override
  void dispose() {
    _districtText.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    IndiaDistricts.load(
      () => rootBundle.loadString(IndiaDistricts.assetPath),
    ).then((_) {
      if (mounted) setState(() {});
    });
    _applyLockedState();
  }

  @override
  void didUpdateWidget(covariant _BusinessAddressFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lockedState != widget.lockedState) _applyLockedState();
  }

  void _applyLockedState() {
    final locked = widget.lockedState;
    if (locked == null || locked == _draft.state) return;
    _draft.state = locked;
    if (_draft.district != null &&
        IndiaDistricts.match(locked, _draft.district!) == null) {
      _draft.district = null;
    }
  }

  void _setState(String? state) {
    setState(() {
      if (state != _draft.state) {
        _draft.district = null;
        _districtText.clear();
      }
      _draft.state = state;
    });
  }

  Future<void> _lookup({bool force = false}) async {
    final pin = _draft.pincode.text.trim();
    if (_pincodeError(pin) != null) return;
    if (!force && pin == _lastLookedUp) return;
    _lastLookedUp = pin;
    setState(() {
      _lookingUp = true;
      _lookupMessage = null;
      _lookupFailed = false;
    });
    try {
      await IndiaDistricts.load(
        () => rootBundle.loadString(IndiaDistricts.assetPath),
      );
      final offices = await _lookupPincode(pin);
      if (!mounted) return;
      final found = PinAddress.from(offices);
      // A GST business's state comes from its GSTIN: a PIN in another state
      // fills nothing but says so.
      final locked = widget.lockedState;
      if (found.state == null || (locked != null && found.state != locked)) {
        setState(() {
          _lookupFailed = true;
          _lookupMessage = found.state == null
              ? pincodeNotFound
              : 'This PIN code is in ${found.state}, but your GSTIN is from $locked. Check the PIN code.';
        });
        return;
      }
      // R5: stop the spinner before any question.
      setState(() => _lookingUp = false);
      var district = found.district;
      if (found.districts.length > 1) {
        // Rare: the PIN crosses a district line. Choose between those only.
        district = await showDialog<String>(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            title: Text('Which district is your address in?'),
            children: [
              for (final option in found.districts)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(dialogContext).pop(option),
                  child: Text(option),
                ),
            ],
          ),
        );
        if (!mounted) return;
      }
      setState(() {
        _draft.state = found.state;
        final city =
            found.cityFor(district) ??
            (found.districts.isEmpty
                ? null
                : found.cityFor(found.districts.first));
        if (city != null) _draft.city.text = city;
        _draft.district = district;
        _districtText.text = district ?? '';
        _lookupMessage = district == null
            ? 'City and state filled from the PIN code. Choose your district.'
            : 'City, district and state filled from the PIN code. You can change them.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _lookupFailed = true;
        _lookupMessage = error is StateError ? error.message : pincodeNotFound;
      });
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = _draft.state;
    final districts = state == null
        ? const <String>[]
        : IndiaDistricts.of(state);
    const gap = SizedBox(height: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labeledText(
          _draft.pincode,
          'PIN code',
          required: true,
          hint: '6 digits, e.g. 577201',
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.postalCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          validator: _pincodeError,
          onChanged: (value) {
            if (value.trim().length == 6) _lookup();
          },
          suffix: _lookingUp
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : null,
        ),
        if (_lookupMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _lookupMessage!,
                    style: TextStyle(
                      fontSize: 13,
                      color: _lookupFailed
                          ? theme.colorScheme.error
                          : SimplekColors.skyText,
                    ),
                  ),
                ),
                if (_lookupFailed)
                  TextButton(
                    onPressed: _lookingUp ? null : () => _lookup(force: true),
                    child: const Text('Retry'),
                  ),
              ],
            ),
          ),
        gap,
        _labeledText(
          _draft.line1,
          'Address line 1',
          required: true,
          hint: 'House or flat, building',
          autofillHints: const [AutofillHints.streetAddressLine1],
          textCapitalization: TextCapitalization.words,
          maxLength: 150,
          validator: (value) => value.trim().length < 3
              ? 'Enter the house or flat and building'
              : null,
        ),
        gap,
        _labeledText(
          _draft.line2,
          'Address line 2',
          optional: true,
          hint: 'Street, area',
          autofillHints: const [AutofillHints.streetAddressLine2],
          textCapitalization: TextCapitalization.words,
          maxLength: 150,
        ),
        gap,
        _labeledText(
          _draft.landmark,
          'Landmark',
          optional: true,
          hint: 'e.g. Opposite the bus stand',
          textCapitalization: TextCapitalization.words,
          maxLength: 150,
        ),
        gap,
        _labeledText(
          _draft.city,
          'City / Town',
          required: true,
          autofillHints: const [AutofillHints.addressCity],
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          validator: (value) =>
              value.trim().length < 2 ? 'Enter the city or town' : null,
        ),
        gap,
        SearchableStateField(
          label: 'State',
          required: true,
          value: state,
          readOnly: widget.lockedState != null,
          helperText: widget.lockedState != null ? 'From your GSTIN' : null,
          onChanged: widget.lockedState != null ? null : _setState,
          validator: (value) => value == null ? 'Select the state' : null,
        ),
        gap,
        if (state != null && districts.isEmpty)
          _labeledText(
            _districtText,
            'District',
            required: true,
            textCapitalization: TextCapitalization.words,
            maxLength: 100,
            onChanged: (value) =>
                _draft.district = value.trim().isEmpty ? null : value.trim(),
            validator: (value) =>
                value.trim().length < 2 ? 'Enter the district' : null,
          )
        else
          SearchablePickerField(
            label: 'District',
            required: true,
            options: districts,
            value: _draft.district,
            hint: state == null ? 'Choose the state first' : 'Select district',
            searchHint: 'Search districts',
            emptyText: 'No matching districts',
            onChanged: state == null || districts.isEmpty
                ? null
                : (value) {
                    setState(() => _draft.district = value);
                  },
            validator: (value) => value == null || value.isEmpty
                ? (state == null
                      ? 'Choose the state, then the district'
                      : 'Select the district')
                : null,
          ),
      ],
    );
  }
}

/// The state name from a GSTIN once it is complete and valid, else null.
String? _gstinState(String gstin) =>
    isValidGstin(gstin) ? stateFromGstin(gstin)?.name : null;

String? _mobileError(String value) {
  final phone = _normaliseIndianMobile(value);
  return phone.isEmpty || RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone)
      ? null
      : 'Enter a 10-digit mobile number';
}

/// Puts the registered address from a GSTIN lookup into an empty address:
/// the text before the PIN into line 1 (up to 150 characters) and the PIN.
void _fillAddressFromGst(_AddressDraft draft, String address) {
  final text = address.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty || draft.line1.text.trim().isNotEmpty) return;
  final pin = RegExp(r'\b([1-9][0-9]{5})\b').allMatches(text).lastOrNull;
  var street = pin == null ? text : text.substring(0, pin.start);
  street = street.replaceAll(RegExp(r'[\s,-]+$'), '');
  if (street.length > 150) {
    final cut = street.lastIndexOf(',', 150);
    street = street.substring(0, cut > 40 ? cut : 150);
  }
  draft.line1.text = _titleCase(street.toLowerCase());
  if (pin != null && draft.pincode.text.trim().isEmpty) {
    draft.pincode.text = pin.group(1)!;
  }
}

// C10 (13 Dec 2026): one PAN = one Simplek account. ----------------------

/// "This PAN is already used in a Simplek account. …" (also the server's).
const panTakenMessage =
    'This PAN is already used in a Simplek account. To get back into that '
    'account, use Forgot password or contact us at support.simplek@gmail.com. '
    'Or enter a different PAN.';

/// A GST business's PAN: characters 3–12 of its GSTIN, or null.
String? panFromGstin(String gstin) {
  final value = gstin.trim().toUpperCase();
  if (value.length < 12) return null;
  final pan = value.substring(2, 12);
  return RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(pan) ? pan : null;
}

/// PAN is compulsory: upper-case, AAAAA9999A.
String? panError(String value) {
  final pan = value.trim().toUpperCase();
  if (pan.isEmpty) return 'Enter your PAN';
  return RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(pan)
      ? null
      : 'Enter a valid PAN, e.g. ABCDE1234F';
}

/// True when the server refused a PAN that another account uses.
bool isPanTakenError(Object error) =>
    error is PostgrestException &&
    (error.hint == 'PAN_TAKEN' ||
        error.message.startsWith('This PAN is already used'));

/// Asks the server whether [pan] is free for this account. When it can't
/// be asked (offline), says yes: the server checks again when saving.
Future<bool> panAvailable(String pan) async {
  try {
    final result = await Supabase.instance.client.rpc(
      'pan_available',
      params: {'p_pan': pan.trim().toUpperCase()},
    );
    return result != false;
  } catch (_) {
    return true;
  }
}

/// The "PAN already used" message, with the way back into that account.
Future<void> showPanTaken(BuildContext context) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    title: const Text('PAN already used'),
    content: const Text(panTakenMessage),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(dialog),
        child: const Text('OK'),
      ),
    ],
  ),
);

/// The PAN field for onboarding and Business Settings: compulsory; for a
/// GST business it is taken from the GSTIN and locked.
Widget _panField(TextEditingController controller, {required bool gst}) =>
    _labeledText(
      controller,
      'PAN',
      key: const ValueKey('business-pan'),
      required: true,
      hint: 'e.g. ABCDE1234F',
      helper: gst
          ? 'Taken from your GSTIN.'
          : 'One PAN can have only one Simplek account.',
      readOnly: gst,
      inputFormatters: upperCaseCodeFormatters(10),
      validator: panError,
    );

/// C10: a business set up before PAN was compulsory adds it before its next
/// new invoice. True when there is a PAN (or nothing to ask: no business
/// yet, or view-only); false when the user chose not to add it now.
Future<bool> ensureBusinessPan(BuildContext context) async {
  final profile = BusinessSettings.profile.value;
  if (BusinessAccess.readOnly ||
      (profile['name'] ?? '').trim().isEmpty ||
      (profile['pan'] ?? '').trim().isNotEmpty) {
    return true;
  }
  final controller = TextEditingController(
    text: panFromGstin(profile['gstin'] ?? '') ?? '',
  );
  final formKey = GlobalKey<FormState>();
  final gst = panFromGstin(profile['gstin'] ?? '') != null;
  try {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) {
        var saving = false;
        return StatefulBuilder(
          builder: (dialog, setState) => AlertDialog(
            title: const Text('Add your PAN'),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your PAN is now needed in your business profile. One PAN '
                    'can have only one Simplek account.',
                  ),
                  const SizedBox(height: 14),
                  _panField(controller, gst: gst),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialog, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        final pan = controller.text.trim().toUpperCase();
                        setState(() => saving = true);
                        try {
                          if (!await panAvailable(pan)) {
                            if (dialog.mounted) await showPanTaken(dialog);
                            return;
                          }
                          await BusinessSettings.savePan(pan);
                          if (dialog.mounted) Navigator.pop(dialog, true);
                        } catch (error) {
                          if (!dialog.mounted) return;
                          if (isPanTakenError(error)) {
                            await showPanTaken(dialog);
                          } else {
                            ScaffoldMessenger.of(dialog).showSnackBar(
                              SnackBar(
                                content: Text(
                                  _connectionMessage(
                                    error,
                                    fallback: 'Unable to save the PAN.',
                                  ),
                                ),
                              ),
                            );
                          }
                        } finally {
                          if (dialog.mounted) setState(() => saving = false);
                        }
                      },
                child: const Text('Save PAN'),
              ),
            ],
          ),
        );
      },
    );
    return saved == true;
  } finally {
    controller.dispose();
  }
}

// C6 (13 Dec 2026): "Set up later". -------------------------------------

/// True when this account has no business profile yet (set up later) and
/// works in its own business, not one shared with it.
bool get businessNotSetUp =>
    !BusinessAccess.readOnly &&
    BusinessAccess.viewing.value == null &&
    (BusinessSettings.profile.value['name'] ?? '').trim().isEmpty &&
    Supabase.instance.client.auth.currentUser != null;

BusinessOnboardingPage _setUpPage({
  required bool minimal,
  required Future<void> Function() onFinished,
}) {
  final meta =
      Supabase.instance.client.auth.currentUser?.userMetadata ?? const {};
  return BusinessOnboardingPage(
    ownerName: meta['full_name']?.toString() ?? '',
    businessName: meta['business_name']?.toString() ?? '',
    mobile: meta['mobile']?.toString() ?? '',
    minimal: minimal,
    onFinished: onFinished,
  );
}

/// C6: before a first invoice or quotation, only the minimum: business
/// name, PAN, GST and address. True when the business is set up.
Future<bool> ensureBusinessSetUp(BuildContext context) async {
  bool notSetUp;
  try {
    notSetUp = businessNotSetUp;
  } catch (_) {
    return true; // no server (tests)
  }
  if (!notSetUp) return true;
  final done = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (route) => _setUpPage(
        minimal: true,
        onFinished: () async {
          await BusinessSettings.syncFromCloud();
          if (route.mounted) Navigator.of(route).pop(true);
        },
      ),
    ),
  );
  return done == true;
}

/// C6: "Finish setting up your business to make invoices" on Home after
/// "Set up later".
class SetUpLaterBanner extends StatelessWidget {
  const SetUpLaterBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: BusinessSettings.profile,
    builder: (context, _, _) {
      bool show;
      try {
        show = businessNotSetUp;
      } catch (_) {
        show = false;
      }
      if (!show) return const SizedBox.shrink();
      return Material(
        color: SimplekColors.orange.withValues(alpha: 0.12),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.storefront_outlined),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Finish setting up your business to make invoices',
                  ),
                ),
                TextButton(
                  key: const ValueKey('finish-set-up'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (route) => _setUpPage(
                        minimal: false,
                        onFinished: () async {
                          await BusinessSettings.syncFromCloud();
                          if (route.mounted) Navigator.of(route).pop();
                        },
                      ),
                    ),
                  ),
                  child: const Text('Finish set-up'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
