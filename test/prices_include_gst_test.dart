// Owner's request of 14 Dec 2026: a rate may include GST, per line, with the
// business's default in Settings and each item's own choice.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simplek/main.dart';
import 'package:simplek/money.dart';

void main() {
  group('the inclusive rule', () {
    test('₹3,000 at 18% including GST is ₹2,542.37 + ₹457.63', () {
      final m = LineMoney.of(
        quantity: 1,
        rate: 3000,
        gstRate: 18,
        includesGst: true,
      );
      expect(m.taxable, Paise(254237));
      expect(m.tax, Paise(45763));
      expect(m.total, Paise(300000));
    });

    test('the same as the server: 3 × 333.33 at 5% including GST', () {
      final m = LineMoney.of(
        quantity: 3,
        rate: '333.33',
        gstRate: 5,
        includesGst: true,
      );
      expect(m.taxable, Paise(95237));
      expect(m.tax, Paise(4762));
      expect(m.total, Paise(99999));
    });

    test('a fractional GST rate and 0% are exact', () {
      final quarter = LineMoney.of(
        quantity: 1,
        rate: 1000,
        gstRate: '0.25',
        includesGst: true,
      );
      // 1000 × 100 ÷ 100.25 = 997.506… → 997.51.
      expect(quarter.taxable, Paise(99751));
      expect(quarter.total, Paise(100000));
      final none = LineMoney.of(
        quantity: 2,
        rate: 50,
        gstRate: 0,
        includesGst: true,
      );
      expect(none.taxable, Paise(10000));
      expect(none.tax, Paise.zero);
    });

    test('exclusive is unchanged: ₹3,000 at 18% becomes ₹3,540', () {
      final m = LineMoney.of(quantity: 1, rate: 3000, gstRate: 18);
      expect(m.taxable, Paise(300000));
      expect(m.total, Paise(354000));
    });

    test('the PDF rate before GST is the taxable value per unit', () {
      expect(
        pdfRateExclGst(
          quantity: 2,
          rate: 1000,
          taxable: 1904.76,
          includesGst: true,
        ),
        952.38,
      );
      expect(
        pdfRateExclGst(
          quantity: 2,
          rate: 1000,
          taxable: 2000,
          includesGst: false,
        ),
        1000,
      );
    });
  });

  group('a line', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      BusinessSettings.pricesIncludeGst.value = false;
    });

    test('inclusive only counts for a GST business', () {
      final plain = InvoiceLineItem(gstApplies: false, priceIncludesGst: true)
        ..quantityController.text = '1'
        ..rateController.text = '3000'
        ..gstRateController.text = '18';
      expect(plain.includesGst, isFalse);
      expect(plain.total, Paise(300000));
      final gst = InvoiceLineItem(priceIncludesGst: true)
        ..quantityController.text = '1'
        ..rateController.text = '3000'
        ..gstRateController.text = '18';
      expect(gst.total, Paise(300000));
      expect(gst.taxAmount, Paise(45763));
      final pdf = gst.toPdf();
      expect(pdf.rate, 2542.37);
      expect(pdf.taxable + pdf.tax, closeTo(3000, 0.001));
      plain.dispose();
      gst.dispose();
    });

    test('picking an item follows its choice; an older item follows '
        'Settings', () {
      final line = InvoiceLineItem();
      line.selectProduct({
        'id': 'p1',
        'name': 'Tea',
        'price_includes_gst': true,
      });
      expect(line.priceIncludesGst, isTrue);
      line.selectProduct({
        'id': 'p2',
        'name': 'Coffee',
        'price_includes_gst': false,
      });
      expect(line.priceIncludesGst, isFalse);
      BusinessSettings.pricesIncludeGst.value = true;
      line.selectProduct({'id': 'p3', 'name': 'Old item'});
      expect(line.priceIncludesGst, isTrue);
      line.dispose();
    });

    test('a saved line reads its own choice; older lines are exclusive', () {
      final line = InvoiceLineItem(priceIncludesGst: true)
        ..readLine({'unit_price': 10});
      expect(line.priceIncludesGst, isFalse);
      line.readLine({'price_includes_gst': true});
      expect(line.priceIncludesGst, isTrue);
      line.dispose();
    });

    test('the setting is kept on the device', () async {
      await BusinessSettings.setPricesIncludeGst(true);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool('business_prices_include_gst'), isTrue);
      await BusinessSettings.clearLocal();
      expect(BusinessSettings.pricesIncludeGst.value, isFalse);
      expect(preferences.getBool('business_prices_include_gst'), isNull);
    });
  });
}
