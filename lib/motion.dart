/// Simplek's motion rules (owner's request, 11 Dec 2026: "cheap → premium,
/// 5 motion fixes"). Every animation in the app reads its timing from here,
/// so the whole product moves the same way.
///
/// 1. Easing: never linear. Ease-out, a fast start and a soft stop.
/// 2. Stagger: list rows come in a few milliseconds apart, not all at once.
/// 3. Press: tappable things shrink a little, then spring back.
/// 4. Duration: 150–300 ms. Nothing in normal UI takes a full second.
/// 5. Origin: menus grow out of the button that opened them.
///
/// When the phone or browser asks for less motion (accessibility settings),
/// [motionOff] is true and the entrance animations are skipped
/// (BUILD-STANDARDS 7).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class Motion {
  /// Fast start, soft stop. Use instead of linear or the default curve.
  static const Curve easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Release after a press: a small overshoot, like a spring.
  static const Curve spring = Curves.easeOutBack;

  /// Press, hover and small fades.
  static const Duration fast = Duration(milliseconds: 150);

  /// Toggles, menus, tabs and most UI.
  static const Duration base = Duration(milliseconds: 250);

  /// Sheets, page fades and list entrances.
  static const Duration slow = Duration(milliseconds: 300);

  /// Shrinking when a finger goes down.
  static const Duration pressIn = Duration(milliseconds: 100);

  /// Springing back when it lifts.
  static const Duration pressOut = Duration(milliseconds: 380);

  /// Gap between one list row and the next.
  static const Duration stagger = Duration(milliseconds: 40);

  /// Rows after this many all start together, so a long list never waits.
  static const int maxStaggered = 8;

  /// Buttons and tiles while pressed.
  static const double pressScale = 0.96;

  /// Full-width list rows while pressed: less, so the card edge stays put.
  static const double rowPressScale = 0.985;

  /// For PopupMenuButton.popUpAnimationStyle: opens from its button with
  /// ease-out in 250 ms.
  static const AnimationStyle menu = AnimationStyle(
    curve: easeOut,
    duration: base,
    reverseDuration: fast,
  );
}

/// True when the person has asked their device for less motion.
bool motionOff(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Shrinks [child] while [pressed], then springs back (rule 3).
class PressScale extends StatelessWidget {
  const PressScale({
    super.key,
    required this.pressed,
    required this.child,
    this.scale = Motion.pressScale,
  });

  final bool pressed;
  final Widget? child;
  final double scale;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: pressed ? scale : 1,
    duration: pressed ? Motion.pressIn : Motion.pressOut,
    curve: pressed ? Motion.easeOut : Motion.spring,
    child: child,
  );
}

/// Fades [child] in and lifts it 12 px, [index] × 40 ms after it first
/// appears (rules 1 and 2). Plays once; rebuilding does not replay it.
///
/// The delay is part of one controller (an [Interval]), not a timer, so
/// widget tests with pumpAndSettle simply wait for it to finish.
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _lift;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final steps = widget.index.clamp(0, Motion.maxStaggered);
    final delay = Motion.stagger * steps;
    final total = delay + Motion.slow;
    _controller = AnimationController(vsync: this, duration: total);
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: Motion.easeOut,
      ),
    );
    _fade = curve;
    // About 12 px on a 64 px row.
    _lift = Tween(begin: const Offset(0, 0.18), end: Offset.zero).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // R1 (20 Dec 2026): only rows on screen when a list opens animate. Rows
    // that scroll into view later appear at once, so nothing moves under the
    // finger and a phone's long screenshot can line the rows up.
    final scrolled = (Scrollable.maybeOf(context)?.position.pixels ?? 0) > 0;
    if (motionOff(context) || scrolled) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _fade,
    child: SlideTransition(position: _lift, child: widget.child),
  );
}

/// Shakes [child] side to side once each time [trigger] goes up, with a
/// short buzz on a phone: "that code is wrong" (button rule 4, 12 Dec 2026).
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});

  /// Add one to shake again.
  final int trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger > old.trigger) {
      unawaited(HapticFeedback.heavyImpact());
      if (!motionOff(context)) _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = _controller.value;
      // Three swings that get smaller, about 8 px at the start.
      final dx = math.sin(t * math.pi * 6) * 8 * (1 - t);
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
  );
}
