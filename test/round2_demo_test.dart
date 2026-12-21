// Round 2, R16: the live demo. Saves stay in memory with the server's rules,
// and the app in demo mode asks nothing of Supabase (or anyone else).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/demo/demo_data.dart';
import 'package:simplek/demo/demo_mode.dart';
import 'package:simplek/main.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _invoice(String id) =>
    Sample.invoices.firstWhere((r) => r['id'] == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('demo saves (in memory)', () {
    setUpAll(() {
      Sample.today = DateTime(2027, 1, 20);
      Sample.keepWrites = true;
      Sample.build();
    });

    test('the sample business moves with today and has every state', () {
      final dates = Sample.invoices
          .map((r) => DateTime.parse('${r['invoice_date']}'))
          .toList();
      final lastMonth = dates
          .where((d) => Sample.today.difference(d).inDays <= 30)
          .length;
      expect(lastMonth, inInclusiveRange(10, 14));
      expect(
        Sample.invoices.map((r) => r['status']).toSet(),
        containsAll(['sent', 'partial', 'paid', 'overdue', 'draft']),
      );
      expect(Sample.quotations, hasLength(3));
      expect(Sample.products.length, inInclusiveRange(6, 8));
      expect(
        Sample.products.every((p) => '${p['hsn_sac_code']}'.isNotEmpty),
        isTrue,
      );
      expect(Sample.profile['bank_account'], 'XXXXXXXX6049');
    });

    test('a new invoice takes the next number; a payment settles it', () {
      final next = Sample.rpc('preview_document_number', {
        'p_kind': 'invoice',
        'p_prefix': 'INV',
        'p_date': '2027-01-20',
      });
      final saved =
          Sample.rpc('save_invoice', {
                'p_invoice_id': 'new-1',
                'p_header': {
                  'invoice_date': '2027-01-20',
                  'customer_name': 'Ravi Kumar',
                  'subtotal': 1000,
                  'tax_amount': 50,
                  'total_amount': 1050,
                },
                'p_items': [
                  {'item_name': 'Filter coffee', 'quantity': 50},
                ],
                'p_is_edit': false,
                'p_number_prefix': 'INV',
                'p_description': '',
              })
              as Map;
      expect(saved['invoice_number'], next);
      expect(saved['status'], 'sent');
      expect(
        Sample.invoiceItems.where((i) => i['invoice_id'] == 'new-1'),
        hasLength(1),
      );
      Sample.rpc('record_invoice_payment', {
        'p_invoice_id': 'new-1',
        'p_amount': 50,
        'p_payment_method': 'cash',
        'p_payment_date': '2027-01-20',
      });
      expect(_invoice('new-1')['status'], 'partial');
      expect(_invoice('new-1')['balance_amount'], 1000);
      Sample.rpc('record_invoice_payment', {
        'p_invoice_id': 'new-1',
        'p_amount': 1000,
        'p_payment_method': 'upi',
      });
      expect(_invoice('new-1')['status'], 'paid');
    });

    test('a number already used this year is refused', () {
      expect(
        () => Sample.rpc('save_invoice', {
          'p_invoice_id': 'new-2',
          'p_header': {
            'invoice_number': _invoice('new-1')['invoice_number'],
            'invoice_date': '2027-01-20',
            'total_amount': 10,
          },
          'p_items': const [],
        }),
        throwsA(anything),
      );
    });

    test(
      'deleting takes an invoice out of the totals; restoring puts it back',
      () {
        final before = Sample.counted.length;
        Sample.rpc('delete_invoice', {'p_invoice_id': 'new-1'});
        expect(Sample.counted.length, before - 1);
        expect(_invoice('new-1')['deleted_at'], isNotNull);
        Sample.rpc('restore_invoice', {'p_invoice_id': 'new-1'});
        expect(Sample.counted.length, before);
      },
    );

    test('a quotation becomes a numbered draft invoice, once', () {
      final quote = Sample.quotations.firstWhere(
        (q) => q['converted_invoice_id'] == null,
      );
      final first =
          Sample.rpc('convert_quotation_to_invoice', {
                'p_quotation_id': quote['id'],
                'p_invoice_date': '2027-01-20',
                'p_number_prefix': 'INV',
              })
              as Map;
      expect(first['status'], 'draft');
      expect('${first['invoice_number']}', startsWith('INV/2026-27/'));
      expect(quote['status'], 'accepted');
      final again =
          Sample.rpc('convert_quotation_to_invoice', {
                'p_quotation_id': quote['id'],
              })
              as Map;
      expect(again['id'], first['id']);
    });

    test('customers and items are added, changed and removed', () {
      final added =
          Sample.write('POST', 'customers', const {}, {
                'name': 'Demo Customer',
                'phone': '9000000000',
              })
              as List;
      final id = (added.single as Map)['id'];
      expect(Sample.customers.any((c) => c['id'] == id), isTrue);
      Sample.write(
        'PATCH',
        'customers',
        {
          'id': ['eq.$id'],
        },
        {'is_active': false},
      );
      expect(
        Sample.customers.firstWhere((c) => c['id'] == id)['is_active'],
        false,
      );
      Sample.write('DELETE', 'customers', {
        'id': ['eq.$id'],
      }, null);
      expect(Sample.customers.any((c) => c['id'] == id), isFalse);
      Sample.write('POST', 'business_profiles', const {}, {
        'user_id': 'someone',
        'phone': '9111111111',
      });
      expect(Sample.profile['phone'], '9111111111');
      expect(Sample.profile['user_id'], Sample.userId);
    });
  });

  testWidgets('the app in demo mode talks only to the in-memory stand-in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(DemoMode.start);
    expect(DemoMode.on, isTrue);
    final client = Supabase.instance.client;
    // Every part of the client points at a name that can't be reached.
    expect(client.rest.url, startsWith(DemoMode.host));
    expect(DemoMode.host, endsWith('.invalid'));
    await tester.pumpWidget(const MyApp(home: AuthGate()));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('demo-banner')), findsOneWidget);
    expect(find.textContaining('Nothing is saved'), findsOneWidget);
    expect(DemoMode.backend!.answered, isNotEmpty);
    expect(
      DemoMode.backend!.answered.where(
        (r) => r.contains('/functions/') || r.contains('/realtime/'),
      ),
      isEmpty,
    );
    // Signed in as the sample owner, with no login.
    expect(client.auth.currentUser?.email, Sample.email);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  });
}
