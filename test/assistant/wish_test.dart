import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Future<void> setBudget(Env env, int minor) async {
  for (final Category c in await env.money.categories()) {
    if (c.kind != 'expense') continue;
    await env.money.updateCategory(
      c.copyWith(
        monthlyLimitMinor: Value<int?>(c.id == 'groceries' ? minor : 0),
      ),
    );
  }
}

Future<String> addWish(
  Env env, {
  String name = 'Headphones',
  int priceMinor = 1200000,
  String plan = 'time',
  String targetMonth = '2026-05',
  int? monthlyMinor,
  int savedAlreadyMinor = 0,
}) async {
  final Wish w = await env.wishes.addWish(
    name: name,
    priceMinor: priceMinor,
    plan: plan,
    targetMonth: plan == 'time' ? targetMonth : null,
    monthlyMinor: monthlyMinor,
    savedAlreadyMinor: savedAlreadyMinor,
  );
  return w.id;
}

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });
  tearDown(() => env.close());

  test('adds a wish from a whole sentence with no AI', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a new phone for 80,000 in 8 months');
    final List<Wish> all = await env.wishes.wishes();
    expect(all, hasLength(1));
    final Wish wish = all.single;
    expect(wish.name, 'New phone');
    expect(wish.priceMinor, 8000000);
    expect(wish.plan, 'time');
    expect(wish.targetMonth, '2026-07');
    final CardEntry card = lastCard(await rig.chat());
    expect(card.kind, CardKind.wish);
    expect(card.label, 'Added to your wishlist');
    expect(card.title, 'New phone');
    expect(card.detail, 'Rs 10,000 a month, by July 2026');
    expect(card.canUndo, isTrue);
    expect(card.canEdit, isTrue);
  });

  test('adding a wish can be undone and removes it', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a new phone for 80,000 in 8 months');
    final CardEntry card = lastCard(await rig.chat());
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    expect(await env.wishes.wishes(), isEmpty);
    final CardEntry undone = lastCard(await rig.chat());
    expect(undone.state, CardState.undone);
  });

  test('asks the price, then the time, and keeps the answers', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a camera');
    expect(textsOf(await rig.chat()).last, "What's the price of the camera?");
    expect(await env.wishes.wishes(), isEmpty);

    await rig.engine.send('18,000');
    expect(
      textsOf(await rig.chat()).last,
      'How long do you want to take? You can also give me an amount for each '
      'month.',
    );
    expect(await rig.engine.watchHints().first, [
      'This month',
      '3 months',
      'A year',
    ]);

    await rig.engine.send('a year');
    final Wish wish = (await env.wishes.wishes()).single;
    expect(wish.name, 'Camera');
    expect(wish.priceMinor, 1800000);
    expect(wish.targetMonth, '2026-11');
    final CardEntry card = lastCard(await rig.chat());
    expect(card.label, 'Added to your wishlist');
    expect(card.detail, 'Rs 1,500 a month, by November 2026');
  });

  test('a monthly amount completes the question', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('add a laptop to my wishlist');
    await rig.engine.send('60,000');
    await rig.engine.send('5,000 a month');
    final Wish wish = (await env.wishes.wishes()).single;
    expect(wish.name, 'Laptop');
    expect(wish.plan, 'amount');
    expect(wish.monthlyMinor, 500000);
  });

  test('the question still works after a restart', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a camera');
    await rig.engine.send('18,000');
    rig.restart();
    await rig.engine.send('8 months');
    final Wish wish = (await env.wishes.wishes()).single;
    expect(wish.name, 'Camera');
    expect(wish.targetMonth, '2026-07');
  });

  test('the question expires after 30 minutes', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a camera');
    env.clock.advance(const Duration(minutes: 31));
    await rig.engine.send('18,000');
    expect(await env.wishes.wishes(), isEmpty);
  });

  test('any other message drops the question', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a camera');
    await rig.engine.send('call mum tomorrow');
    expect(await env.db.select(env.db.tasks).get(), isNotEmpty);
    await rig.engine.send('18,000');
    expect(await env.wishes.wishes(), isEmpty);
  });

  test('a wish for a week is planned for this month', () async {
    for (final (String first, String then) in const <(String, String)>[
      ('200', 'within a week'),
      ('with in a week and price is maybe 200', ''),
      ('in a week', '200'),
      ('200', 'This month'),
    ]) {
      final Env fresh = Env(now: DateTime.utc(2025, 12, 22, 9));
      final Rig rig = Rig(fresh);
      await rig.engine.send('I want a camera');
      await rig.engine.send(first);
      if (then.isNotEmpty) await rig.engine.send(then);
      final Wish wish = (await fresh.wishes.wishes()).single;
      expect(wish.name, 'Camera', reason: first);
      expect(wish.priceMinor, 20000, reason: first);
      expect(wish.targetMonth, '2025-12', reason: first);
      expect(lastCard(await rig.chat()).detail, 'Rs 200 this month');
      await fresh.close();
    }
  });

  test('a missing price is asked once, with nothing called added', () async {
    final FakeAi fake = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'add_wish', wish: 'Tripod'),
          ], answer: 'Added it. Tell me the price or how many months.'),
        ),
      );
    final Rig rig = Rig(env, transport: fake.transport);
    await rig.saveClaudeKey();
    await rig.engine.send('I need to buy a tripod for my desk');
    expect(textsOf(await rig.chat()), <String>[
      "What's the price of the tripod?",
    ]);
    expect(await env.wishes.wishes(), isEmpty);
    // The answer is read here, so nothing more is asked of the service.
    await rig.engine.send('with in a week and price is maybe 200');
    expect((await env.wishes.wishes()).single.priceMinor, 20000);
  });

  test('the AI can add a wish and move money', () async {
    final add = claudeText(
      understandText([
        aiAction(
          action: 'add_wish',
          wish: 'Camera',
          wishPrice: 18000,
          wishMonths: 12,
        ),
      ]),
    );
    final money = claudeText(
      understandText([
        aiAction(action: 'wish_money', wish: 'Camera', wishAmount: 5000),
      ]),
    );
    final FakeAi fake = FakeAi()..script.addAll([add, money]);
    final Rig rig = Rig(env, transport: fake.transport);
    await rig.saveClaudeKey();
    await rig.engine.send('I would like a camera put by for later');
    final Wish wish = (await env.wishes.wishes()).single;
    expect(wish.name, 'Camera');
    expect(wish.priceMinor, 1800000);
    await rig.engine.send('move five thousand into the camera plan');
    expect((await env.wishes.planForWish(wish.id)).savedMinor, 500000);
    expect(
      textsOf(await rig.chat()).last,
      'Rs 5,000 set aside for Camera. Rs 13,000 to go. '
      "This month's budget has Rs 30,000 left.",
    );
  });

  test('set aside reports the left amount and the budget', () async {
    final Rig rig = Rig(env);
    await addWish(env);
    await rig.engine.send('put 5,000 towards the headphones');
    expect(
      textsOf(await rig.chat()).last,
      'Rs 5,000 set aside for Headphones. Rs 7,000 to go. '
      "This month's budget has Rs 30,000 left.",
    );
    final CardEntry card = lastCard(await rig.chat());
    expect(card.label, 'Money set aside');
    expect(card.canUndo, isTrue);
  });

  test('set aside says when everything is saved', () async {
    final Rig rig = Rig(env);
    await addWish(env, name: 'Phone', priceMinor: 500000);
    await rig.engine.send('set aside 5000 for the phone');
    expect(
      textsOf(await rig.chat()).last,
      'Rs 5,000 set aside for Phone. You have all of it now! '
      "This month's budget has Rs 30,000 left.",
    );
  });

  test('set aside says when the budget goes over', () async {
    await setBudget(env, 400000);
    final Rig rig = Rig(env);
    await addWish(env, name: 'Phone', priceMinor: 500000);
    await rig.engine.send('set aside 5000 for the phone');
    expect(
      textsOf(await rig.chat()).last,
      'Rs 5,000 set aside for Phone. You have all of it now! '
      "That puts this month's budget Rs 1,000 over.",
    );
  });

  test('taking back never takes more than was saved and says so', () async {
    final Rig rig = Rig(env);
    final String id = await addWish(env);
    await env.wishes.setAside(id, 400000);
    await rig.engine.send('take 10,000 back from the headphones');
    final WishPlan plan = await env.wishes.planForWish(id);
    expect(plan.savedMinor, 0);
    expect(
      textsOf(await rig.chat()).last,
      'You had only Rs 4,000 saved for Headphones, so I took that back. '
      'Rs 12,000 to go. '
      "This month's budget has Rs 35,000 left.",
    );
    final CardEntry card = lastCard(await rig.chat());
    expect(card.label, 'Money taken back');
  });

  test('a money move can be undone', () async {
    final Rig rig = Rig(env);
    final String id = await addWish(env);
    await rig.engine.send('put 5,000 towards the headphones');
    final CardEntry card = lastCard(await rig.chat());
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    expect((await env.wishes.planForWish(id)).savedMinor, 0);
    expect((await env.money.monthBudget('2025-12')).asideMinor, 0);
  });

  test('several matching wishes ask which one', () async {
    await addWish(env, name: 'Headphones');
    await addWish(
      env,
      name: 'Headphones Pro',
      priceMinor: 2400000,
      targetMonth: '2026-08',
    );
    final Rig rig = Rig(env);
    await rig.engine.send('put 5,000 towards the headphones');
    expect(
      textsOf(await rig.chat()).last,
      'Which wish: Headphones or Headphones Pro?',
    );
    await rig.engine.send('Headphones');
    final List<Wish> all = await env.wishes.wishes();
    final Wish plain = all.firstWhere((Wish w) => w.name == 'Headphones');
    final Wish pro = all.firstWhere((Wish w) => w.name == 'Headphones Pro');
    expect((await env.wishes.planForWish(plain.id)).savedMinor, 500000);
    expect((await env.wishes.planForWish(pro.id)).savedMinor, 0);
  });

  test('wishlist question lists every wish and the empty answer', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('show my wishlist');
    expect(
      textsOf(await rig.chat()).last,
      'Nothing yet. Tell me what you want and what it costs.',
    );

    final String id = await addWish(
      env,
      name: 'New phone',
      priceMinor: 4000000,
    );
    await env.wishes.setAside(id, 1600000);
    await rig.engine.send('show my wishlist');
    final TextEntry entry = (await rig.chat()).whereType<TextEntry>().last;
    expect(entry.list, isNotNull);
    expect(entry.list!.heading, 'Your wishlist');
    expect(entry.list!.kind, TalkListKind.wish);
    final TalkListRow row = entry.list!.rows.single;
    expect(row.type, TalkListRowType.wish);
    expect(row.title, 'New phone');
    expect(row.right, 'Rs 16,000 of Rs 40,000');
  });

  test('asking about one wish gives saved, to go and monthly', () async {
    final Rig rig = Rig(env);
    final String id = await addWish(env);
    await env.wishes.setAside(id, 400000);
    await rig.engine.send('how much have I saved for the headphones?');
    expect(
      textsOf(await rig.chat()).last,
      'Headphones: Rs 4,000 saved, Rs 8,000 to go, Rs 2,000 a month.',
    );
  });

  test('the budget answer mentions money set aside for wishes', () async {
    final Rig rig = Rig(env);
    await addWish(env);
    await rig.engine.send('put 5,000 towards the headphones');
    await rig.engine.send('how much budget is left this month');
    expect(
      textsOf(await rig.chat()).last,
      contains('That is after setting aside Rs 5,000 for your wishes.'),
    );
  });

  test('a tight monthly budget gets one more sentence', () async {
    await setBudget(env, 300000);
    final Rig rig = Rig(env);
    await rig.engine.send('I want a laptop for 12,000 in 3 months');
    expect(
      textsOf(await rig.chat()).last,
      'Your monthly budget has room for about Rs 3,000 a month, and this needs '
      'Rs 4,000. Tap Edit to give it more time.',
    );
    await rig.engine.send('I want a phone for 12,000 in 2 months');
    expect(
      textsOf(await rig.chat()).last,
      'Your monthly budget has no room left for this. '
      'Tap Edit to give it more time.',
    );
  });

  test('a sentence that is not a wish stays a task', () async {
    final Rig rig = Rig(env);
    await rig.engine.send('I want a coffee');
    expect(await env.wishes.wishes(), isEmpty);
  });
}
