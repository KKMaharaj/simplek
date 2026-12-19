part of 'main.dart';

// Round 2, R9 (20 Dec 2026): clear saving on Settings. Business settings
// wait for Save (enabled only when something changed); leaving with unsaved
// changes asks first. Device preferences apply at once with an "Applied" tick.

/// The words of the unsaved-changes question.
const unsavedChangesMessage = 'You have unsaved changes.';

/// The screen with unsaved changes, if any, asks before the app leaves it:
/// the Back button, the sidebar on the web and the bottom bar on phones.
abstract final class UnsavedChanges {
  static Future<bool> Function()? _guard;

  static void register(Future<bool> Function() guard) => _guard = guard;

  static void unregister(Future<bool> Function() guard) {
    if (_guard == guard) _guard = null;
  }

  /// True when the app may leave the screen: nothing unsaved, or the user
  /// saved or discarded the changes.
  static Future<bool> mayLeave() async {
    final guard = _guard;
    return guard == null ? true : await guard();
  }
}

enum UnsavedChoice { save, discard, keepEditing }

/// "You have unsaved changes. Save / Discard / Keep editing". Closing the
/// dialog any other way keeps editing.
Future<UnsavedChoice> askUnsavedChanges(BuildContext context) async =>
    await showDialog<UnsavedChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text(unsavedChangesMessage),
        actions: [
          TextButton(
            key: const ValueKey('unsaved-keep-editing'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.keepEditing),
            child: const Text('Keep editing'),
          ),
          TextButton(
            key: const ValueKey('unsaved-discard'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.discard),
            child: const Text('Discard'),
          ),
          FilledButton(
            key: const ValueKey('unsaved-save'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.save),
            child: const Text('Save'),
          ),
        ],
      ),
    ) ??
    UnsavedChoice.keepEditing;

/// A small "✓ Applied" that shows for two seconds each time [listenable]
/// changes: for preferences that take effect at once.
class AppliedTick extends StatefulWidget {
  const AppliedTick({super.key, required this.listenable});

  final Listenable listenable;

  @override
  State<AppliedTick> createState() => _AppliedTickState();
}

class _AppliedTickState extends State<AppliedTick> {
  bool _shown = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant AppliedTick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    _hide?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    _hide?.cancel();
    setState(() => _shown = true);
    _hide = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _shown = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: Motion.fast,
      child: Semantics(
        liveRegion: true,
        label: _shown ? 'Applied' : null,
        child: Container(
          key: const ValueKey('applied-tick'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_rounded, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                'Applied',
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
