import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fingerprint / face unlock for a device that is already signed in.
///
/// The password is still what signs an account in. Once signed in, the session
/// stays on the device and this lock guards it, so opening the app needs only
/// a fingerprint or face.
///
/// Rules (CR 26 Nov, login fixes L1):
/// * a login (password or email link) never asks for the fingerprint;
/// * C7 (13 Dec 2026): it is asked only when the app was last used longer
///   ago than "Lock after" (Immediately, 5 minutes, 30 minutes by default,
///   or 1 hour), whether it was closed or in the background. The last-used
///   time is kept on the phone;
/// * the choices are stored per account, so another account signing in on
///   the same phone doesn't inherit them.
abstract final class AppLock {
  static String _enabledKey(String user) => 'app_lock_enabled_$user';
  static String _offeredKey(String user) => 'app_lock_offer_shown_$user';
  static String _afterKey(String user) => 'app_lock_after_minutes_$user';
  static String _lastUsedKey(String user) => 'app_lock_last_used_$user';

  /// The "Lock after" choices, in minutes, and their labels.
  static const lockAfterChoices = <(int, String)>[
    (0, 'Immediately'),
    (5, '5 minutes'),
    (30, '30 minutes'),
    (60, '1 hour'),
  ];
  static const defaultLockAfterMinutes = 30;

  static final enabled = ValueNotifier(false);
  static final lockAfterMinutes = ValueNotifier(defaultLockAfterMinutes);

  /// When Simplek was last in use on this phone (null: never recorded).
  static DateTime? _lastUsed;
  static final _auth = LocalAuthentication();
  static String? _user;

  /// Set by a login that just happened, so the user is not asked twice in a
  /// row. Read and reset once, when the lock gate opens.
  static bool _unlockedThisSession = false;

  /// Reads the choice of [user] (null when signed out: off).
  static Future<void> load([String? user]) async {
    _user = user;
    if (user == null) {
      enabled.value = false;
      _lastUsed = null;
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    enabled.value = preferences.getBool(_enabledKey(user)) ?? false;
    lockAfterMinutes.value =
        preferences.getInt(_afterKey(user)) ?? defaultLockAfterMinutes;
    final last = preferences.getInt(_lastUsedKey(user));
    _lastUsed = last == null ? null : DateTime.fromMillisecondsSinceEpoch(last);
  }

  /// True when the fingerprint is due: the app was last used [lockAfter]
  /// or longer before [now], or the last use isn't known.
  static bool isDue(DateTime now, {DateTime? lastUsed, int? lockAfter}) {
    final last = lastUsed ?? _lastUsed;
    if (last == null) return true;
    final minutes = lockAfter ?? lockAfterMinutes.value;
    if (minutes <= 0) return true;
    return now.difference(last) >= Duration(minutes: minutes);
  }

  /// Records that the app is in use now (kept on the phone).
  static Future<void> markUsed([DateTime? at]) async {
    final now = at ?? DateTime.now();
    _lastUsed = now;
    final user = _user;
    if (user == null) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_lastUsedKey(user), now.millisecondsSinceEpoch);
  }

  static Future<void> setLockAfter(int minutes) async {
    lockAfterMinutes.value = minutes;
    final user = _user;
    if (user == null) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_afterKey(user), minutes);
  }

  /// True when this device has a fingerprint or face enrolled.
  static Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported() &&
          (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  /// Turning the lock on requires proving the fingerprint or face works.
  static Future<bool> setEnabled(bool value) async {
    if (value && !await authenticate('Confirm to turn on quick unlock')) {
      return false;
    }
    final user = _user;
    if (user != null) {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_enabledKey(user), value);
    }
    enabled.value = value;
    return true;
  }

  /// Call when a login has just succeeded (password or email link).
  static void markSignedInWithPassword() => _unlockedThisSession = true;

  /// For tests: whether the next lock gate will skip the lock.
  @visibleForTesting
  static bool get justSignedIn => _unlockedThisSession;

  static Future<bool> _shouldOffer() async {
    final user = _user;
    if (user == null || enabled.value || !await isAvailable()) return false;
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_offeredKey(user)) ?? false) return false;
    await preferences.setBool(_offeredKey(user), true);
    return true;
  }
}

/// Shows [child] only after the device owner has unlocked the app.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.child,
    required this.onUsePassword,
    this.onForgotPassword,
  });

  final Widget child;

  /// Called when the user prefers to sign in again with their password.
  final Future<void> Function() onUsePassword;

  /// "Forgot password?" under it (CR 19 Nov, change 2): logs out and opens
  /// the reset page.
  final Future<void> Function()? onForgotPassword;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _prompting = false;
  DateTime? _hiddenAt;

  /// Keeps the last-used time current while the app is open.
  Timer? _usedTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Decide first, then reset: a login that just happened skips the lock,
    // and so does an app used within "Lock after" (C7).
    _locked =
        AppLock.enabled.value &&
        !AppLock._unlockedThisSession &&
        AppLock.isDue(DateTime.now());
    AppLock._unlockedThisSession = false;
    if (!_locked) unawaited(AppLock.markUsed());
    _usedTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!_locked && _hiddenAt == null) unawaited(AppLock.markUsed());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_locked) {
        _unlock();
      } else {
        _offer();
      }
    });
  }

  @override
  void dispose() {
    _usedTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_hiddenAt == null && !_locked && !_prompting) {
        unawaited(AppLock.markUsed());
      }
      _hiddenAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final hiddenAt = _hiddenAt;
      _hiddenAt = null;
      if (AppLock.enabled.value &&
          !_locked &&
          !_prompting &&
          hiddenAt != null &&
          AppLock.isDue(DateTime.now(), lastUsed: hiddenAt)) {
        setState(() => _locked = true);
        _unlock();
      } else if (!_locked && !_prompting) {
        unawaited(AppLock.markUsed());
      }
    }
  }

  Future<void> _unlock() async {
    if (_prompting) return;
    _prompting = true;
    final ok = await AppLock.authenticate('Unlock Simplek');
    _prompting = false;
    _hiddenAt = null;
    if (ok) unawaited(AppLock.markUsed());
    if (ok && mounted) setState(() => _locked = false);
  }

  Future<void> _offer() async {
    if (!await AppLock._shouldOffer() || !mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.fingerprint, size: 44),
        title: const Text('Unlock faster next time?'),
        content: const Text(
          'Open Simplek with your fingerprint or face instead of typing your '
          'password. You can change this in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
    if (accepted == true) await AppLock.setEnabled(true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/branding/simplek-app-icon-hd.png',
                  width: 84,
                ),
                const SizedBox(height: 24),
                Text('Simplek is locked', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  'Use your fingerprint or face to continue.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Unlock'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: widget.onUsePassword,
                  child: const Text('Log in with password instead'),
                ),
                if (widget.onForgotPassword != null)
                  TextButton(
                    onPressed: widget.onForgotPassword,
                    child: const Text('Forgot password?'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings row for the lock. Hidden where the device has no biometrics.
class AppLockSetting extends StatefulWidget {
  const AppLockSetting({super.key});

  @override
  State<AppLockSetting> createState() => _AppLockSettingState();
}

class _AppLockSettingState extends State<AppLockSetting> {
  late final Future<bool> _available = AppLock.isAvailable();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _available,
    builder: (context, snapshot) {
      if (snapshot.data != true) return const SizedBox.shrink();
      return ValueListenableBuilder<bool>(
        valueListenable: AppLock.enabled,
        builder: (context, enabled, _) => Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _switch(context, enabled),
              if (enabled) const AppLockAfterChoice(),
            ],
          ),
        ),
      );
    },
  );

  Widget _switch(BuildContext context, bool enabled) =>
      ValueListenableBuilder<int>(
        valueListenable: AppLock.lockAfterMinutes,
        builder: (context, minutes, _) => SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: const Text('Fingerprint or face unlock'),
          subtitle: Text(appLockSummary(minutes)),
          value: enabled,
          onChanged: (value) async {
            final changed = await AppLock.setEnabled(value);
            if (!changed && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Could not confirm your fingerprint or face.'),
                ),
              );
            }
          },
        ),
      );
}

/// "Asked when Simplek hasn't been used for 30 minutes."
String appLockSummary(int minutes) => minutes <= 0
    ? 'Asked every time Simplek is opened.'
    : "Asked when Simplek hasn't been used for "
          '${AppLock.lockAfterChoices.firstWhere((c) => c.$1 == minutes, orElse: () => (minutes, '$minutes minutes')).$2}.';

/// Settings → App lock → "Lock after" (C7).
class AppLockAfterChoice extends StatelessWidget {
  const AppLockAfterChoice({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: AppLock.lockAfterMinutes,
    // R7 (20 Dec 2026): the label on its own line and the choice under
    // it, full width, so neither is squeezed on a narrow phone.
    builder: (context, minutes, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.timer_outlined,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Lock after',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: const ValueKey('app-lock-after'),
            initialValue: minutes,
            isExpanded: true,
            items: [
              for (final (value, label) in AppLock.lockAfterChoices)
                DropdownMenuItem(
                  value: value,
                  child: Text(
                    value == AppLock.defaultLockAfterMinutes
                        ? '$label (default)'
                        : label,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) AppLock.setLockAfter(value);
            },
          ),
        ],
      ),
    ),
  );
}
