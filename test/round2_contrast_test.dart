// R4 (20 Dec 2026): text on Simplek's tints and cards keeps at least 4.5:1
// contrast in light and dark mode (WCAG AA for normal text).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/app_theme.dart';
import 'package:simplek/ui_kit.dart';

double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrast(Color a, Color b) {
  final x = _luminance(a), y = _luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// [tint] laid over [under] (tints are see-through in dark mode).
Color over(Color tint, Color under) => Color.alphaBlend(tint, under);

void main() {
  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    final theme = simplekTheme(dark ? Brightness.dark : Brightness.light);
    final scheme = theme.colorScheme;
    final card = scheme.surface;
    final page = theme.scaffoldBackgroundColor;

    group('$mode mode', () {
      test('status words on their chips', () {
        for (final status in [
          'paid',
          'partial',
          'overdue',
          'sent',
          'unpaid',
          'draft',
          'accepted',
        ]) {
          final colors = statusColors(status, dark);
          for (final under in [card, page]) {
            expect(
              contrast(colors.text, over(colors.background, under)),
              greaterThanOrEqualTo(4.5),
              reason: status,
            );
          }
        }
      });

      test('tile labels on their tints', () {
        for (final tone in TileTone.values) {
          final colors = toneColors(tone, dark);
          for (final under in [card, page]) {
            expect(
              contrast(colors.foreground, over(colors.background, under)),
              greaterThanOrEqualTo(4.5),
              reason: '$tone',
            );
          }
        }
      });

      test('text in a locked field (PAN, State) reads', () {
        final fill = SimplekColors.lockedFieldFor(dark);
        expect(contrast(scheme.onSurface, fill), greaterThanOrEqualTo(4.5));
        expect(
          contrast(scheme.onSurfaceVariant, fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('body text, muted text and error text on cards and the page', () {
        for (final under in [card, page]) {
          expect(contrast(scheme.onSurface, under), greaterThanOrEqualTo(4.5));
          expect(
            contrast(scheme.onSurfaceVariant, under),
            greaterThanOrEqualTo(4.5),
          );
          expect(contrast(scheme.error, under), greaterThanOrEqualTo(4.5));
          expect(
            contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThanOrEqualTo(4.5),
          );
        }
      });

      testWidgets('notices: the message reads on its tint', (tester) async {
        for (final tone in NoticeTone.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: NoticeBox(
                  message: 'Choose your district and PIN code.',
                  tone: tone,
                ),
              ),
            ),
          );
          final text = tester.widget<Text>(
            find.text('Choose your district and PIN code.'),
          );
          final box = tester.widget<Container>(
            find
                .ancestor(
                  of: find.byType(Row),
                  matching: find.byType(Container),
                )
                .first,
          );
          final tint = (box.decoration! as BoxDecoration).color!;
          expect(
            contrast(text.style!.color!, over(tint, page)),
            greaterThanOrEqualTo(4.5),
            reason: '$tone',
          );
        }
      });
    });
  }
}
