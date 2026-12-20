/// The message sent with an invoice or a quotation on WhatsApp, by SMS or
/// by email (change request 13 Dec 2026, C2 and C3): each part on its own
/// line, the important parts in WhatsApp bold (`*bold*`, `_italic_`).
/// Email uses the same lines without the asterisks and underscores.
library;

import 'money.dart';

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

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]} ${date.year}';

/// Whole days from [from] to [to], by calendar date.
int _daysBetween(DateTime from, DateTime to) => DateTime(
  to.year,
  to.month,
  to.day,
).difference(DateTime(from.year, from.month, from.day)).inDays;

/// The business details used at the end of every message.
class MessageSender {
  const MessageSender({required this.name, this.phone = '', this.email = ''});
  final String name;
  final String phone;
  final String email;
}

/// The invoice message (C2). [paid] is what was already received: a
/// part-paid invoice shows the balance and what was paid.
String invoiceMessage({
  required String customerName,
  required String number,
  required MessageSender from,
  required Paise total,
  Paise paid = Paise.zero,
  DateTime? dueDate,
  bool forEmail = false,
}) {
  final balance = total - paid;
  final String amountLine;
  if (!paid.isZero && !balance.isNegative && !balance.isZero) {
    amountLine =
        'Balance due: *${rupees(balance.inRupees)}* '
        '(${rupees(paid.inRupees)} already paid)';
  } else if (!paid.isZero && (balance.isZero || balance.isNegative)) {
    amountLine = 'Amount paid: *${rupees(total.inRupees)}* (paid in full)';
  } else {
    amountLine = 'Amount due: *${rupees(total.inRupees)}*';
  }
  final due = balance.isZero || balance.isNegative ? Paise.zero : balance;
  return _message(
    customerName: customerName,
    opening: 'Here is your invoice *$number*${_fromPart(from)}.',
    middle: [
      [
        amountLine,
        if (dueDate != null && !due.isZero) 'Due date: ${_date(dueDate)}',
      ],
      if (!due.isZero)
        ['Please pay using the bank or UPI details on the invoice.'],
    ],
    from: from,
    footer: '_Invoice made with Simplek · simplek.in_',
    forEmail: forEmail,
  );
}

/// The quotation message (C3): the total and how long it is valid.
String quotationMessage({
  required String customerName,
  required String number,
  required MessageSender from,
  required Paise total,
  DateTime? quotationDate,
  DateTime? validUntil,
  bool forEmail = false,
}) {
  final days = validUntil == null
      ? null
      : _daysBetween(quotationDate ?? DateTime.now(), validUntil);
  return _message(
    customerName: customerName,
    opening: 'Here is your quotation *$number*${_fromPart(from)}.',
    middle: [
      ['Quotation total: *${rupees(total.inRupees)}*'],
      if (validUntil != null)
        [
          'This quotation is valid until *${_date(validUntil)}*'
              '${days != null && days > 0 ? ' ($days day${days == 1 ? '' : 's'})' : ''}.',
          "Once you approve it, we'll send you the invoice.",
        ],
    ],
    from: from,
    footer: '_Quotation made with Simplek · simplek.in_',
    forEmail: forEmail,
  );
}

/// R10: Home's Remind button for an overdue invoice, in the C2 layout.
String reminderMessage({
  required String customerName,
  required String number,
  required MessageSender from,
  required Paise balance,
  required DateTime dueDate,
}) => _message(
  customerName: customerName,
  opening:
      'This is a gentle reminder that invoice *$number* for '
      '*${rupees(balance.inRupees)}* was due on ${_date(dueDate)}.',
  middle: [
    [
      'Please pay using the bank or UPI details on the invoice. '
          'If you have already paid, thank you, and please ignore this message.',
    ],
  ],
  from: from,
  footer: '_Invoice made with Simplek · simplek.in_',
  forEmail: false,
);

/// R10: Home's Follow up button for a quotation about to expire.
String followUpMessage({
  required String customerName,
  required String number,
  required MessageSender from,
  required Paise total,
  required DateTime validUntil,
}) => _message(
  customerName: customerName,
  opening:
      'A quick follow-up on our quotation *$number* for '
      '*${rupees(total.inRupees)}*${_fromPart(from)}.',
  middle: [
    [
      'It is valid until *${_date(validUntil)}*.',
      "Once you approve it, we'll send you the invoice.",
    ],
  ],
  from: from,
  footer: '_Quotation made with Simplek · simplek.in_',
  forEmail: false,
);

String _message({
  required String customerName,
  required String opening,
  required List<List<String>> middle,
  required MessageSender from,
  required String footer,
  required bool forEmail,
}) {
  final name = customerName.trim();
  final business = from.name.trim();
  final contact = [
    if (from.phone.trim().isNotEmpty) 'Phone: ${from.phone.trim()}',
    if (from.email.trim().isNotEmpty) 'Email: ${from.email.trim()}',
  ];
  final blocks = <List<String>>[
    [name.isEmpty ? 'Hello,' : 'Hello *$name*,'],
    [opening],
    ...middle,
    if (contact.isNotEmpty) ['For any help, contact us:', ...contact],
    ['Thank you,', if (business.isNotEmpty) business],
    [footer],
  ];
  final text = blocks.map((lines) => lines.join('\n')).join('\n\n');
  if (!forEmail) return text;
  // Email: the same lines, without WhatsApp's bold and italic marks.
  return text
      .replaceAll('*', '')
      .split('\n')
      .map(
        (line) => line.length > 1 && line.startsWith('_') && line.endsWith('_')
            ? line.substring(1, line.length - 1)
            : line,
      )
      .join('\n');
}

/// " from *Malabar Traders*", or nothing without a business name.
String _fromPart(MessageSender from) =>
    from.name.trim().isEmpty ? '' : ' from *${from.name.trim()}*';
