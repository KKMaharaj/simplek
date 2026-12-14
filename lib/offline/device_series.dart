/// Part O2 (owner's decision, 29 Nov 2026): each phone has its own invoice
/// series, so it can number invoices with no internet and two devices never
/// use the same number. The server gives each install a code (P1, P2, …);
/// the phone numbers its invoices INV/2026-27/P1-01, P1-02, … and its
/// quotations QTN/2026-27/P1-01, … Each series starts again at 01 on
/// 1 April, with at least two digits (the owner's rule, 19 Nov).
library;

/// The financial year of [date] as in a number: "2026-27".
String financialYearLabel(DateTime date) {
  final start = date.month < 4 ? date.year - 1 : date.year;
  return '$start-${((start + 1) % 100).toString().padLeft(2, '0')}';
}

/// The first year of [date]'s financial year (2026 for 2026-27).
int financialYearStart(DateTime date) =>
    date.month < 4 ? date.year - 1 : date.year;

final _deviceNumber = RegExp(r'/(P\d+)-(\d+)$', caseSensitive: false);

/// True for a number from a phone's own series (…/P1-07).
bool isDeviceSeriesNumber(String? number) =>
    _deviceNumber.hasMatch(number?.trim() ?? '');

/// The device code and counter of a phone-series number, or null.
({String code, int counter})? parseDeviceNumber(String? number) {
  final match = _deviceNumber.firstMatch(number?.trim() ?? '');
  if (match == null) return null;
  final counter = int.tryParse(match.group(2)!);
  if (counter == null) return null;
  return (code: match.group(1)!.toUpperCase(), counter: counter);
}

/// "INV/2026-27/P1-07".
String formatDeviceNumber(
  String prefix,
  DateTime date,
  String code,
  int counter,
) =>
    '${prefix.trim().toUpperCase()}/${financialYearLabel(date)}/'
    '${code.toUpperCase()}-${counter < 10 ? '0$counter' : '$counter'}';

/// The highest counter of [code]'s series in [date]'s financial year among
/// [documents] (as `{number, date}`), whatever their prefix.
int highestDeviceCounter(
  Iterable<({String? number, DateTime? date})> documents,
  String code,
  DateTime date,
) {
  final year = financialYearStart(date);
  var highest = 0;
  for (final document in documents) {
    final parsed = parseDeviceNumber(document.number);
    final dated = document.date;
    if (parsed == null || dated == null) continue;
    if (parsed.code != code.toUpperCase()) continue;
    if (financialYearStart(dated) != year) continue;
    if (parsed.counter > highest) highest = parsed.counter;
  }
  return highest;
}

/// The next number of [code]'s series: one more than the highest used,
/// counting both the documents on the phone and the phone's own counter
/// (which also remembers deleted ones, so a number is never used twice).
String nextDeviceNumber({
  required String prefix,
  required DateTime date,
  required String code,
  required Iterable<({String? number, DateTime? date})> documents,
  int storedCounter = 0,
}) {
  final highest = highestDeviceCounter(documents, code, date);
  final next = (highest > storedCounter ? highest : storedCounter) + 1;
  return formatDeviceNumber(prefix, date, code, next);
}

/// Where the phone keeps the last counter it used for a series and year.
String deviceCounterKey(String kind, String code, DateTime date) =>
    'counter_${kind}_${code.toUpperCase()}_${financialYearStart(date)}';
