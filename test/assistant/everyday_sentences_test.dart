import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/helpers.dart' show tableCounts;
import 'support.dart';

/// What one sent sentence should produce.
sealed class Want {
  const Want();
}

/// A card of [kind] in [state] (added by default). [title]/[detail] are
/// checked when given; cards are matched in order.
final class CardWant extends Want {
  const CardWant(
    this.kind, {
    this.title,
    this.detail,
    this.state = CardState.added,
  });

  final CardKind kind;
  final String? title;
  final String? detail;
  final CardState state;
}

/// A plain answer containing [has].
final class TextWant extends Want {
  const TextWant(this.has);
  final String has;
}

/// A readable list answer of [kind], optionally with [heading].
final class ListWant extends Want {
  const ListWant(this.kind, {this.heading});
  final TalkListKind kind;
  final String? heading;
}

/// Nothing is written to any data table (the chat log aside).
final class SavedWant extends Want {
  const SavedWant();
}

void main() {
  late Env env;
  late Rig rig;
  final problems = <String>[];

  setUp(() async {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    rig = Rig(env);
    await env.tasks.createTask(
      title: 'Gym session',
      day: '2025-12-22',
      timeMinutes: 18 * 60,
    );
    await env.tasks.createTask(
      title: 'Call dentist',
      day: '2025-12-23',
      timeMinutes: 10 * 60,
    );
    await env.tasks.createTask(title: 'Pay rent', day: '2025-12-22');
    await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');
    await env.habits.createHabit(name: 'Water', kind: 'check');
    // Spending patterns must not add a card of their own to the answers.
    await env.settings.setBool(SettingKeys.noticePatterns, false);
    problems.clear();
  });

  tearDown(() => env.close());

  Future<void> send(String sentence, List<Want> wants) async {
    final before = (await rig.engine.watchChat().first).length;
    final countsBefore = await tableCounts(env.db)
      ..remove('chatMessages');
    await rig.engine.send(sentence);
    final all = await rig.engine.watchChat().first;
    final fresh = all.sublist(before);
    final cards = cardsOf(fresh);
    var ci = 0;
    var sawCard = false;
    try {
      for (final w in wants) {
        if (w is CardWant) {
          sawCard = true;
          expect(
            cards.length,
            greaterThan(ci),
            reason: 'expected ${w.kind.name} card, got $cards',
          );
          final c = cards[ci++];
          expect(c.kind, w.kind);
          expect(c.state, w.state);
          if (w.title != null) expect(c.title, w.title);
          if (w.detail != null) expect(c.detail, w.detail);
        } else if (w is TextWant) {
          final texts = textsOf(fresh);
          expect(
            texts.any((t) => t.contains(w.has)),
            isTrue,
            reason: 'expected an answer containing "${w.has}", got $texts',
          );
        } else if (w is ListWant) {
          final lists = fresh
              .whereType<TextEntry>()
              .where((TextEntry t) => t.list != null)
              .toList();
          expect(
            lists.any(
              (TextEntry t) =>
                  t.list!.kind == w.kind &&
                  (w.heading == null || t.list!.heading.contains(w.heading!)),
            ),
            isTrue,
            reason:
                'expected a ${w.kind.name} list, got '
                '${lists.map((TextEntry t) => t.list!.heading).toList()}',
          );
        } else if (w is SavedWant) {
          final after = await tableCounts(env.db)
            ..remove('chatMessages');
          expect(after, countsBefore, reason: 'should save nothing');
        }
      }
      if (sawCard) {
        expect(cards.length, ci, reason: 'extra cards: $cards');
      } else {
        expect(cards, isEmpty, reason: 'saved a card unexpectedly: $cards');
      }
    } catch (e) {
      problems.add('"$sentence" -> $e');
    }
  }

  void report() {
    expect(problems, isEmpty, reason: problems.join('\n'));
    problems.clear();
  }

  group('tasks and reminders', () {
    test('twenty five everyday sentences', () async {
      const t = CardKind.task;
      await send('remind me to call sam at 3 pm tomorrow', [
        const CardWant(t, title: 'Call sam', detail: 'Tomorrow, 3:00 pm'),
      ]);
      await send('remind me to pay the electricity bill on friday', [
        const CardWant(
          t,
          title: 'Pay the electricity bill',
          detail: 'Fri 26 Dec, 9:00 am',
        ),
      ]);
      await send('add buy stamps to my list', [
        const CardWant(t, title: 'Buy stamps', detail: 'Today'),
      ]);
      await send('remind me in 20 minutes to stretch', [
        const CardWant(t, title: 'Stretch', detail: 'Today, 9:20 am'),
      ]);
      await send('remind me in 2 hours to check the oven', [
        const CardWant(t, title: 'Check the oven', detail: 'Today, 11:00 am'),
      ]);
      await send('set a reminder to call the dentist tomorrow at 10', [
        const CardWant(
          t,
          title: 'Call the dentist',
          detail: 'Tomorrow, 10:00 am',
        ),
      ]);
      await send('remind me to submit the report on the 5th', [
        const CardWant(
          t,
          title: 'Submit the report',
          detail: 'Mon 5 Jan, 9:00 am',
        ),
      ]);
      await send('call uncle at 5:30pm', [
        const CardWant(t, title: 'Call uncle', detail: 'Today, 5:30 pm'),
      ]);
      await send('remind me to wake up at 6 tomorrow', [
        const CardWant(t, title: 'Wake up', detail: 'Tomorrow, 6:00 am'),
      ]);
      await send('remind me to buy milk and eggs', [
        const CardWant(
          t,
          title: 'Buy milk and eggs',
          detail: 'Tomorrow, 9:00 am',
        ),
      ]);
      await send('dont forget to renew my passport tonight', [
        const CardWant(t, title: 'Renew my passport', detail: 'Today, 8:00 pm'),
      ]);
      await send('new task: pick up the dry cleaning on monday', [
        const CardWant(t, title: 'Pick up the dry cleaning', detail: 'Today'),
      ]);
      await send('remind me to stretch every weekday at 7', [
        const CardWant(t, title: 'Stretch', detail: 'Today, 7:00 pm, weekdays'),
      ]);
      await send('remind me to water the garden every evening', [
        const CardWant(
          t,
          title: 'Water the garden',
          detail: 'Tomorrow, 7:00 pm, every day',
        ),
      ]);
      await send('remind me to submit taxes next friday at 9am', [
        const CardWant(t, title: 'Submit taxes', detail: 'Fri 26 Dec, 9:00 am'),
      ]);
      await send('please remind me about the meeting at 3', [
        const CardWant(t, title: 'Meeting', detail: 'Today, 3:00 pm'),
      ]);
      await send('remind me tomorrow at quarter to 7 to leave', [
        const CardWant(t, title: 'Leave', detail: 'Tomorrow, 6:45 am'),
      ]);
      await send('remind me to call the bank on 3 jan', [
        const CardWant(t, title: 'Call the bank', detail: 'Sat 3 Jan, 9:00 am'),
      ]);
      await send('reminder: water the plants at 7 am', [
        const CardWant(
          t,
          title: 'Water the plants',
          detail: 'Tomorrow, 7:00 am',
        ),
      ]);
      await send('um so remind me to email the landlord at 4 pm', [
        const CardWant(
          t,
          title: 'Email the landlord',
          detail: 'Today, 4:00 pm',
        ),
      ]);
      await send('remind me to pick up parcel at 6', [
        const CardWant(t, title: 'Pick up parcel', detail: 'Today, 6:00 pm'),
      ]);
      await send('remind me to buy a gift for maya on the 31st', [
        const CardWant(
          t,
          title: 'Buy a gift for maya',
          detail: 'Wed 31 Dec, 9:00 am',
        ),
      ]);
      await send('i need to finish the presentation by friday', [
        const CardWant(
          t,
          title: 'Finish the presentation',
          detail: 'Fri 26 Dec',
        ),
      ]);
      await send('dentist appointment friday at 10', [
        const CardWant(
          t,
          title: 'Dentist appointment',
          detail: 'Fri 26 Dec, 10:00 am',
        ),
      ]);
      await send('remind me tomorrow for call mom at 5', [
        const CardWant(t, title: 'Call mom', detail: 'Tomorrow, 5:00 pm'),
      ]);
      // Misheard words.
      await send('set a remainder for call uncle at 5', [
        const CardWant(t, title: 'Call uncle', detail: 'Today, 5:00 pm'),
      ]);
      await send('remind me to leave at too o\'clock', [
        const CardWant(t, title: 'Leave', detail: 'Today, 2:00 pm'),
      ]);
      await send('remind me to call dad at for pm', [
        const CardWant(t, title: 'Call dad', detail: 'Today, 4:00 pm'),
      ]);
      await send('remind me in too hours to check the gas', [
        const CardWant(t, title: 'Check the gas', detail: 'Today, 11:00 am'),
      ]);
      // Two requests in one sentence.
      await send('remind me to call sam at 3 and add eggs to my list', [
        const CardWant(t, title: 'Call sam', detail: 'Today, 3:00 pm'),
        const CardWant(t, title: 'Eggs', detail: 'Today'),
      ]);
      // A statement that is no request.
      await send('i already paid the rent this month', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      report();
    });
  });

  group('habits', () {
    test('twenty everyday sentences', () async {
      const h = CardKind.habit;
      await send('every day drink water', [
        const CardWant(h, title: 'Drink water', detail: 'Check off each day'),
      ]);
      await send('drink 8 glasses of water daily', [
        const CardWant(h, title: 'Drink water', detail: 'Goal 8 glasses'),
      ]);
      await send('walk 10000 steps every day', [
        const CardWant(h, title: 'Walk', detail: 'Steps'),
      ]);
      await send('meditate every morning', [
        const CardWant(
          h,
          title: 'Meditate',
          detail: 'Check off each day, 8:00 am',
        ),
      ]);
      await send('stretch every weekday', [
        const CardWant(h, title: 'Stretch', detail: 'Check off on weekdays'),
      ]);
      await send('go to gym every mon and fri at 6', [
        const CardWant(
          h,
          title: 'Go to gym',
          detail: 'Check off Mon and Fri, 6:00 pm',
        ),
      ]);
      await send('track my water intake', [
        const CardWant(h, title: 'Water intake', detail: 'Check off each day'),
      ]);
      await send('read 10 pages every night', [
        const CardWant(h, title: 'Read', detail: 'Goal 10 pages, 9:00 pm'),
      ]);
      await send('drink water every hour', [
        const CardWant(
          h,
          title: 'Drink water',
          detail: 'Check off each day, every hour, 8:00 am to 10:00 pm',
        ),
      ]);
      await send('remind me to stretch my legs every 2 hours', [
        const CardWant(
          h,
          title: 'Stretch my legs',
          detail: 'Check off each day, every 2 hours, 8:00 am to 10:00 pm',
        ),
      ]);
      await send('drink water every 30 minutes', [
        const CardWant(
          h,
          title: 'Drink water',
          detail: 'Check off each day, every 30 min, 8:00 am to 10:00 pm',
        ),
      ]);
      await send('drink water hourly from 9 am to 6 pm', [
        const CardWant(
          h,
          title: 'Drink water',
          detail: 'Check off each day, every hour, 9:00 am to 6:00 pm',
        ),
      ]);
      await send('practice guitar every tuesday and thursday', [
        const CardWant(
          h,
          title: 'Practice guitar',
          detail: 'Check off Tue and Thu',
        ),
      ]);
      await send('new habit: floss daily', [
        const CardWant(h, title: 'Floss', detail: 'Check off each day'),
      ]);
      await send('i want to read every night', [
        const CardWant(h, title: 'Read', detail: 'Check off each day, 9:00 pm'),
      ]);
      // Voice filler.
      await send('so um drink water every hour', [
        const CardWant(
          h,
          title: 'Drink water',
          detail: 'Check off each day, every hour, 8:00 am to 10:00 pm',
        ),
      ]);
      await send('drink water every hour please', [
        const CardWant(
          h,
          title: 'Drink water',
          detail: 'Check off each day, every hour, 8:00 am to 10:00 pm',
        ),
      ]);
      // Logging.
      await send('log stretch', [
        const CardWant(h, title: 'Stretch', detail: 'Logged 1'),
      ]);
      await send('walked 5000 steps', [
        // The Walk habit is a routine (steps kind), which has no amount to
        // log; the engine says so instead of saving something wrong.
        const TextWant('steps are ticked off'),
        const SavedWant(),
      ]);
      await send('drank 2 glasses of water', [
        const CardWant(h, title: 'Water', detail: 'Logged 2'),
      ]);
      await send('piyo 2 gilas paani', [
        const CardWant(h, title: 'Water', detail: 'Logged 2'),
      ]);
      await send('count 10 glasses today', [
        const TextWant('no habit'),
        const SavedWant(),
      ]);
      await send('i did yoga', [const TextWant('no habit'), const SavedWant()]);
      // No clear repeat or goal: ask instead of guessing.
      await send('every few hours stretch', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      // A statement that is no request.
      await send('i already drank water', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('that was a long day', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      report();
    });
  });

  group('money', () {
    test('twenty four everyday sentences', () async {
      const m = CardKind.money;
      await send('spent 450 on lunch', [
        const CardWant(m, title: 'lunch', detail: 'Rs 450, Eating out'),
      ]);
      await send('paid 1200 for groceries', [
        const CardWant(m, title: 'groceries', detail: 'Rs 1,200, Groceries'),
      ]);
      await send('received 5000 salary', [
        const CardWant(m, title: 'salary', detail: 'Rs 5,000, income'),
      ]);
      await send('got paid 45000', [
        const CardWant(m, title: 'Income', detail: 'Rs 45,000, income'),
      ]);
      await send('spent 2k on food', [
        const CardWant(m, title: 'food', detail: 'Rs 2,000, Groceries'),
      ]);
      await send('spent 1.5 lakh on a phone', [
        const CardWant(m, title: 'phone', detail: 'Rs 150,000, Bills'),
      ]);
      await send('bought a burger for 300', [
        const CardWant(m, title: 'burger', detail: 'Rs 300, Eating out'),
      ]);
      await send('spent rs. 500 on rent yesterday', [
        const CardWant(m, title: 'rent', detail: 'Rs 500, Bills'),
      ]);
      // Two requests in one sentence.
      await send('spent 200 on taxi and 150 on momo', [
        const CardWant(m, title: 'taxi', detail: 'Rs 200, Transport'),
        const CardWant(m, title: 'momo', detail: 'Rs 150, Eating out'),
      ]);
      await send('kharcha 300 momo', [
        const CardWant(m, title: 'momo', detail: 'Rs 300, Eating out'),
      ]);
      await send('250 for momo', [
        const CardWant(m, title: 'momo', detail: 'Rs 250, Eating out'),
      ]);
      await send('lunch cost me 450', [
        const CardWant(m, title: 'lunch', detail: 'Rs 450, Eating out'),
      ]);
      await send('taxi 300', [
        const CardWant(m, title: 'taxi', detail: 'Rs 300, Transport'),
      ]);
      await send('salary 60000 received', [
        const CardWant(m, title: 'salary', detail: 'Rs 60,000, income'),
      ]);
      await send('got 2000 from dad', [
        const CardWant(m, title: 'dad', detail: 'Rs 2,000, income'),
      ]);
      await send('add 500 income from freelancing', [
        const CardWant(m, title: 'freelancing', detail: 'Rs 500, income'),
      ]);
      await send('spent 75.50 on bus fare', [
        const CardWant(m, title: 'bus fare', detail: 'Rs 75.50, Transport'),
      ]);
      await send('paid 3000 rent', [
        const CardWant(m, title: 'rent', detail: 'Rs 3,000, Bills'),
      ]);
      await send('bought laptop for 1,20,000', [
        const CardWant(m, title: 'laptop', detail: 'Rs 120,000, Spending'),
      ]);
      await send('spent 300 on quartz', [
        const CardWant(m, title: 'quartz', detail: 'Rs 300, Spending'),
      ]);
      await send('um spent 100 on chai today', [
        const CardWant(m, title: 'chai', detail: 'Rs 100, Eating out'),
      ]);
      await send('i pay 500 for phone bill', [
        const CardWant(m, title: 'phone bill', detail: 'Rs 500, Bills'),
      ]);
      await send('spent 1000 on movie tickets', [
        const CardWant(m, title: 'movie tickets', detail: 'Rs 1,000, Spending'),
      ]);
      // Broken English and no punctuation.
      await send('spent 99 on chai', [
        const CardWant(m, title: 'chai', detail: 'Rs 99, Eating out'),
      ]);
      // Statements that are no request.
      await send('i spent a lot today', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('spent for hundred on lunch', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      report();
    });
  });

  group('food and meals', () {
    test('eighteen everyday sentences', () async {
      const f = CardKind.meal;
      await send('I had rice and dal', [
        const CardWant(
          f,
          title: 'rice, dal',
          detail: '385 kcal, 15 g protein, breakfast',
        ),
      ]);
      await send('I ate dal bhat for lunch', [
        const CardWant(
          f,
          title: 'dal bhat',
          detail: '520 kcal, 18 g protein, lunch',
        ),
      ]);
      await send('had a samosa and chiya', [
        const CardWant(
          f,
          title: 'samosa, chiya',
          detail: '350 kcal, 8 g protein, breakfast',
        ),
      ]);
      await send('I had 2 eggs and toast', [
        const CardWant(
          f,
          title: 'egg, toast',
          detail: '236 kcal, 15 g protein, breakfast',
        ),
      ]);
      await send('breakfast: poha and milk', [
        const CardWant(
          f,
          title: 'poha, milk',
          detail: '370 kcal, 14 g protein, breakfast',
        ),
      ]);
      await send('I had sushi for dinner', [
        const CardWant(
          f,
          title: 'sushi',
          detail: '300 kcal, 12 g protein, dinner',
        ),
      ]);
      await send('I ate 3 momos', [
        const CardWant(
          f,
          title: 'momo',
          detail: '630 kcal, 27 g protein, breakfast',
        ),
      ]);
      await send('lunch was chicken rice bowl', [
        const CardWant(
          f,
          title: 'chicken rice bowl',
          detail: '520 kcal, 32 g protein, lunch',
        ),
      ]);
      await send('I had a mango lassi', [
        const CardWant(
          f,
          title: 'mango lassi',
          detail: '210 kcal, 6 g protein, breakfast',
        ),
      ]);
      await send('I had bread and butter', [
        const CardWant(
          f,
          title: 'bread and butter',
          detail: '150 kcal, 3 g protein, breakfast',
        ),
      ]);
      await send('i ate two bananas', [
        const CardWant(
          f,
          title: 'banana',
          detail: '210 kcal, 2 g protein, breakfast',
        ),
      ]);
      await send('had too chapati', [
        const CardWant(
          f,
          title: 'chapati',
          detail: '240 kcal, 8 g protein, breakfast',
        ),
      ]);
      await send('I drank coffee', [
        const CardWant(f, title: 'coffee', detail: '5 kcal, breakfast'),
      ]);
      // Voice filler.
      await send('um so I had pasta for lunch', [
        const CardWant(
          f,
          title: 'pasta',
          detail: '310 kcal, 11 g protein, lunch',
        ),
      ]);
      // Unknown food asks, never guesses.
      await send('I had 2 rotis and curry', [
        const TextWant("don't know"),
        const SavedWant(),
      ]);
      await send('I had a bowl of stew', [
        const TextWant("don't know"),
        const SavedWant(),
      ]);
      await send('i had for eggs', [
        const TextWant("don't know"),
        const SavedWant(),
      ]);
      // Statements and questions save nothing.
      await send('we should eat out sometime', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('I already drank water', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('what should I eat for dinner', [
        const TextWant('kcal'),
        const SavedWant(),
      ]);
      report();
    });
  });

  group('questions', () {
    test('never save anything', () async {
      await send("what's next", [const TextWant('Next:'), const SavedWant()]);
      await send('what is on today', [
        const ListWant(TalkListKind.day),
        const SavedWant(),
      ]);
      await send('what do i have tomorrow', [
        const ListWant(TalkListKind.day),
        const SavedWant(),
      ]);
      await send('how much budget is left this month', [
        const TextWant('left this month'),
        const SavedWant(),
      ]);
      await send('how was my week', [
        const TextWant('Last 7 days'),
        const SavedWant(),
      ]);
      await send('what do you know about me', [
        const TextWant('know'),
        const SavedWant(),
      ]);
      await send('did i finish my tasks', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('is my rent paid', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('what time is it', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('can you tell me a joke', [
        const TextWant('Try'),
        const SavedWant(),
      ]);
      await send('how many tasks do i have', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('when is my next reminder', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('what did i eat today', [
        const TextWant('Nothing was eaten today'),
        const SavedWant(),
      ]);
      await send('do i have any bills due', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('show me my spending this week', [
        const TextWant('Nothing was spent this week'),
        const SavedWant(),
      ]);
      await send('what is my budget for food', [
        const TextWant('left this month'),
        const SavedWant(),
      ]);
      await send('how much did i spend on food', [
        const TextWant('left this month'),
        const SavedWant(),
      ]);
      await send('anything planned for sunday', [
        const ListWant(TalkListKind.day),
        const SavedWant(),
      ]);
      await send('what should i cook tonight', [
        const TextWant('Nothing logged yet today'),
        const SavedWant(),
      ]);
      await send('did the dentist appointment get moved', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('is there anything on friday', [
        const ListWant(TalkListKind.day),
        const SavedWant(),
      ]);
      await send('what time does the store close', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      // Small talk and capabilities.
      await send('hi', [const TextWant('Hi.'), const SavedWant()]);
      await send('thanks', [
        const TextWant("You're welcome"),
        const SavedWant(),
      ]);
      await send('what can you do', [
        const TextWant('I can add'),
        const SavedWant(),
      ]);
      await send('bye', [const TextWant('Bye'), const SavedWant()]);
      report();
    });
  });

  group('changes and follow-ups', () {
    test('twenty eight everyday sentences', () async {
      const c = CardKind.change;
      await send('move gym to 7', [
        const CardWant(c, title: 'Gym session', detail: '7:00 pm'),
      ]);
      await send('move gym session to 6 am', [
        const CardWant(c, title: 'Gym session', detail: '6:00 am'),
      ]);
      // A follow-up with no task named asks instead of guessing.
      await send('make it 6', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('move dentist to friday at 9', [
        const CardWant(c, title: 'Call dentist', detail: 'Fri 26 Dec, 9:00 am'),
      ]);
      await send('reschedule the wash scooter task to 7 pm', [
        const CardWant(c, title: 'Wash scooter', detail: '7:00 pm'),
      ]);
      await send('put wash scooter in the Home category', [
        const CardWant(
          c,
          title: 'Wash scooter',
          detail: 'In Home, new category',
        ),
      ]);
      await send('undo', [const TextWant('Undone: Wash scooter.')]);
      // Move the clock on so "my last task" is unambiguous: the frozen test
      // clock gives every task the same created-at stamp.
      env.clock.advance(const Duration(minutes: 1));
      await send('remind me to call deepa at 8', [
        const CardWant(
          CardKind.task,
          title: 'Call deepa',
          detail: 'Today, 8:00 pm',
        ),
      ]);
      await send('delete my last task', [
        const CardWant(
          c,
          title: 'Call deepa',
          detail: 'The newest task',
          state: CardState.asking,
        ),
        const SavedWant(),
      ]);
      await send('undo', [const TextWant('Undone: Call deepa.')]);
      await send('rename gym session to workout', [
        const CardWant(c, title: 'workout', detail: 'Changed'),
      ]);
      await send('it under category name Home', [
        const TextWant('Which task'),
        const SavedWant(),
      ]);
      await send('finish wash scooter', [
        const CardWant(c, title: 'Wash scooter', detail: 'Today'),
      ]);
      await send('delete the pay rent task', [
        const CardWant(
          c,
          title: 'Pay rent',
          detail: 'Removes the task',
          state: CardState.asking,
        ),
        const SavedWant(),
      ]);
      await send('mark the rent as done', [
        const CardWant(c, title: 'Pay rent', detail: 'Today'),
      ]);
      await send('cancel my call dentist reminder', [
        const CardWant(
          c,
          title: 'Call dentist',
          detail: 'Removes the task',
          state: CardState.asking,
        ),
        const SavedWant(),
      ]);
      await send('delete that', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('no i meant tomorrow', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('snooze it', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('push my meeting by an hour', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('change my calorie goal to 2000', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('reschedule my dentist visit', [
        const TextWant("I didn't understand"),
        const SavedWant(),
      ]);
      await send('remember that i take insulin at night', [
        const CardWant(
          CardKind.memory,
          title: 'You take insulin at night',
          detail: 'Routine',
        ),
      ]);
      await send('what do you know about me', [
        const TextWant('insulin'),
        const SavedWant(),
      ]);
      await send('forget the tea preference', [
        const TextWant("don't have that in memory"),
        const SavedWant(),
      ]);
      // A reminder with no title asks, then the next message fills it.
      await send('remind me tonight', [
        const TextWant('What should I remind you about?'),
        const SavedWant(),
      ]);
      await send('call the plumber', [
        const CardWant(
          CardKind.task,
          title: 'Call the plumber',
          detail: 'Today, 8:00 pm',
        ),
      ]);
      await send('remind me tomorrow', [
        const TextWant('What should I remind you about?'),
        const SavedWant(),
      ]);
      await send('cancel', [
        const TextWant('Okay, nothing added.'),
        const SavedWant(),
      ]);
      report();
    });
  });
}
