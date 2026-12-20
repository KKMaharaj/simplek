// Round 2, R10: the new Home screen. The phone's own figures (offline) use
// the same invoices and expected numbers as
// supabase/tests/20261221_home_summary_regressions.sql, so both agree.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/app_theme.dart';
import 'package:simplek/main.dart';
import 'package:simplek/money.dart';
import 'package:simplek/offline/local_queries.dart';
import 'package:simplek/share_text.dart';
import 'package:simplek/ui_kit.dart';

final _invoices = <Map<String, dynamic>>[
  {
    'id': 'a', 'invoice_number': 'INV/A', 'invoice_date': '2095-04-02',
    'due_date': '2095-04-09', 'status': 'paid', 'customer_name': 'Asha Traders',
    'total_amount': 118, 'paid_amount': 118, 'balance_amount': 0,
    'items': [
      {'item_name': 'Tea', 'quantity': 2},
    ],
  },
  {
    'id': 'b', 'invoice_number': 'INV/B', 'invoice_date': '2095-04-05',
    'due_date': '2095-04-12', 'status': 'partial', 'customer_name': 'Ravi',
    'total_amount': 236.50, 'paid_amount': 100.25, 'balance_amount': 136.25,
    'items': [
      {'item_name': 'Coffee', 'quantity': 1},
    ],
  },
  {
    'id': 'c', 'invoice_number': 'INV/C', 'invoice_date': '2095-04-20',
    'due_date': '2095-04-27', 'status': 'sent', 'customer_name': 'Asha Traders',
    'total_amount': 50.10, 'paid_amount': 0, 'balance_amount': 50.10,
    'items': [
      {'item_name': 'Tea', 'quantity': 1},
    ],
  },
  {
    'id': 'd', 'invoice_number': 'INV/D', 'invoice_date': '2095-03-10',
    'due_date': '2095-03-17', 'status': 'sent', 'customer_name': 'Ravi',
    'total_amount': 300, 'paid_amount': 0, 'balance_amount': 300,
  },
  {
    'id': 'e', 'invoice_number': 'INV/E', 'invoice_date': '2095-04-22',
    'due_date': '2095-04-23', 'status': 'cancelled', 'customer_name': 'Ravi',
    'total_amount': 777, 'paid_amount': 0, 'balance_amount': 777,
  },
  {
    'id': 'f', 'invoice_number': 'INV/F', 'invoice_date': '2095-04-23',
    'due_date': '2095-04-24', 'status': 'sent', 'customer_name': 'Ravi',
    'total_amount': 555, 'paid_amount': 0, 'balance_amount': 555,
    'deleted_at': '2095-04-24T10:00:00Z',
  },
  {
    'id': 'g', 'invoice_number': null, 'invoice_date': '2095-04-21',
    'status': 'draft', 'customer_name': 'Ravi', 'total_amount': 999,
    'paid_amount': 0, 'balance_amount': 999,
  },
];

final _payments = <Map<String, dynamic>>[
  {'invoice_id': 'a', 'amount': 118, 'payment_date': '2095-04-03', 'payment_method': 'upi'},
  {'invoice_id': 'b', 'amount': 100.25, 'payment_date': '2095-04-06', 'payment_method': 'cash'},
  {'invoice_id': 'f', 'amount': 10, 'payment_date': '2095-04-24', 'payment_method': 'cash'},
];

final _quotations = <Map<String, dynamic>>[
  {
    'id': 'q1', 'quotation_number': 'QTN/1', 'customer_name': 'Ravi',
    'quotation_date': '2095-04-24', 'valid_until': '2095-04-26',
    'status': 'sent', 'total_amount': 80,
  },
  {
    'id': 'q2', 'quotation_number': 'QTN/2', 'customer_name': 'Asha Traders',
    'quotation_date': '2095-04-10', 'valid_until': '2095-04-25',
    'status': 'accepted', 'total_amount': 90,
  },
  {
    'id': 'q3', 'quotation_number': 'QTN/3', 'customer_name': 'Ravi',
    'quotation_date': '2095-03-30', 'valid_until': '2095-04-30',
    'status': 'sent', 'total_amount': 70,
  },
];

final _customers = <Map<String, dynamic>>[
  {'name': 'Ravi', 'phone': '9876543210'},
  {'name': 'Asha Traders', 'phone': ''},
];

Map<String, dynamic> _local() => localHomeSummary(
  invoices: _invoices,
  payments: _payments,
  quotations: _quotations,
  customers: _customers,
  from: DateTime(2095, 4, 1),
  to: DateTime(2095, 4, 25),
  previousFrom: DateTime(2095, 3, 1),
  previousTo: DateTime(2095, 3, 25),
  today: DateTime(2095, 4, 25),
);

Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('Inter', 'Inter'),
    ('Roboto', 'Inter'),
    ('Fraunces', 'Fraunces'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(
        Future.value(
          ByteData.sublistView(File('assets/fonts/$file.ttf').readAsBytesSync()),
        ),
      );
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  group('R10 figures on the phone match the server', () {
    test('totals', () {
      final result = _local();
      expect(Paise.parse(result['sales']), Paise.parse('404.60'));
      expect(result['invoice_count'], 3);
      expect(Paise.parse(result['prev_sales']), Paise.parse('300'));
      expect(Paise.parse(result['collected']), Paise.parse('218.25'));
      expect(result['payment_count'], 2);
      expect(result['quotation_count'], 2);
      expect(Paise.parse(result['to_collect']), Paise.parse('486.35'));
      expect(result['unpaid_count'], 3);
      expect(Paise.parse(result['overdue']), Paise.parse('436.25'));
      expect(result['overdue_count'], 2);
    });

    test('bars, overdue, expiring, methods, top customers and items', () {
      final result = _local();
      expect(
        [
          for (final d in result['days'] as List)
            '${d['day']}=${wholeRupees(Paise.parse(d['sales']).inRupees)}/${d['count']}',
        ].join(' '),
        '2095-04-19=₹0/0 2095-04-20=₹50/1 2095-04-21=₹0/0 2095-04-22=₹0/0 '
        '2095-04-23=₹0/0 2095-04-24=₹0/0 2095-04-25=₹0/0',
      );
      expect(
        [
          for (final o in result['overdue_invoices'] as List)
            '${o['invoice_number']}:${o['days_overdue']}:${o['phone']}',
        ],
        ['INV/D:39:9876543210', 'INV/B:13:9876543210'],
      );
      expect(
        [
          for (final q in result['expiring_quotations'] as List)
            '${q['quotation_number']}:${q['days_left']}',
        ],
        ['QTN/1:1'],
      );
      expect(
        [
          for (final m in result['methods'] as List)
            '${m['method']}:${Paise.parse(m['amount']).inRupees}:${m['count']}',
        ],
        ['upi:118.0:1', 'cash:100.25:1'],
      );
      expect(
        [for (final c in result['top_customers'] as List) c['customer']],
        ['Ravi', 'Asha Traders'],
      );
      expect(
        [
          for (final s in result['best_sellers'] as List)
            '${s['item']}:${s['quantity']}',
        ],
        ['Tea:3', 'Coffee:1'],
      );
    });
  });

  group('R10 periods', () {
    final now = DateTime(2026, 12, 20, 10);
    test('Month: the 1st to today, against the same days of last month', () {
      final range = HomeRange.of(HomePeriod.month, now);
      expect(range.from, DateTime(2026, 12, 1));
      expect(range.to, DateTime(2026, 12, 20));
      expect(range.previousFrom, DateTime(2026, 11, 1));
      expect(range.previousTo, DateTime(2026, 11, 20));
      expect(range.compared, 'vs Nov');
    });
    test('Today, Week, Year and Custom', () {
      expect(HomeRange.of(HomePeriod.today, now).previousFrom, DateTime(2026, 12, 19));
      final week = HomeRange.of(HomePeriod.week, now);
      expect(week.from, DateTime(2026, 12, 14));
      expect(week.previousTo, DateTime(2026, 12, 13));
      final year = HomeRange.of(HomePeriod.year, now);
      expect(year.from, DateTime(2026, 4, 1));
      expect(year.previousFrom, DateTime(2025, 4, 1));
      expect(year.previousTo, DateTime(2025, 12, 20));
      final custom = HomeRange.of(
        HomePeriod.custom,
        now,
        custom: DateTimeRange(
          start: DateTime(2026, 12, 10),
          end: DateTime(2026, 12, 12),
        ),
      );
      expect(custom.previousFrom, DateTime(2026, 12, 7));
      expect(custom.previousTo, DateTime(2026, 12, 9));
      // 31 March: last month has fewer days.
      final march = HomeRange.of(HomePeriod.month, DateTime(2027, 3, 31));
      expect(march.previousTo, DateTime(2027, 2, 28));
    });
  });

  test('R10 Remind and Follow up messages', () {
    const from = MessageSender(name: 'Malnad Kitchen', phone: '9036426630');
    final remind = reminderMessage(
      customerName: 'Ravi Kumar',
      number: 'INV/2026-27/17',
      from: from,
      balance: Paise.parse('3200'),
      dueDate: DateTime(2026, 12, 15),
    );
    expect(remind, startsWith('Hello *Ravi Kumar*,\n\n'));
    expect(
      remind,
      contains(
        'This is a gentle reminder that invoice *INV/2026-27/17* for '
        '*₹3,200.00* was due on 15 Dec 2026.',
      ),
    );
    final follow = followUpMessage(
      customerName: 'Green Leaf Caterers',
      number: 'QTN/2026-27/05',
      from: from,
      total: Paise.parse('18000'),
      validUntil: DateTime(2026, 12, 21),
    );
    expect(follow, contains('*QTN/2026-27/05*'));
    expect(follow, contains('valid until *21 Dec 2026*'));
  });

  test('R12 status words', () {
    final today = DateTime(2026, 12, 20);
    InvoiceState state(String status, {String due = '2026-12-25', num balance = 10}) =>
        invoiceStateOf({
          'status': status,
          'due_date': due,
          'balance_amount': balance,
        }, today: today);
    expect(state('sent'), InvoiceState.unpaid);
    expect(state('partial'), InvoiceState.partPaid);
    expect(state('paid', balance: 0), InvoiceState.paid);
    expect(state('draft'), InvoiceState.draft);
    expect(state('sent', due: '2026-12-08'), InvoiceState.overdue);
    expect(state('partial', due: '2026-12-08'), InvoiceState.overdue);
    expect(
      daysOverdue({'due_date': '2026-12-08'}, today: today),
      12,
    );
    expect(InvoiceState.unpaid.word, 'Unpaid');
    expect(InvoiceState.partPaid.word, 'Part paid');
    expect(shortRupees(14600), '₹14.6k');
    expect(shortRupees(240000), '₹2.4L');
    expect(wholeRupees(46650.4), '₹46,650');
  });

  for (final width in [360.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('R10 Home at ${width.toInt()} px, '
          '${dark ? 'dark' : 'light'}: every section, nothing cut', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 4200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final today = DateTime(2095, 4, 25);
        final range = HomeRange.of(HomePeriod.month, today);
        await tester.pumpWidget(
          MaterialApp(
            theme: simplekTheme(dark ? Brightness.dark : Brightness.light),
            home: Scaffold(
              body: HomeView(
                profile: const {'name': 'Malnad Kitchen'},
                summary: HomeSummary(_local()),
                recent: [
                  for (final invoice in _invoices.take(4))
                    {
                      ...invoice,
                      'customer_name': invoice['id'] == 'a'
                          ? 'Vrushika Technologies Private Limited'
                          : invoice['customer_name'],
                    },
                ],
                period: HomePeriod.month,
                range: range,
                today: today,
                onPeriod: (_) {},
                actions: HomeActions(
                  onNewInvoice: () {},
                  onNewQuotation: () {},
                  onNewCustomer: () {},
                  onRecordPayment: () {},
                  onNewItem: () {},
                  onSearch: () {},
                  onRefresh: () {},
                  onDues: () {},
                  onRemind: (_) {},
                  onFollowUp: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final text in [
          'To collect',
          'from 3 unpaid invoices',
          'New invoice',
          'Create new',
          'Quotation',
          'Customer',
          'Payment',
          'Item',
          'This month',
          'Sales',
          'Collected',
          'Invoices',
          'Last 7 days',
          'Needs attention',
          'See all dues',
          'Top customers',
          'Best sellers',
          'Recent invoices',
          'Vrushika Technologies Private Limited',
        ]) {
          expect(find.text(text), findsWidgets, reason: text);
        }
        // No "Invoice" tile under Create new.
        expect(find.byKey(const ValueKey('home-create-invoice')), findsNothing);
        expect(find.text('Remind'), findsNWidgets(2));
        expect(find.text('Follow up'), findsOneWidget);
        expect(find.textContaining('▲ 35% vs Mar'), findsOneWidget);
        expect(find.text('54% of sales'), findsOneWidget);
        // Tap a bar: its day, amount and invoices.
        await tester.tap(find.byKey(const ValueKey('home-bar-1')));
        await tester.pump();
        expect(find.text('Wed 20 Apr · ₹50 · 1 invoice'), findsOneWidget);
        for (final element in find.byType(RichText).evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: paragraph.text.toPlainText(),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
