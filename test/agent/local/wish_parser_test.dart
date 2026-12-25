import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LocalAgentResult? parse(String text, {List<String> wishes = const []}) =>
      LocalAgent.parse(
        text,
        DateTime.utc(2026, 12, 24, 9),
        LocalAgentContext(wishNames: wishes),
      );

  group('adds a wish', () {
    final List<(String, String, int?, int?, int?)> cases = [
      (
        'I want a new phone for 80,000 in 8 months',
        'New phone',
        8000000,
        8,
        null,
      ),
      ('I want to buy headphones for 12k', 'Headphones', 1200000, null, null),
      (
        'save up for a trip, 50,000, 5,000 a month',
        'Trip',
        5000000,
        null,
        500000,
      ),
      ('add a laptop to my wishlist', 'Laptop', null, null, null),
      ('I want a camera', 'Camera', null, null, null),
      ('add a laptop to my wish list', 'Laptop', null, null, null),
      ('save up for a bike', 'Bike', null, null, null),
      ("I'd like a watch for 5000", 'Watch', 500000, null, null),
      ('I would like to buy shoes for 3,000', 'Shoes', 300000, null, null),
      ('I want a new phone for 80,000', 'New phone', 8000000, null, null),
      (
        'save up for a desk, 12,000, 1,500 a month',
        'Desk',
        1200000,
        null,
        150000,
      ),
      ('I want a trip for 50k in a year', 'Trip', 5000000, 12, null),
      ('add new headphones to my wishlist', 'New headphones', null, null, null),
      (
        'I want to buy a laptop for 60,000 in 6 months',
        'Laptop',
        6000000,
        6,
        null,
      ),
      ('I wish for a bicycle for 15,000', 'Bicycle', 1500000, null, null),
    ];
    for (final (text, name, price, months, monthly) in cases) {
      test(text, () {
        final result = parse(text);
        expect(result, isA<AddWish>(), reason: text);
        final wish = result as AddWish;
        expect(wish.name, name, reason: text);
        expect(wish.priceMinor, price, reason: text);
        expect(wish.months, months, reason: text);
        expect(wish.monthlyMinor, monthly, reason: text);
      });
    }
  });

  group('moves money for an existing wish', () {
    final List<(String, String, int, bool, List<String>)> cases = [
      (
        'put 5,000 towards the headphones',
        'Headphones',
        500000,
        false,
        ['Headphones'],
      ),
      ('set aside 2000 for the phone', 'Phone', 200000, false, ['New phone']),
      ('save 500 for my trip', 'Trip', 50000, false, ['Trip']),
      ('add 500 for headphones', 'Headphones', 50000, false, ['Headphones']),
      ('take 1,000 back from the phone', 'Phone', 100000, true, ['New phone']),
      ('put aside 2500 for the laptop', 'Laptop', 250000, false, ['Laptop']),
      ('saved 750 for the trip', 'Trip', 75000, false, ['Trip']),
      (
        'take 500 back from headphones',
        'Headphones',
        50000,
        true,
        ['Headphones'],
      ),
      ('withdraw 300 from the trip', 'Trip', 30000, true, ['Trip']),
    ];
    for (final (text, name, amount, back, wishes) in cases) {
      test(text, () {
        final result = parse(text, wishes: wishes);
        expect(result, isA<WishMoney>(), reason: text);
        final money = result as WishMoney;
        expect(money.name, name, reason: text);
        expect(money.amountMinor, amount, reason: text);
        expect(money.back, back, reason: text);
      });
    }
  });

  group('asks about the wishlist', () {
    for (final (text, name) in <(String, String?)>[
      ('what am I saving for?', null),
      ('show my wishlist', null),
      ("what's on my wishlist", null),
      ('my wish list', null),
      ('how much have I saved for the phone?', 'Phone'),
      ('how much have I put aside for the laptop?', 'Laptop'),
    ]) {
      test(text, () {
        final result = parse(text);
        expect(result, isA<WishQuestion>(), reason: text);
        expect((result as WishQuestion).name, name, reason: text);
      });
    }
  });

  group('leaves everything else alone', () {
    final List<(String, List<String>)> cases = [
      ('I want to call mum', []),
      ('I want to wash the car tomorrow', []),
      ('I want a coffee', []),
      ('I spent 500 on headphones', ['Headphones']),
      ('add 500 for lunch', ['Headphones']),
      ('remind me to save the file', []),
      ('I want to sleep by 11', []),
      ('put milk on the list', []),
      ('call mum at 5', []),
      ('I need to buy milk', []),
      ('buy headphones for 12k', []),
      ('headphones cost 12000', []),
      ('save the file', []),
      ('save me a seat', []),
      ('put the phone on the table', []),
      ('set aside time for study', []),
      ('take the phone back from the shop', []),
      ('take 1000 from the bank', []),
      ('what is the price of the phone?', ['New phone']),
      ('how much did I spend on the phone?', ['New phone']),
      ('show my tasks', []),
      ('list my spending', []),
      ('spent 1000 for the phone', ['New phone']),
      ('I want to eat lunch', []),
      ('I want to buy a coffee', []),
      ('add lunch to my list', []),
      ('put 5000 towards lunch', ['Headphones']),
      ('take 1000 back from lunch', ['Headphones']),
      ('save 500 for lunch', ['Headphones']),
      ('set aside 2000 for lunch', ['Headphones']),
      ('I want to wash the car', []),
      ('I want a new phone for free', []),
      ('how much have I spent on the phone?', ['New phone']),
      ('what am I spending for?', []),
      ('show me my savings', []),
      ('remember to save the file', []),
      ('remind me to put 500 aside for the phone', ['New phone']),
      ('I paid 500 for headphones', ['Headphones']),
      ('I bought headphones for 12k', ['Headphones']),
      ('add a task to call the phone shop', []),
      ('I want to book a flight', []),
      ('the wishlist is in the drawer', []),
      ('add buy headphones to my tasks', []),
      ('put the headphones away', []),
      ('set a timer for 5 minutes', []),
      ('remind me to save 500 for my trip', ['Trip']),
      ('put 5,000 towards the headphones', []),
      ('set aside 2000 for the phone', []),
      ('save 500 for my trip', []),
      ('take 1,000 back from the phone', []),
      ('what am I saving', []),
      ('how much have I saved', []),
      ('put 100 for the phone', []),
      ('take 100 back from the phone', []),
      ('add 100 for the phone', []),
    ];
    for (final (text, wishes) in cases) {
      test(text, () {
        final result = parse(text, wishes: wishes);
        expect(result, isNot(isA<AddWish>()), reason: text);
        expect(result, isNot(isA<WishMoney>()), reason: text);
        expect(result, isNot(isA<WishQuestion>()), reason: text);
      });
    }
  });

  group('wanting something else is not a wish', () {
    for (final String text in <String>[
      'I want you to remind me to call Sam at 5',
      'I want you to remind me to call Sam at 5 pm',
      'I want a reminder at 5 pm',
      'I want a 20 minute timer',
      'I want more sleep',
      'I want 2 eggs for breakfast',
      'I would like a break at 15:30',
      'I want to buy groceries tomorrow',
      'how much have I got in my budget',
      'how much did I save in December',
    ]) {
      test(text, () {
        final result = parse(text, wishes: <String>['New phone']);
        expect(result, isNot(isA<AddWish>()), reason: text);
        expect(result, isNot(isA<WishMoney>()), reason: text);
        expect(result, isNot(isA<WishQuestion>()), reason: text);
      });
    }
  });

  test('a number in the name is not the price', () {
    final phone = parse('I want an iPhone 17') as AddWish;
    expect(phone.name, 'iPhone 17');
    expect(phone.priceMinor, isNull);
    final priced =
        parse('I want an iPhone 17 for 150,000 in a year') as AddWish;
    expect(priced.name, 'iPhone 17');
    expect(priced.priceMinor, 15000000);
    expect(priced.months, 12);
    expect((parse('I want a bike 45000') as AddWish).priceMinor, 4500000);
  });

  group('answers a wish question', () {
    test('a price and a time together', () {
      final answer = parseWishAnswer('80,000 in 8 months')!;
      expect(answer.amountMinor, 8000000);
      expect(answer.months, 8);
      expect(answer.monthly, isFalse);
    });
    test('a price', () {
      expect(parseWishAnswer('80,000')!.amountMinor, 8000000);
      expect(parseWishAnswer('Rs 80,000')!.amountMinor, 8000000);
      expect(parseWishAnswer('12k')!.amountMinor, 1200000);
    });
    test('a time', () {
      expect(parseWishAnswer('8 months')!.months, 8);
      expect(parseWishAnswer('a year')!.months, 12);
      expect(parseWishAnswer('in 2 years')!.months, 24);
    });
    test('a monthly amount', () {
      final answer = parseWishAnswer('5,000 a month')!;
      expect(answer.amountMinor, 500000);
      expect(answer.monthly, isTrue);
    });
    test('days and weeks are whole months, this one included', () {
      for (final (String said, int months) in const <(String, int)>[
        ('a week', 1),
        ('within a week', 1),
        ('with in a week', 1),
        ('in 10 days', 1),
        ('3 weeks', 1),
        ('6 weeks', 2),
        ('this month', 1),
        ('by next month', 2),
        ('maybe in 2 months', 2),
      ]) {
        expect(parseWishAnswer(said)?.months, months, reason: said);
      }
    });
    test('a price and a time in a loose sentence', () {
      for (final String said in const <String>[
        'with in a week and price is maybe 200',
        'price is about Rs 200, within a week',
        'it costs 200 and I need it in a week',
        '200 in a week',
      ]) {
        final answer = parseWishAnswer(said);
        expect(answer?.amountMinor, 20000, reason: said);
        expect(answer?.months, 1, reason: said);
      }
    });
    test('anything else', () {
      expect(parseWishAnswer('call mum'), isNull);
      expect(parseWishAnswer('call mum in a week'), isNull);
      expect(parseWishAnswer('gym at 5'), isNull);
      expect(parseWishAnswer('spent 200 on lunch'), isNull);
      expect(parseWishAnswer('200 and 300'), isNull);
      expect(parseWishAnswer('I want a coffee'), isNull);
    });
  });
}
