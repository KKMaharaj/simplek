// Part 6 (I3): the iPhone app shows the plan and usage but never sells it.
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart';

void main() {
  const server =
      "You've used your 50 free invoices. Upgrade to Unlimited: ₹99 a month "
      'or ₹999 a year.';

  test('the iPhone limit message stops after the first sentence', () {
    expect(
      planLimitText(server, sells: false),
      "You've used your 50 free invoices.",
    );
    expect(
      planLimitText("You've used all 500 invoices in your plan.", sells: false),
      "You've used all 500 invoices in your plan.",
    );
  });

  test('Android and the web keep the whole message', () {
    expect(planLimitText(server, sells: true), server);
  });

  test('tests run off the iPhone, so the app sells the plan here', () {
    expect(sellsPlanInApp, isTrue);
  });
}
