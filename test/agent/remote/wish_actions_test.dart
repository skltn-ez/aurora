import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  AiUnderstanding parse(Map<String, Object?> action) => parseUnderstanding(
    understandJson([action]),
    today: kToday,
    currency: 'Rs',
  );

  test('add_wish reads any of the optional fields', () {
    final all =
        parse(
              actionBody(
                action: 'add_wish',
                wish: 'Camera',
                wishPrice: 18000,
                wishMonths: 12,
              ),
            ).result!
            as AddWish;
    expect(all.name, 'Camera');
    expect(all.priceMinor, 1800000);
    expect(all.months, 12);
    expect(all.monthlyMinor, isNull);

    final bare =
        parse(actionBody(action: 'add_wish', wish: 'Laptop')).result!
            as AddWish;
    expect(bare.name, 'Laptop');
    expect(bare.priceMinor, isNull);
    expect(bare.months, isNull);
    expect(bare.monthlyMinor, isNull);
  });

  test('wish_money reads the amount and direction', () {
    final out =
        parse(
              actionBody(
                action: 'wish_money',
                wish: 'Headphones',
                wishAmount: 5000,
                wishBack: true,
              ),
            ).result!
            as WishMoney;
    expect(out.name, 'Headphones');
    expect(out.amountMinor, 500000);
    expect(out.back, isTrue);
  });

  test('wish_question reads a name or the whole list', () {
    final one =
        parse(actionBody(action: 'wish_question', wish: 'Headphones')).result!
            as WishQuestion;
    expect(one.name, 'Headphones');
    final all =
        parse(actionBody(action: 'wish_question')).result! as WishQuestion;
    expect(all.name, isNull);
  });

  test('an older answer without the wish keys still parses', () {
    final old = actionBody(action: 'add_wish', wish: 'Camera')
      ..remove('wish_price')
      ..remove('wish_months')
      ..remove('wish_monthly')
      ..remove('wish_amount')
      ..remove('wish_back');
    final out = parse(old).result! as AddWish;
    expect(out.name, 'Camera');
    expect(out.priceMinor, isNull);
  });

  test('the schema and instructions offer the wish actions', () {
    final schema = understandSchema();
    final items = (schema['properties']! as Map)['actions']! as Map;
    final props = (items['items']! as Map)['properties']! as Map;
    final enumValues = (props['action']! as Map)['enum']! as List;
    expect(
      enumValues,
      containsAll(['add_wish', 'wish_money', 'wish_question']),
    );
    for (final key in [
      'wish',
      'wish_price',
      'wish_months',
      'wish_monthly',
      'wish_amount',
      'wish_back',
    ]) {
      expect(props.keys, contains(key));
    }
    final prompt = understandPrompt(
      AiRequest(text: 'hi', today: kToday, timeZone: 'UTC'),
    );
    expect(prompt, contains('add_wish'));
    expect(prompt, contains('wish_money'));
  });
}
