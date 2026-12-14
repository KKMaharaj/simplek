// Website part 3 (29 Nov 2026 content): the FAQ data for Google must match
// the questions people see, every menu link must lead somewhere, and lines
// for features that aren't live yet stay off the page.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _plain(String html) => html
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&amp;', '&')
    .trim();

void main() {
  final html = File('website/index.html').readAsStringSync();

  test('FAQ structured data matches the Questions section', () {
    final ld = RegExp(
      r'<script type="application/ld\+json">([\s\S]*?)</script>',
    ).firstMatch(html);
    expect(ld, isNotNull);
    final data = jsonDecode(ld!.group(1)!) as Map<String, dynamic>;
    expect(data['@type'], 'FAQPage');
    final fromData = [
      for (final q in data['mainEntity'] as List)
        (q['name'] as String, q['acceptedAnswer']['text'] as String),
    ];
    final fromPage = [
      for (final m in RegExp(
        r'<details><summary>(.*?)</summary><p>(.*?)</p></details>',
      ).allMatches(html))
        (_plain(m.group(1)!), _plain(m.group(2)!)),
    ];
    expect(fromPage, isNotEmpty);
    expect(fromData, fromPage);
  });

  test('every link to a part of the page has somewhere to go', () {
    final ids = RegExp(r'id="([^"]+)"')
        .allMatches(html)
        .map((m) => m.group(1))
        .toSet();
    for (final m in RegExp(r'href="#([^"]+)"').allMatches(html)) {
      expect(ids, contains(m.group(1)), reason: '#${m.group(1)}');
    }
  });

  test('no lines for features that are not live yet', () {
    final text = _plain(html).toLowerCase();
    // Part O (O6): the Android app works offline; the web app needs internet.
    expect(text, contains('works offline on android'));
    expect(text, contains('the web app needs internet'));
    expect(html, isNot(contains('play.google.com')));
    // Owner, 29 Nov 2026: no reviews, ratings or user counts for now.
    for (final word in ['testimonial', 'rated ', 'trusted by', 'reviews']) {
      expect(text, isNot(contains(word)), reason: word);
    }
  });
}
