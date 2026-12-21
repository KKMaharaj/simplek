part of 'main.dart';

// Round 2, R16: what the demo shows on screen. The banner, always on top,
// and the note for actions that reach outside the app.

/// The banner above every screen of the demo, then the app.
class DemoFrame extends StatelessWidget {
  const DemoFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final link = inter(
      13.5,
      FontWeight.w700,
      dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText,
    ).copyWith(decoration: TextDecoration.underline);
    final banner = Material(
      color: dark ? const Color(0xFF14233F) : const Color(0xFFFFF4E8),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: Wrap(
            key: const ValueKey('demo-banner'),
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              Text(
                "You're trying a demo with a sample business. Nothing is saved.",
                style: inter(
                  13.5,
                  FontWeight.w500,
                  theme.colorScheme.onSurface,
                ),
              ),
              TextButton(
                key: const ValueKey('demo-start-free'),
                onPressed: DemoMode.startFree,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: link,
                ),
                child: const Text('Start free'),
              ),
              Text('·', style: theme.textTheme.bodyMedium),
              TextButton(
                key: const ValueKey('demo-reset'),
                onPressed: DemoMode.reset,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: link,
                ),
                child: const Text('Reset demo'),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        banner,
        // The app below starts under the banner, so its own top padding
        // (the phone's status bar) is already taken.
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

/// True (after saying so) when the demo can't do this: it reaches outside
/// the app. "This works after you sign up. Start free".
bool demoBlocked(BuildContext context) {
  if (!DemoMode.on) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      key: const ValueKey('demo-blocked'),
      content: const Text(DemoMode.signUpMessage),
      action: SnackBarAction(
        label: 'Start free',
        onPressed: DemoMode.startFree,
      ),
    ),
  );
  return true;
}
