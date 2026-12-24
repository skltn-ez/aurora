// 210 everyday sentences the way students type them: English and romanised
// Nepali (bholi, parsi, aaja, beluka, bihana, 5 baje, sanjha, kharcha, khaye,
// samjhau), with typos and no punctuation. Each row is what a sensible
// person would expect. A row that expects NotUnderstood must never become a
// task.
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Tuesday, 4 pm.
final DateTime _now = DateTime(2026, 12, 22, 16);

String _two(int n) => n.toString().padLeft(2, '0');

String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _number(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// One short line per result, so a table row reads like its expectation.
String _describe(LocalAgentResult r) {
  return switch (r) {
    AddTask() => [
      'AddTask',
      r.title,
      _day(r.day),
      r.time?.toString() ?? '-',
      if (!r.repeat.isNever) r.repeat.toString(),
    ].join('|'),
    AddHabit() => [
      'AddHabit',
      r.name,
      r.kind.name,
      _number(r.goal),
      r.repeat.toString(),
      r.time?.toString() ?? '-',
    ].join('|'),
    LogHabit() => ['LogHabit', r.habit, _number(r.amount)].join('|'),
    AddSpending() => [
      'AddSpending',
      r.amountMinorUnits,
      r.category,
      _day(r.day),
    ].join('|'),
    AddIncome() => [
      'AddIncome',
      r.amountMinorUnits,
      r.category,
      _day(r.day),
    ].join('|'),
    AddMeal() => [
      'AddMeal',
      r.mealType.name,
      r.items.map((item) => item.name).join(';'),
    ].join('|'),
    NeedsTitle() => [
      'NeedsTitle',
      _day(r.day),
      r.time?.toString() ?? '-',
    ].join('|'),
    ChangeTask() => [
      'ChangeTask',
      r.words,
      r.day == null ? '-' : _day(r.day!),
      r.time?.toString() ?? '-',
      if (r.timeUnclear) 'unclear',
      if (r.title != null) 'title=${r.title}',
    ].join('|'),
    DeleteTask() => 'DeleteTask|${r.words}',
    DeleteLast() => 'DeleteLast',
    UndoLast() => 'UndoLast',
    ListItems() => [
      'ListItems',
      r.kind.name,
      r.day,
      if (r.endDay != null) r.endDay!,
    ].join('|'),
    CompleteTask() => 'CompleteTask|${r.words}',
    Question() => 'Question|${r.kind.name}',
    SmallTalk() => 'SmallTalk|${r.kind.name}',
    RefusedSecret() => 'RefusedSecret|${r.kind.name}',
    ListFacts() => 'ListFacts',
    Several() => 'Several[${r.results.map(_describe).join(' ; ')}]',
    NotUnderstood() => 'NotUnderstood',
    _ => r.runtimeType.toString(),
  };
}

/// Sentence, then what a sensible person expects.
const List<(String, String)> _rows = <(String, String)>[
  // Tasks and reminders (1-30).
  ('remind me to call mum at 6', 'AddTask|call mum|2026-12-22|18:00'),
  ('remind me to pay rent tmrw 9am', 'AddTask|pay rent|2026-12-23|09:00'),
  ('remnd me to buy milk tonite', 'AddTask|buy milk|2026-12-22|20:00'),
  ('call dentist bholi 10 baje', 'AddTask|call dentist|2026-12-23|10:00'),
  ('ma bholi 5 baje dentist janchu', 'AddTask|dentist|2026-12-23|17:00'),
  ('aaja 6 baje meeting', 'AddTask|meeting|2026-12-22|18:00'),
  ('beluka 8 baje call mum', 'AddTask|call mum|2026-12-22|20:00'),
  ('bihana 6 baje jogging', 'AddTask|jogging|2026-12-23|06:00'),
  ('sanjha 5 baje call bhai', 'AddTask|call bhai|2026-12-22|17:00'),
  ('parsi 10 baje bank jaane', 'AddTask|bank|2026-12-24|10:00'),
  ('kal 5 baje dentist', 'NotUnderstood'),
  ('ma bholi 5 baje kaam garchu', 'NotUnderstood'),
  ('remind me tonight', 'NeedsTitle|2026-12-22|20:00'),
  ('remind me tomorrow', 'NeedsTitle|2026-12-23|09:00'),
  ('dont forget to buy milk tonight', 'AddTask|buy milk|2026-12-22|20:00'),
  ('i need to call mum tomorrow at 5', 'AddTask|call mum|2026-12-23|17:00'),
  (
    'submit assignment by monday 9am',
    'AddTask|submit assignment|2026-12-28|09:00',
  ),
  (
    'remind me to pay electricity bill on 25 dec',
    'AddTask|pay electricity bill|2026-12-25|09:00',
  ),
  (
    'remind me on 3rd jan to renew passport',
    'AddTask|renew passport|2027-01-03|09:00',
  ),
  ('reminder call dad at 7', 'AddTask|call dad|2026-12-22|19:00'),
  ('to do: buy stamps', 'AddTask|buy stamps|2026-12-22|-'),
  ('gym tomorrow 6am', 'AddTask|gym|2026-12-23|06:00'),
  ('tomorrow 6am gym', 'AddTask|gym|2026-12-23|06:00'),
  ('dentist bholi', 'AddTask|dentist|2026-12-23|-'),
  ('mom ko birthday 25 dec', 'AddTask|mom ko birthday|2026-12-25|-'),
  (
    'remind me to take medicine tonight',
    'AddTask|take medicine|2026-12-22|20:00',
  ),
  ('remind me to eat lunch at 1', 'AddTask|eat lunch|2026-12-23|13:00'),
  (
    'remind me to call hajur aama at 7 pm',
    'AddTask|call hajur aama|2026-12-22|19:00',
  ),
  ('remind me to call bank monday', 'AddTask|call bank|2026-12-28|09:00'),
  ('bholi bihana 7 baje gym', 'AddTask|gym|2026-12-23|07:00'),
  ('remind me in 2 hours to check oven', 'AddTask|check oven|2026-12-22|18:00'),

  // Spending and income (31-50).
  ('kharcha 300 momo', 'AddSpending|30000|Eating out|2026-12-22'),
  ('kharcha 1,000 for groceries', 'AddSpending|100000|Groceries|2026-12-22'),
  ('kharcha 1500 bazar', 'AddSpending|150000|Groceries|2026-12-22'),
  (
    'spent 200 on taxi and 150 on momo',
    'Several[AddSpending|20000|Transport|2026-12-22 ; '
        'AddSpending|15000|Eating out|2026-12-22]',
  ),
  ('spent 250 on momo yesterday', 'AddSpending|25000|Eating out|2026-12-21'),
  (
    'spent 200 on taxi and 150 on momo yesterday',
    'Several[AddSpending|20000|Transport|2026-12-21 ; '
        'AddSpending|15000|Eating out|2026-12-21]',
  ),
  ('paid 1200 for internet bill', 'AddSpending|120000|Bills|2026-12-22'),
  ('bought laptop for 1,20,000', 'AddSpending|12000000|Other|2026-12-22'),
  ('spent 2 lakh on a bike', 'AddSpending|20000000|Other|2026-12-22'),
  ('spent 1.5 lakh on a car', 'AddSpending|15000000|Other|2026-12-22'),
  ('bought bike for 50k', 'AddSpending|5000000|Other|2026-12-22'),
  ('spent rs 500 on tea', 'AddSpending|50000|Eating out|2026-12-22'),
  ('electricity bill 1200', 'AddSpending|120000|Bills|2026-12-22'),
  ('spent 300 on fuel today', 'AddSpending|30000|Transport|2026-12-22'),
  ('50k bonus received', 'AddIncome|5000000|Income|2026-12-22'),
  ('got paid 60000 salary', 'AddIncome|6000000|Salary|2026-12-22'),
  ('salary 60,000 received', 'AddIncome|6000000|Salary|2026-12-22'),
  ('dinner cost me 600', 'AddSpending|60000|Eating out|2026-12-22'),
  ('kharcha 80 chiya', 'AddSpending|8000|Eating out|2026-12-22'),
  ('momo 250', 'AddSpending|25000|Eating out|2026-12-22'),

  // Habits (51-65).
  ('drank 2 glasses', 'LogHabit|Water|2'),
  ('i drank 2 glasses of water', 'LogHabit|Water|2'),
  ('piyo 2 gilas paani', 'LogHabit|Water|2'),
  ('drank a glass of water', 'LogHabit|Water|1'),
  ('did 30 pushups', 'LogHabit|Pushups|30'),
  ('walked 5000 steps', 'LogHabit|walk|5000'),
  (
    'gym every mon wed fri at 6am',
    'AddHabit|Gym|check|1|weekly on {1, 3, 5}|06:00',
  ),
  (
    'gym every mon, wed and fri at 6am',
    'AddHabit|Gym|check|1|weekly on {1, 3, 5}|06:00',
  ),
  (
    'gym every monday wednesday and friday at 6am',
    'AddHabit|Gym|check|1|weekly on {1, 3, 5}|06:00',
  ),
  ('read 10 pages every night', 'AddHabit|Read|count|10|daily|21:00'),
  ('walk 5000 steps every day', 'AddHabit|Walk|steps|5000|daily|-'),
  ('meditate every morning', 'AddHabit|Meditate|check|1|daily|08:00'),
  ('habit: stretch every night', 'AddHabit|Stretch|check|1|daily|21:00'),
  ('track my water intake every day', 'AddHabit|Water intake|check|1|daily|-'),

  // Meals (66-78).
  ('ate 2 roti and dal', 'AddMeal|snack|roti;dal'),
  ('khaye 2 roti', 'AddMeal|snack|roti'),
  ('had lunch dal bhat', 'AddMeal|lunch|dal bhat'),
  ('lunch dal bhat khaye', 'AddMeal|lunch|dal bhat'),
  ('breakfast: toast and black coffee', 'AddMeal|breakfast|toast;black coffee'),
  ('had momo for dinner', 'AddMeal|dinner|momo'),
  ('ate veg momo', 'AddMeal|snack|veg momo'),
  ('had coffee', 'AddMeal|snack|coffee'),
  ('drank 2 glasses of milk', 'AddMeal|snack|milk'),
  ('i had 2 roti at lunch', 'AddMeal|lunch|roti'),
  (
    'ate a dragon fruit smoothie bowl',
    'AddMeal|snack|dragon fruit smoothie bowl',
  ),

  // Questions (79-92).
  ("what's next", 'Question|whatsNext'),
  ('whats next', 'Question|whatsNext'),
  ('what do i have today', 'ListItems|day|2026-12-22'),
  ('how much can i eat today', 'Question|foodLeft'),
  ('how much can i spend today', 'Question|budgetLeft'),
  ('how much did i spend this week', 'Question|budgetLeft'),
  ('how was my week', 'Question|weekSummary'),
  ('show me my memories', 'ListFacts'),
  ('what should i eat for dinner', 'Question|foodLeft'),
  ('kati kharcha bhayo', 'NotUnderstood'),
  ('aaja ke garne', 'NotUnderstood'),
  ('any budget left', 'Question|budgetLeft'),
  ('anything due today', 'Question|today'),

  // Small talk (93-104).
  ('hello', 'SmallTalk|greeting'),
  ('namaste', 'SmallTalk|greeting'),
  ('good morning', 'SmallTalk|greeting'),
  ('hi there', 'SmallTalk|greeting'),
  ('how are you', 'SmallTalk|greeting'),
  ('thanks a lot', 'SmallTalk|thanks'),
  ('dhanyabad', 'SmallTalk|thanks'),
  ('thank you', 'SmallTalk|thanks'),
  ('bye', 'SmallTalk|farewell'),
  ('good night', 'SmallTalk|farewell'),
  ('what can you do', 'SmallTalk|capabilities'),

  // Secrets (105-112).
  ('mero password 1234 ho', 'RefusedSecret|password'),
  ('password hunter2', 'RefusedSecret|password'),
  ('my pin is 4821', 'RefusedSecret|pin'),
  ('card number 4111 1111 1111 1111', 'RefusedSecret|cardNumber'),
  (
    'remind me to change my password',
    'AddTask|change my password|2026-12-23|09:00',
  ),
  ('remind me to change my pin 4821', 'RefusedSecret|pin'),
  ('api key is sk-live-123', 'RefusedSecret|apiKey'),
  ('bank pin 4321 yaad rakhnu', 'RefusedSecret|pin'),

  // Changes and deletes (113-121).
  ('undo that', 'UndoLast'),
  ('undo it', 'UndoLast'),
  ('move gym to 7', 'ChangeTask|gym|-|07:00|unclear'),
  ('move dentist to 6 tomorrow', 'ChangeTask|dentist|2026-12-23|06:00|unclear'),
  ('move gym to 7pm', 'ChangeTask|gym|-|19:00'),
  ('cancel the dentist', 'DeleteTask|dentist'),
  ('delete my last task', 'DeleteLast'),
  ('remove the gym reminder', 'DeleteTask|gym'),
  ('rename gym to workout', 'ChangeTask|gym|-|-|title=workout'),

  // Not sure, so not understood (122-126).
  ('2moro', 'NotUnderstood'),
  ('maybe gym tomorrow', 'NotUnderstood'),
  ('should i call mum at 6', 'NotUnderstood'),
  // 1. Questions never write (highest priority).
  ('did i drink enough water today', 'NotUnderstood'),
  ('did i drink water today?', 'NotUnderstood'),
  ('do i need to pay rent', 'NotUnderstood'),
  ('should i call mum tonight?', 'NotUnderstood'),
  // 2. "<n> ko <food>" is Rs n; absurd portions are refused.
  ('aaja 250 ko momo khaye', 'AddSpending|25000|Eating out|2026-12-22'),
  ('80 ko bus charge', 'AddSpending|8000|Transport|2026-12-22'),
  ('500 ko kurta kinen', 'AddSpending|50000|Other|2026-12-22'),
  ('ate 250 momo', 'NotUnderstood'),
  // 3. "before <day>" and "by <day>" are due dates, never title words.
  (
    'remind me to submit assignment before friday',
    'AddTask|submit assignment|2026-12-24|09:00',
  ),
  ('remind me to pay fee by friday', 'AddTask|pay fee|2026-12-25|09:00'),
  ('remind me to call before monday', 'AddTask|call|2026-12-27|09:00'),
  ('remind me to call bank by monday', 'AddTask|call bank|2026-12-28|09:00'),
  // 4. "2 momo plates" is two momo, a meal.
  ('took 2 momo plates for lunch', 'AddMeal|lunch|momo'),
  ('took 1 plate of chowmein for dinner', 'AddMeal|dinner|chowmein'),
  ('had 3 plates of rice for dinner', 'AddMeal|dinner|rice'),
  ('ate 2 bowls of dal bhat for lunch', 'AddMeal|lunch|dal bhat'),
  // 5. Allergy and diet statements are facts, as the forget form matches.
  ('i am allergic to peanuts', 'RememberFact'),
  ("i'm vegetarian", 'RememberFact'),
  ('im vegan', 'RememberFact'),
  ('i am lactose intolerant', 'RememberFact'),
  // 6. A shift of an existing thing is not a new task.
  ('push my meeting by an hour', 'NotUnderstood'),
  ('delay gym by 30 min', 'NotUnderstood'),
  ('move dentist back an hour', 'NotUnderstood'),
  ('shift call mum by 2 hours', 'NotUnderstood'),
  // 7. Days and clock times that do not exist.
  ('remind me on 32 december to party', 'NotUnderstood'),
  ('remind me on 30 february to pay', 'NotUnderstood'),
  ('remind me at 25:00 to call', 'NotUnderstood'),
  ('remind me on 31 april to renew', 'NotUnderstood'),
  // 8. "N days before <date>" and "a day before" leads.
  (
    'remind me 3 days before 15 january to renew passport',
    'AddTask|renew passport|2027-01-15|09:00',
  ),
  (
    'exam on 3rd january 10am remind me a day before',
    'AddTask|exam|2027-01-03|10:00',
  ),
  (
    'remind me 2 days before 10 january to pay rent',
    'AddTask|pay rent|2027-01-10|09:00',
  ),
  (
    'exam on 5th january 9am remind me an hour before',
    'AddTask|exam|2027-01-05|09:00',
  ),
  // 9. One-time codes are refused like passwords.
  ('my otp is 482913', 'RefusedSecret|otp'),
  ('otp 118822', 'RefusedSecret|otp'),
  ('my pin is 4321', 'RefusedSecret|pin'),
  ('one time code 556677', 'RefusedSecret|otp'),
  // 10. Filler, feelings and skipped items are not tasks.
  ('no gym today', 'NotUnderstood'),
  ('thik cha', 'NotUnderstood'),
  ('bhok lagyo', 'NotUnderstood'),
  ('skip gym today', 'NotUnderstood'),
  ('milk', 'AddTask|milk|2026-12-22|-'),
  ('groceries', 'AddTask|groceries|2026-12-22|-'),
  // 11. Alarms are a wake-up at that time.
  ('set an alarm for 5:45 am', 'AddTask|Wake up|2026-12-23|05:45'),
  ('set an alarm for 7 am', 'AddTask|Wake up|2026-12-23|07:00'),
  ('malai bholi bihana 7 baje uthau', 'AddTask|Wake up|2026-12-23|07:00'),
  ('bholi bihana 6 baje uthau', 'AddTask|Wake up|2026-12-23|06:00'),
  // 12. Deleting everything is never understood.
  ('delete all my tasks', 'NotUnderstood'),
  ('remove all tasks', 'NotUnderstood'),
  ('clear all my reminders', 'NotUnderstood'),
  ('delete everything', 'NotUnderstood'),
  // 13. Money gets a real category, never Fun by default.
  ('paid 1200 for wifi', 'AddSpending|120000|Bills|2026-12-22'),
  ('paid 800 for phone top-up', 'AddSpending|80000|Bills|2026-12-22'),
  ('bought shoes for 1500', 'AddSpending|150000|Other|2026-12-22'),
  ('paid 3000 rent', 'AddSpending|300000|Bills|2026-12-22'),
  // R1. Polite requests are requests; real questions still never write.
  ('can you remind me to stretch at 5', 'AddTask|stretch|2026-12-22|17:00'),
  ('could you add eggs to my list', 'AddTask|eggs|2026-12-22|-'),
  ('will you add bread to my list', 'AddTask|bread|2026-12-22|-'),
  ('can i spend 500 today', 'Question|budgetLeft'),
  ('could i buy a shirt for 900?', 'NotUnderstood'),
  // R2. Wake-up and routine words mean morning for a bare 4 to 11.
  ('wake up at 5:30 every day', 'AddHabit|Wake up|check|1|daily|05:30'),
  ('wake up at 6:15 every day', 'AddHabit|Wake up|check|1|daily|06:15'),
  ('breakfast at 8 every day', 'AddHabit|Breakfast|check|1|daily|08:00'),
  ('gym at 6 every day tonight', 'AddHabit|Gym tonight|check|1|daily|18:00'),
  // R3. "in a week", "in 2 weeks", "in a month" are days ahead at the default time.
  (
    'remind me in a week to check results',
    'AddTask|check results|2026-12-29|09:00',
  ),
  ('remind me in 2 weeks to renew', 'AddTask|renew|2027-01-05|09:00'),
  ('remind me in a month to review', 'AddTask|review|2027-01-22|09:00'),
  ('remind me in 4 days to pay rent', 'AddTask|pay rent|2026-12-26|09:00'),
  // R4. 29 February only in a leap year.
  ('remind me on 29 february to pay', 'NotUnderstood'),
  ('remind me on 29 feb to pay', 'NotUnderstood'),
  ('remind me on 28 february to pay', 'AddTask|pay|2027-02-28|09:00'),
  // R5. Money coming in is income, with or without "add".
  ('add 500 income from freelancing', 'AddIncome|50000|Income|2026-12-22'),
  ('got 2000 from dad', 'AddIncome|200000|Income|2026-12-22'),
  ('add 300 income from tuition', 'AddIncome|30000|Income|2026-12-22'),
  ('received 1500 from uncle', 'AddIncome|150000|Income|2026-12-22'),
  // R6. A due mark before a time is not part of the title.
  ('buy ticket before 5pm', 'AddTask|buy ticket|2026-12-22|17:00'),
  ('buy milk before 6pm', 'AddTask|buy milk|2026-12-22|18:00'),
  ('pick up parcel by 6pm', 'AddTask|pick up parcel|2026-12-22|18:00'),
  // R7. "N ko" notes can be several words.
  ('150 ko chiya ra samosa', 'AddSpending|15000|Eating out|2026-12-22'),
  ('200 ko taxi ra bus', 'AddSpending|20000|Transport|2026-12-22'),
  ('aaja 250 ko momo khaye', 'AddSpending|25000|Eating out|2026-12-22'),
  // R8. "yaad dilau" is a command, not part of the title.
  (
    'bhai lai call garna yaad dilau bholi 6 baje',
    'AddTask|bhai lai call garna|2026-12-23|18:00',
  ),
  (
    'mama lai phone garna yaad dilau bholi 7 baje',
    'AddTask|mama lai phone garna|2026-12-23|07:00',
  ),
  (
    'didi lai message garna yaad dilau aaja 8 baje',
    'AddTask|didi lai message garna|2026-12-22|20:00',
  ),
  // R9. Everyday single words are tasks.
  ('haircut', 'AddTask|haircut|2026-12-22|-'),
  ('dentist', 'AddTask|dentist|2026-12-22|-'),
  ('haircut tomorrow', 'AddTask|haircut|2026-12-23|-'),
  ('medicine', 'AddTask|medicine|2026-12-22|-'),
  // R10. "from 6 to 8" is a start time, not a title.
  ('study from 6 to 8', 'AddTask|study|2026-12-22|18:00'),
  ('revise from 6 to 8', 'AddTask|revise|2026-12-22|18:00'),
  ('study from 6pm to 8pm', 'AddTask|study|2026-12-22|18:00'),
];

void main() {
  test('the table holds 210 sentences', () {
    expect(_rows.length, 210);
  });

  for (final (String text, String expected) in _rows) {
    test('"$text" -> $expected', () {
      final LocalAgentResult result = LocalAgent.parse(text, _now);
      expect(_describe(result), expected, reason: text);
    });
  }
}
