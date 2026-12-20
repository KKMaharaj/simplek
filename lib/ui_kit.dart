/// Shared pieces of the 25 Nov 2026 look (UI_REDESIGN_2026-11-25.md,
/// docs/design/Main.png): press feedback, status chips, list rows, coloured
/// icon tiles and the square top-bar buttons. Screens use these instead of
/// styling each widget by hand.
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'motion.dart';

bool get _isPhone =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Every tappable card, row or tile: shrinks while pressed and springs back
/// (motion.dart rule 3), flashes sky tint, shows a 2 px orange outline under
/// keyboard focus, and gives a light haptic tick on a phone.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.color,
    this.semanticLabel,
    this.pressedScale = Motion.pressScale,
  });

  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;

  /// How small it gets while pressed. Full-width list rows use
  /// [Motion.rowPressScale].
  final double pressedScale;

  /// Background; transparent when null.
  final Color? color;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: enabled,
      label: widget.semanticLabel,
      child: PressScale(
        pressed: _pressed,
        scale: widget.pressedScale,
        child: Material(
          color: widget.color ?? Colors.transparent,
          borderRadius: widget.borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: widget.borderRadius,
            onTap: enabled
                ? () {
                    if (_isPhone) HapticFeedback.lightImpact();
                    widget.onTap!();
                  }
                : null,
            onTapDown: enabled ? (_) => _setPressed(true) : null,
            onTapUp: enabled ? (_) => _setPressed(false) : null,
            onTapCancel: () => _setPressed(false),
            onFocusChange: (value) => setState(() => _focused = value),
            highlightColor: dark
                ? const Color(0x33BFE6FF)
                : SimplekColors.skyTint,
            splashColor: Colors.transparent,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius,
                border: _focused
                    ? Border.all(color: SimplekColors.orange, width: 2)
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A white card with a thin border and 16 px corners (no heavy shadow).
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }
}

/// The colours of one status chip.
({Color background, Color text}) statusColors(String status, bool dark) {
  switch (status.toLowerCase()) {
    case 'paid':
    case 'accepted':
      return dark
          ? (background: const Color(0x337CCBFF), text: SimplekColors.sky)
          : (background: SimplekColors.skyTint, text: SimplekColors.skyText);
    case 'partial':
    case 'overdue':
      return dark
          ? (
              background: const Color(0x33F26B1D),
              text: SimplekColors.orangeOnDark,
            )
          : (
              background: SimplekColors.orangeTint,
              text: SimplekColors.orangeText,
            );
    case 'sent':
      return dark
          ? (background: const Color(0x33E7ECF5), text: Colors.white)
          : (background: SimplekColors.navyTint, text: SimplekColors.navy2);
    default:
      return dark
          ? (background: const Color(0x22FFFFFF), text: SimplekColors.darkMuted)
          : (background: SimplekColors.grey, text: SimplekColors.slate);
  }
}

/// R12 (20 Dec 2026): "● Unpaid", "● Part paid": small coloured text with a
/// dot, no pill and no extra row height. The word is always shown, so colour
/// is never the only signal. Invoice statuses use the new names ("sent" is
/// Unpaid, "partial" is Part paid); others (quotations, plans) keep theirs.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  /// The word shown for a stored status.
  static String wordFor(String status) => switch (status.toLowerCase()) {
    'sent' || 'unpaid' => InvoiceState.unpaid.word,
    'partial' || 'part_paid' || 'part paid' => InvoiceState.partPaid.word,
    '' => '',
    final other => other[0].toUpperCase() + other.substring(1),
  };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final key = status.toLowerCase();
    final color = switch (key) {
      'sent' || 'unpaid' => invoiceStateColor(InvoiceState.unpaid, dark),
      'partial' ||
      'part_paid' ||
      'part paid' => invoiceStateColor(InvoiceState.partPaid, dark),
      'paid' || 'accepted' => invoiceStateColor(InvoiceState.paid, dark),
      'overdue' ||
      'expired' ||
      'rejected' => invoiceStateColor(InvoiceState.overdue, dark),
      _ => statusColors(status, dark).text,
    };
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '● ',
            style: TextStyle(fontSize: 10, color: color),
          ),
          TextSpan(text: wordFor(status)),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      style: inter(12.5, FontWeight.w600, color),
    );
  }
}

/// R4 (20 Dec 2026): a notice on a tint, such as "Choose your district and
/// PIN code…", readable in light and dark mode (text 4.5:1 or more).
enum NoticeTone { info, warning, error }

class NoticeBox extends StatelessWidget {
  const NoticeBox({
    super.key,
    required this.message,
    this.tone = NoticeTone.warning,
    this.icon,
    this.action,
  });
  final String message;
  final NoticeTone tone;
  final IconData? icon;

  /// An optional button under the message, e.g. "Fix".
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final (Color background, Color accent) = switch (tone) {
      NoticeTone.info =>
        dark
            ? (const Color(0x337CCBFF), SimplekColors.sky)
            : (SimplekColors.skyTint, SimplekColors.skyText),
      NoticeTone.warning =>
        dark
            ? (const Color(0x33F26B1D), SimplekColors.orangeOnDark)
            : (SimplekColors.orangeTint, SimplekColors.orangeText),
      NoticeTone.error =>
        dark
            ? (const Color(0x33E5484D), SimplekColors.dangerOnDark)
            : (const Color(0xFFFDECEC), SimplekColors.dangerText),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ??
                switch (tone) {
                  NoticeTone.info => Icons.info_outline,
                  NoticeTone.warning => Icons.info_outline,
                  NoticeTone.error => Icons.error_outline,
                },
            color: accent,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 4), action!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The three tints that icon tiles and initials cycle through.
enum TileTone { orange, sky, navy }

({Color background, Color foreground}) toneColors(
  TileTone tone,
  bool dark,
) => switch (tone) {
  TileTone.orange =>
    dark
        ? (
            background: const Color(0x33F26B1D),
            foreground: SimplekColors.orangeOnDark,
          )
        : (
            background: SimplekColors.orangeTint,
            foreground: SimplekColors.orangeText,
          ),
  TileTone.sky =>
    dark
        ? (background: const Color(0x337CCBFF), foreground: SimplekColors.sky)
        : (
            background: SimplekColors.skyTint,
            foreground: SimplekColors.skyText,
          ),
  TileTone.navy =>
    dark
        ? (background: const Color(0x33E7ECF5), foreground: Colors.white)
        : (background: SimplekColors.navyTint, foreground: SimplekColors.navy2),
};

/// A stable tone for a name, so a customer keeps its colour.
TileTone toneFor(String text) =>
    TileTone.values[text.trim().isEmpty ? 0 : text.trim().codeUnitAt(0) % 3];

/// A rounded square with an icon on a tint.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.tone = TileTone.orange,
    this.size = 44,
  });
  final IconData icon;
  final TileTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(
      tone,
      Theme.of(context).brightness == Brightness.dark,
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(size * 0.27),
      ),
      child: Icon(icon, color: colors.foreground, size: size * 0.5),
    );
  }
}

/// A rounded square with the first letter of a name.
class InitialTile extends StatelessWidget {
  const InitialTile(this.name, {super.key, this.size = 42});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(
      toneFor(name),
      Theme.of(context).brightness == Brightness.dark,
    );
    final initial = name.trim().isEmpty ? '#' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(size * 0.27),
      ),
      child: Text(
        initial,
        style: inter(size * 0.4, FontWeight.w700, colors.foreground),
      ),
    );
  }
}

/// One list row: a leading tile, a name and a detail line, and a trailing
/// amount or chip. Text never wraps into its neighbours.
class ListRowTile extends StatelessWidget {
  const ListRowTile({
    super.key,
    this.leading,
    required this.title,
    this.subtitle = '',
    this.trailingTop,
    this.trailingBottom,
    this.trailing,
    this.onTap,
    this.showChevron = false,
  });

  /// R11: lists of customers, items and documents have none (no letter
  /// boxes); menus such as More keep their icons.
  final Widget? leading;
  final String title;
  final String subtitle;

  /// Usually the amount.
  final Widget? trailingTop;

  /// Usually a [StatusChip].
  final Widget? trailingBottom;

  /// Replaces the two trailing slots, e.g. a menu button.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      pressedScale: Motion.rowPressScale,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            // R11: names wrap; the amount stays level with the first line.
            crossAxisAlignment: leading == null
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // R11: never cut with "…"; long names wrap.
                    Text(title, style: theme.textTheme.titleMedium),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else if (trailingTop != null || trailingBottom != null) ...[
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ?trailingTop,
                    if (trailingTop != null && trailingBottom != null)
                      const SizedBox(height: 5),
                    ?trailingBottom,
                  ],
                ),
              ],
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rows inside one bordered card, with thin dividers between them. Rows come
/// in 40 ms apart the first time the list shows (motion.dart rule 2).
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SectionCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const Divider(height: 1),
          StaggerIn(
            // Keeps keyed rows matched to their own animation state.
            key: child.key == null ? null : ValueKey(child.key),
            index: index,
            child: child,
          ),
        ],
      ],
    ),
  );
}

/// A risky action such as "Delete my account": on its own card, last on
/// the screen, in red, with no arrow (settings rule 4, 11 Dec 2026). [note]
/// is a short line under it, e.g. how long there is to change your mind.
class DangerAction extends StatelessWidget {
  const DangerAction({
    super.key,
    required this.label,
    required this.onTap,
    this.note,
  });
  final String label;
  final VoidCallback? onTap;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final red = SimplekColors.dangerFor(theme.brightness == Brightness.dark);
    final colour = onTap == null ? red.withValues(alpha: 0.5) : red;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: onTap,
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: inter(15.5, FontWeight.w600, colour),
            ),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 6),
          Text(
            note!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

/// A filled button that turns into a spinner while [onPressed] runs, then a
/// check and [doneLabel] for a moment when it returns true (button rule 1,
/// 12 Dec 2026). When it returns false (say, a field is wrong) it just goes
/// back to normal.
class ProgressButton extends StatefulWidget {
  const ProgressButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busyLabel = 'Saving…',
    this.doneLabel = 'Saved',
  });
  final String label;
  final IconData icon;
  final String busyLabel;
  final String doneLabel;
  final Future<bool> Function()? onPressed;

  @override
  State<ProgressButton> createState() => _ProgressButtonState();
}

enum _Phase { idle, busy, done }

class _ProgressButtonState extends State<ProgressButton> {
  _Phase _phase = _Phase.idle;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    if (_phase == _Phase.busy) return;
    _reset?.cancel();
    setState(() => _phase = _Phase.busy);
    var ok = false;
    try {
      ok = await widget.onPressed!();
    } finally {
      if (mounted) {
        setState(() => _phase = ok ? _Phase.done : _Phase.idle);
        if (ok) {
          // Firmer than a normal tap: it is a confirmation (app-feel rule 4).
          unawaited(HapticFeedback.mediumImpact());
          _reset = Timer(const Duration(milliseconds: 1600), () {
            if (mounted) setState(() => _phase = _Phase.idle);
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = switch (_phase) {
      _Phase.busy => Builder(
        key: const ValueKey('busy'),
        builder: (context) => SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: IconTheme.of(context).color,
          ),
        ),
      ),
      _Phase.done => const Icon(Icons.check_rounded, key: ValueKey('done')),
      _Phase.idle => Icon(widget.icon, key: const ValueKey('idle')),
    };
    final label = switch (_phase) {
      _Phase.busy => widget.busyLabel,
      _Phase.done => widget.doneLabel,
      _Phase.idle => widget.label,
    };
    return FilledButton.icon(
      // Stays coloured while busy; a second press is ignored.
      onPressed: widget.onPressed == null ? null : _run,
      icon: AnimatedSwitcher(
        duration: Motion.base,
        switchInCurve: Motion.spring,
        switchOutCurve: Motion.easeOut,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: icon,
      ),
      label: AnimatedSwitcher(
        duration: Motion.fast,
        child: Text(label, key: ValueKey(label)),
      ),
    );
  }
}

/// "Copy" that says "Copied" with a check for a moment, then goes back
/// (button rule 7, 12 Dec 2026).
class CopyButton extends StatefulWidget {
  const CopyButton({super.key, required this.text, this.label = 'Copy'});
  final String text;
  final String label;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    unawaited(HapticFeedback.selectionClick());
    if (!mounted) return;
    _reset?.cancel();
    setState(() => _copied = true);
    _reset = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _copy,
    icon: AnimatedSwitcher(
      duration: Motion.base,
      switchInCurve: Motion.spring,
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: Icon(
        _copied ? Icons.check_rounded : Icons.copy_rounded,
        key: ValueKey(_copied),
        size: 18,
      ),
    ),
    label: Text(_copied ? 'Copied' : widget.label),
  );
}

/// The 44 px square outline icon button used in top bars.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(12),
        color: scheme.surface,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Icon(icon, size: 22, color: scheme.onSurface),
        ),
      ),
    );
  }
}

/// Section heading in small orange capitals ("BRANDING", "NOVEMBER 2026").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.muted = false});
  final String text;

  /// Slate instead of orange, for month groups in lists.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: inter(
          12.5,
          FontWeight.w700,
          muted
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : (dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText),
        ).copyWith(letterSpacing: 0.8),
      ),
    );
  }
}

/// A small tile with a label and a figure ("To collect ₹19,800.00").
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.tone,
    this.filled = false,
  });
  final String label;
  final String value;

  /// Tint and label colour; null for a plain white tile.
  final TileTone? tone;

  /// Navy tile with white text (Reports "Sales").
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = tone == null ? null : toneColors(tone!, dark);
    final background = filled
        ? (dark ? SimplekColors.navyDeep : SimplekColors.navy)
        : colors?.background ?? theme.colorScheme.surface;
    final labelColor = filled
        ? SimplekColors.sky
        : colors?.foreground ?? theme.colorScheme.onSurfaceVariant;
    final valueColor = filled ? Colors.white : theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: tone == null && !filled
            ? Border.all(color: theme.colorScheme.outlineVariant)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: inter(13, FontWeight.w600, labelColor),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: inter(19, FontWeight.w700, valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// The orange floating "Create" style button with its label always visible.
class CreateButton extends StatelessWidget {
  const CreateButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add,
    this.collapsed,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  /// R11 (20 Dec 2026): true while the list is scrolled away from its top;
  /// the button is then a round "+" so it covers less of the rows.
  final ValueListenable<bool>? collapsed;

  @override
  Widget build(BuildContext context) {
    final collapsed = this.collapsed;
    Widget button(bool small) => FloatingActionButton.extended(
      heroTag: null,
      onPressed: onPressed,
      tooltip: small ? label : null,
      isExtended: !small,
      extendedPadding: small ? const EdgeInsets.all(16) : null,
      icon: Icon(icon),
      label: Text(label, maxLines: 1),
    );
    if (collapsed == null) return button(false);
    return ValueListenableBuilder<bool>(
      valueListenable: collapsed,
      builder: (_, small, _) => button(small),
    );
  }
}

/// Empty list: a short message and the next action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => SectionCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        IconTile(icon, size: 56),
        const SizedBox(height: 14),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 14),
          FilledButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}

/// Grey placeholder rows while a list loads (never a blank page).
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) {
    final shade = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: shade,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return RowGroup(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: shade,
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(150, 12),
                      const SizedBox(height: 8),
                      bar(100, 10),
                    ],
                  ),
                ),
                bar(70, 12),
              ],
            ),
          ),
      ],
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Dates on screens: "19 Nov 2026" (BUILD-STANDARDS 1). PDFs keep
/// DD/MM/YYYY.
String screenDate(DateTime? date) => date == null
    ? '-'
    : '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]} ${date.year}';

/// "NOVEMBER 2026", for month groups.
String monthHeading(DateTime date) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${names[date.month - 1]} ${date.year}';
}

/// R12 (20 Dec 2026): the five invoice statuses people see.
enum InvoiceState {
  draft('Draft'),
  unpaid('Unpaid'),
  partPaid('Part paid'),
  paid('Paid'),
  overdue('Overdue');

  const InvoiceState(this.word);
  final String word;
}

/// The status of an invoice row: overdue when money is still due after the
/// due date ("sent" is shown as Unpaid, "partial" as Part paid).
InvoiceState invoiceStateOf(Map<String, dynamic> row, {DateTime? today}) {
  final status = row['status']?.toString().toLowerCase() ?? '';
  if (status == 'draft') return InvoiceState.draft;
  final balance = num.tryParse('${row['balance_amount'] ?? ''}');
  // As the server's invoice_list: nothing left to pay is Paid.
  if (status == 'paid' || (balance != null && balance <= 0)) {
    return InvoiceState.paid;
  }
  final due = DateTime.tryParse('${row['due_date'] ?? ''}');
  final day = today ?? DateTime.now();
  final owing = balance == null || balance > 0;
  if (status == 'overdue' ||
      (owing &&
          due != null &&
          DateTime(
            due.year,
            due.month,
            due.day,
          ).isBefore(DateTime(day.year, day.month, day.day)))) {
    return InvoiceState.overdue;
  }
  if (status == 'partial') return InvoiceState.partPaid;
  return InvoiceState.unpaid;
}

/// Whole days an invoice is overdue on [today] (0 when not overdue).
int daysOverdue(Map<String, dynamic> row, {DateTime? today}) {
  final due = DateTime.tryParse('${row['due_date'] ?? ''}');
  if (due == null) return 0;
  final day = today ?? DateTime.now();
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
  return days > 0 ? days : 0;
}

/// The text colour of a status: Unpaid grey, Part paid orange, Paid green,
/// Overdue red (4.5:1 or more on cards and the page, light and dark).
Color invoiceStateColor(InvoiceState state, bool dark) => switch (state) {
  InvoiceState.paid => dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
  InvoiceState.partPaid =>
    dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText,
  InvoiceState.overdue => SimplekColors.dangerFor(dark),
  InvoiceState.unpaid ||
  InvoiceState.draft => dark ? SimplekColors.darkMuted : SimplekColors.slate,
};

/// "● Unpaid", "● Overdue 12 days": small coloured text with a dot, never
/// a chip. The word is always shown, so colour is never the only signal.
class StatusText extends StatelessWidget {
  const StatusText(this.state, {super.key, this.days = 0, this.size = 12.5});
  final InvoiceState state;

  /// For Overdue: the days it is overdue, shown after the word.
  final int days;
  final double size;

  String get text => state == InvoiceState.overdue && days > 0
      ? '${state.word} $days day${days == 1 ? '' : 's'}'
      : state.word;

  @override
  Widget build(BuildContext context) {
    final color = invoiceStateColor(
      state,
      Theme.of(context).brightness == Brightness.dark,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '● ',
            style: TextStyle(fontSize: size * 0.8, color: color),
          ),
          TextSpan(text: text),
        ],
      ),
      style: inter(size, FontWeight.w600, color),
    );
  }
}

/// R11: "Product" (orange) or "Service" (blue), a small text tag on an
/// invoice's item card.
class KindTag extends StatelessWidget {
  const KindTag({super.key, required this.service});
  final bool service;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = service
        ? (dark ? SimplekColors.sky : SimplekColors.skyText)
        : (dark ? SimplekColors.orangeOnDark : SimplekColors.orangeText);
    final fill = service
        ? (dark ? const Color(0x337CCBFF) : SimplekColors.skyTint)
        : (dark ? const Color(0x33F26B1D) : SimplekColors.orangeTint);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        service ? 'Service' : 'Product',
        style: inter(11.5, FontWeight.w700, text),
      ),
    );
  }
}
