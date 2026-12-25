/// The playful greetings on Today and the turn-taking memory behind them.
///
/// Edit the lines in the const lists below. `{n}` is the person's name from
/// Settings; without a name the phrase around it is dropped. The first line of
/// each part of the day is the plain one used while loading and when Playful
/// greetings is off.
library;

import 'dart:convert';
import 'dart:math';

import '../../data/data.dart';

/// Morning, from 5 am.
const List<String> greetMorning = <String>[
  'Morning, {n}',
  "Look who's up",
  'Rise and sort of shine',
  'Coffee first, {n}?',
  'New day, same us',
  'Up before your alarm?',
  "Oh, it's you. Yay!",
  "Let's do this, {n}",
  'Plot twist: morning',
  'Stretch first, {n}',
  'Blink twice if awake',
  'Hi, sleepyhead',
  "Sun's up, so are we",
  'Fresh day, {n}',
  'The bed let you go?',
  'Eyes open. Bold move.',
  'Loading {n}... 12%',
  'Toast is a good start',
  'The pillow sends love',
  'Birds started without us',
  'Snooze lost. You won.',
  'You look awake-ish',
  'Brain still buffering?',
  'Main character time, {n}',
];

/// Afternoon, from 12 pm.
const List<String> greetAfternoon = <String>[
  'Hey, {n}',
  "Oh good, you're back",
  'Halfway there, {n}',
  'Post-lunch slump?',
  "How's it going, {n}?",
  'Still winning?',
  'What did I miss?',
  'There you are, {n}',
  'Psst. Hi, {n}',
  'Fancy seeing you here',
  'I was just tidying',
  'The plot thickens, {n}',
  'Miss me?',
  "Ta-da, it's me",
  'Tea break, {n}?',
  'Lunch was real, right?',
  'Still pretending to work?',
  "Snack o'clock, {n}?",
  "Blink. It's afternoon.",
  'The day has a plot now',
  'Act two, {n}',
  'Caffeine wearing off?',
  'Oh, hello again',
  'Water first, {n}',
];

/// Evening, from 5 pm.
const List<String> greetEvening = <String>[
  'Evening, {n}',
  'Home stretch, {n}',
  "Nearly sofa o'clock",
  'You made it, {n}',
  'Look at you go',
  'Dinner sorted?',
  'Shoes off, {n}',
  'Slow mode: on',
  'What a day, {n}',
  'Roll the credits',
  "Blanket o'clock",
  'Soft landing, {n}',
  'Feet up, {n}?',
  'The sofa misses you',
  'Day: survived',
  'Pyjamas are calling',
  "That's a wrap, {n}",
  'Couch reservation for {n}',
  'Snacks have clocked in',
  'Officially off duty?',
  'The kettle is ready',
  'Sunset did its thing',
  'You vs today: you won',
  'Socks optional, {n}',
];

/// Late, from 10 pm to 5 am.
const List<String> greetNight = <String>[
  'Still up, {n}?',
  'The owls say hi',
  'Psst, bed exists',
  'Tomorrow can wait',
  'Just us, then',
  'Night shift, {n}?',
  "Shh, I'm whispering",
  'Moon says hi, {n}',
  'Hello, night owl',
  'One more scroll?',
  'Even wifi is yawning',
  'Pillow is on hold, {n}',
  'Sleep called. Twice.',
  'Past your bedtime, {n}?',
  'The fridge heard you',
  'Stars are on shift',
  'Dreams are loading',
  'Plotting something, {n}?',
];

/// Every item on Today is ticked and nothing is late or unpaid.
const List<String> greetDone = <String>[
  'All done. Show-off.',
  'Nothing left. Suspicious.',
  'Gold star, {n}',
  'List: defeated',
  'Mic drop, {n}',
  'Now we dance',
  'Tick, tick, boom',
  'Who are you, {n}?',
  'Zero left. Iconic.',
  'The list wants a rematch',
  'Smug is allowed, {n}',
  'Bow. Curtain. Snack.',
  'List went very quiet',
];

/// Today has nothing on it and nothing is late or unpaid.
const List<String> greetEmpty = <String>[
  'Blissfully empty',
  'Plans? What plans?',
  'All yours, {n}',
  'So much nothing',
  'A blank page, {n}',
  'Nothing. Glorious.',
  'Even I have no notes',
  'Free as a bird, {n}',
  'Plot missing, enjoy',
  'Your list is on holiday',
  'Nap-shaped day, {n}?',
];

/// These join the part-of-day pool from 5 am on the day itself.
const List<String> greetMonday = <String>[
  'Monday. We meet again.',
  'Monday, but make it fun',
  'Be nice, Monday',
  'Monday found us, {n}',
  'Monday? In this economy?',
  'New week, who dis?',
];
const List<String> greetFriday = <String>[
  'Friday! Finally.',
  'Almost weekend, {n}',
  'Friday feeling, {n}?',
  "Friday o'clock, {n}",
  'Smells like weekend',
  'Friday looks good on you',
];
const List<String> greetWeekend = <String>[
  'No alarms, right?',
  'Weekend mode, {n}',
  'Pyjamas count, {n}',
  "Today's plan: vibes",
  'Zero emails, {n}',
  'Weekday? Never met her',
  'Do less, {n}',
  'Brunch counts as a plan',
];

/// The four parts of the day, by the phone's local clock.
enum DayPart { morning, afternoon, evening, late }

/// The pools greetings are picked from.
enum GreetingPool { morning, afternoon, evening, late, done, empty }

DayPart partOfDay(DateTime now) {
  final int minutes = now.hour * 60 + now.minute;
  if (minutes < 5 * 60 || minutes >= 22 * 60) return DayPart.late;
  if (minutes < 12 * 60) return DayPart.morning;
  if (minutes < 17 * 60) return DayPart.afternoon;
  return DayPart.evening;
}

const List<String> _noLines = <String>[];

/// The lines for the part of the day alone, without the weekday extras.
List<String> partLines(DayPart part) => switch (part) {
  DayPart.morning => greetMorning,
  DayPart.afternoon => greetAfternoon,
  DayPart.evening => greetEvening,
  DayPart.late => greetNight,
};

/// The Monday, Friday or weekend lines that join the part-of-day pool.
/// Between midnight and 5 am the late part still belongs to the day before.
List<String> weekdayLines(DateTime now) {
  if (now.hour < 5) return _noLines;
  return switch (now.weekday) {
    DateTime.monday => greetMonday,
    DateTime.friday => greetFriday,
    DateTime.saturday || DateTime.sunday => greetWeekend,
    _ => _noLines,
  };
}

/// Which pool Today should draw from.
GreetingPool greetingPoolFor({
  required DateTime now,
  required int itemCount,
  required int doneCount,
  required bool pendingLateOrBill,
}) {
  if (!pendingLateOrBill) {
    if (itemCount == 0) return GreetingPool.empty;
    if (doneCount == itemCount) return GreetingPool.done;
  }
  return switch (partOfDay(now)) {
    DayPart.morning => GreetingPool.morning,
    DayPart.afternoon => GreetingPool.afternoon,
    DayPart.evening => GreetingPool.evening,
    DayPart.late => GreetingPool.late,
  };
}

/// The candidate lines for [pool] at [now]. On Mondays, Fridays and at
/// weekends the day's own lines join the part-of-day pool.
List<String> greetingLines(GreetingPool pool, DateTime now) {
  return switch (pool) {
    GreetingPool.morning => <String>[...greetMorning, ...weekdayLines(now)],
    GreetingPool.afternoon => <String>[...greetAfternoon, ...weekdayLines(now)],
    GreetingPool.evening => <String>[...greetEvening, ...weekdayLines(now)],
    GreetingPool.late => <String>[...greetNight, ...weekdayLines(now)],
    GreetingPool.done => greetDone,
    GreetingPool.empty => greetEmpty,
  };
}

/// The storage key for [pool].
String greetingPoolKey(GreetingPool pool) => switch (pool) {
  GreetingPool.morning => 'morning',
  GreetingPool.afternoon => 'afternoon',
  GreetingPool.evening => 'evening',
  GreetingPool.late => 'night',
  GreetingPool.done => 'done',
  GreetingPool.empty => 'empty',
};

/// The plain line shown while data loads and when Playful greetings is off.
String plainGreeting(DateTime now, String name) =>
    greetWith(partLines(partOfDay(now)).first, name);

final RegExp _namePhrase = RegExp(r',? \{n\}');

/// Fill in [name], or drop the name phrase when there is no name (or only
/// spaces), leaving a capitalised line with no stray punctuation.
String greetWith(String line, String name) {
  final String who = name.trim();
  if (who.isEmpty) {
    final String stripped = line.replaceAll(_namePhrase, '');
    if (stripped.isEmpty) return '';
    return stripped[0].toUpperCase() + stripped.substring(1);
  }
  return line.replaceAll('{n}', who);
}

/// The design's script size: 580 divided by the character count, whole
/// numbers from 24 to 38.
int greetingFontSize(String text) {
  if (text.isEmpty) return 38;
  return (580 / text.length).floor().clamp(24, 38);
}

/// One pool's shuffled order and the position of the line it is showing.
class GreetingPoolState {
  const GreetingPoolState({required this.order, required this.at, this.last});

  final List<int> order;
  final int at;
  final String? last;

  Map<String, Object?> toJson() => <String, Object?>{
    'order': order,
    'at': at,
    if (last != null) 'last': last,
  };
}

/// The turn-taking memory: the pool last shown and one shuffle bag per pool.
/// A broken stored value counts as empty.
class GreetingState {
  const GreetingState({
    this.activePool,
    this.pools = const <String, GreetingPoolState>{},
  });

  static const GreetingState empty = GreetingState();

  final String? activePool;
  final Map<String, GreetingPoolState> pools;

  static GreetingState decode(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return empty;
      final Map<Object?, Object?> map = decoded;
      final Object? active = map['active'];
      if (active != null && active is! String) return empty;
      final Object? rawPools = map['pools'];
      if (rawPools != null && rawPools is! Map) return empty;
      final Map<String, GreetingPoolState> pools =
          <String, GreetingPoolState>{};
      if (rawPools is Map) {
        for (final MapEntry<Object?, Object?> entry in rawPools.entries) {
          final Object? key = entry.key;
          final Object? value = entry.value;
          if (key is! String || value is! Map) return empty;
          final Object? rawOrder = value['order'];
          final Object? rawAt = value['at'];
          if (rawOrder is! List || rawAt is! int) return empty;
          final List<int> order = <int>[];
          for (final Object? item in rawOrder) {
            if (item is! int) return empty;
            order.add(item);
          }
          // A decode only checks what it can see on its own; whether the
          // indices fit a pool is checked when the pool is picked.
          if (order.isEmpty ||
              rawAt < 0 ||
              order.toSet().length != order.length) {
            return empty;
          }
          for (final int i in order) {
            if (i < 0) return empty;
          }
          final Object? last = value['last'];
          if (last != null && last is! String) return empty;
          pools[key] = GreetingPoolState(
            order: order,
            at: rawAt,
            last: last as String?,
          );
        }
      }
      return GreetingState(activePool: active as String?, pools: pools);
    } catch (_) {
      return empty;
    }
  }

  String encode() => jsonEncode(<String, Object?>{
    if (activePool != null) 'active': activePool,
    'pools': <String, Object?>{
      for (final MapEntry<String, GreetingPoolState> e in pools.entries)
        e.key: e.value.toJson(),
    },
  });
}

/// A chosen template line and the state after showing it.
class GreetingChoice {
  const GreetingChoice({required this.template, required this.state});

  final String template;
  final GreetingState state;
}

bool _validPool(GreetingPoolState state, int count) {
  if (count == 0 || state.order.length != count) return false;
  if (state.at < 0 || state.at >= count) return false;
  final List<bool> seen = List<bool>.filled(count, false);
  for (final int i in state.order) {
    if (i < 0 || i >= count || seen[i]) return false;
    seen[i] = true;
  }
  return true;
}

GreetingPoolState _restartPool(
  List<String> lines,
  String? previous,
  Random random,
) {
  final int count = lines.length;
  final List<int> order = List<int>.generate(count, (int i) => i)
    ..shuffle(random);
  if (count > 1 && previous != null) {
    final int avoid = lines.indexOf(previous);
    if (avoid >= 0 && order.first == avoid) {
      final int swap = 1 + random.nextInt(count - 1);
      final int first = order.first;
      order[0] = order[swap];
      order[swap] = first;
    }
  }
  final int at = order.first;
  return GreetingPoolState(order: order, at: 0, last: lines[at]);
}

/// Picks the line to show for [pool].
///
/// Re-entering a pool or tapping [advance] moves to the next unused line in
/// its shuffled order; once every line has been used the pool starts over and
/// never begins with the line just shown. While the pool stays active the
/// same line is kept, including after the app restarts.
GreetingChoice pickGreeting({
  required GreetingState memory,
  required GreetingPool pool,
  required DateTime now,
  required Random random,
  bool advance = false,
}) {
  final String key = greetingPoolKey(pool);
  final List<String> lines = greetingLines(pool, now);
  final GreetingPoolState? saved = memory.pools[key];
  final bool valid = saved != null && _validPool(saved, lines.length);
  final bool entering = memory.activePool != key;
  final bool move = advance || entering || !valid;
  final GreetingPoolState next;
  if (valid && !move) {
    next = saved;
  } else if (valid) {
    final int following = saved.at + 1;
    if (following < saved.order.length) {
      next = GreetingPoolState(
        order: saved.order,
        at: following,
        last: lines[saved.order[following]],
      );
    } else {
      next = _restartPool(lines, saved.last, random);
    }
  } else {
    next = _restartPool(lines, saved?.last, random);
  }
  final GreetingState state = GreetingState(
    activePool: key,
    pools: <String, GreetingPoolState>{...memory.pools, key: next},
  );
  return GreetingChoice(
    template: next.last ?? lines[next.order[next.at]],
    state: state,
  );
}

/// What Today should show and the memory to store after showing it.
class GreetingResolution {
  const GreetingResolution({
    required this.text,
    required this.state,
    required this.playful,
    required this.interactive,
  });

  /// Ready to display, with the name filled in.
  final String text;

  /// The memory to store; null while loading or when Playful greetings is off.
  final GreetingState? state;

  /// Whether the playful greeting is on.
  final bool playful;

  /// Whether tapping moves to the next greeting.
  final bool interactive;
}

/// The one call the Today header makes. While data loads or Playful greetings
/// is off it shows the plain first line and returns no memory to store.
GreetingResolution resolveGreeting({
  required DateTime now,
  required String name,
  required bool playful,
  required bool loading,
  required int itemCount,
  required int doneCount,
  required bool pendingLateOrBill,
  required GreetingState memory,
  required Random random,
  bool advance = false,
}) {
  if (!playful) {
    return GreetingResolution(
      text: plainGreeting(now, name),
      state: null,
      playful: false,
      interactive: false,
    );
  }
  if (loading) {
    return GreetingResolution(
      text: plainGreeting(now, name),
      state: null,
      playful: true,
      interactive: false,
    );
  }
  final GreetingPool pool = greetingPoolFor(
    now: now,
    itemCount: itemCount,
    doneCount: doneCount,
    pendingLateOrBill: pendingLateOrBill,
  );
  final GreetingChoice choice = pickGreeting(
    memory: memory,
    pool: pool,
    now: now,
    random: random,
    advance: advance,
  );
  return GreetingResolution(
    text: greetWith(choice.template, name),
    state: choice.state,
    playful: true,
    interactive: true,
  );
}

/// Stores the turn-taking memory with no change-log row: it is a hidden
/// phone-only setting, not a change the user made, so it stays out of History
/// and Undo.
Future<void> saveGreetingState(AuroraDatabase db, String encoded) => db
    .into(db.settings)
    .insertOnConflictUpdate(
      Setting(key: SettingKeys.greetingState, type: 'string', value: encoded),
    );
