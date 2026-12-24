/// The built-in reader for countdown timers.
///
/// A message is only read when the WHOLE of it is about a timer: every length
/// is first swapped for a mark, and what is left must fit one of a few
/// sentence shapes. Anything else ("remind me in 20 minutes", "the timer
/// broke 20 minutes ago") is left to the other parsers.
library;

import 'models.dart';
import 'text_utils.dart';

const Map<String, int> _ones = <String, int>{
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
};

const Map<String, int> _teens = <String, int>{
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
};

const Map<String, int> _tens = <String, int>{
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'ninety': 90,
};

final String _onesAlt = _ones.keys.join('|');
final String _tensAlt = _tens.keys.join('|');
final String _wordNumber =
    '(?:(?:$_tensAlt)(?:[ -](?:$_onesAlt))?|${_teens.keys.join('|')}|$_onesAlt|an?)';

const String _hour = r'(?:hours?|hrs?|ghanta)';
const String _minute = r'(?:minutes?|mins?|minit|minat)';
const String _second = r'(?:seconds?|secs?)';

/// One number with its unit: "20 min", "ten minutes", "1h". The one-letter
/// units need a digit in front, so "7 am" and "as" are never a length.
String _partOf(String unit, String letter) =>
    '(?:\\d+(?:\\.\\d+)?\\s*(?:$unit|$letter)(?![a-z])'
    '|\\b$_wordNumber\\s+$unit\\b)';

final String _hours = _partOf(_hour, 'h');
final String _minutes = _partOf(_minute, 'm');
final String _seconds = _partOf(_second, 's');
const String _join = r'\s*(?:,|and)?\s*';

/// Bigger units come first, so "5 min and 10 min" stays two lengths.
final String _parts =
    '(?:$_hours(?:$_join$_minutes)?(?:$_join$_seconds)?'
    '|$_minutes(?:$_join$_seconds)?|$_seconds)';

final RegExp _length = RegExp(
  '(?<![\\d.])(?:'
  // "half an hour", "quarter of an hour", "half a minute"
  '(?:\\ba\\s+)?\\b(?:half|quarter)(?:\\s+of)?(?:\\s+an?)?\\s+(?:$_hour|$_minute)\\b'
  // "two and a half hours"
  '|(?:\\d+|\\b$_wordNumber)\\s+and\\s+a\\s+half\\s+(?:$_hour|$_minute)\\b'
  // "1h30", "1h 30"
  '|\\d+\\s*h\\s*\\d{1,2}(?![\\d.]|\\s*[a-z])'
  // "1 hour 30 min", "an hour and a half"
  '|$_parts(?:\\s+and\\s+a\\s+half\\b)?'
  ')',
  caseSensitive: false,
);

final RegExp _partPieces = RegExp(
  '(\\d+(?:\\.\\d+)?|\\b$_wordNumber)\\s*($_hour|$_minute|$_second|[hms](?![a-z]))',
  caseSensitive: false,
);

double _number(String raw) {
  final double? digits = double.tryParse(raw);
  if (digits != null) return digits;
  var total = 0;
  for (final String word in raw.split(RegExp('[ -]'))) {
    total +=
        _ones[word] ??
        _teens[word] ??
        _tens[word] ??
        (word == 'a' || word == 'an' ? 1 : 0);
  }
  return total.toDouble();
}

int _unitSeconds(String unit) => switch (unit[0]) {
  'h' || 'g' => 3600,
  's' => 1,
  _ => 60,
};

Duration _lengthOf(String matched) {
  final String low = matched.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  Duration seconds(double s) => Duration(seconds: s.round());
  final RegExpMatch? bare = RegExp(r'^(\d+) ?h ?(\d{1,2})$').firstMatch(low);
  if (bare != null) {
    return Duration(
      hours: int.parse(bare.group(1)!),
      minutes: int.parse(bare.group(2)!),
    );
  }
  final RegExpMatch? part = RegExp(r'^(?:a )?(half|quarter)\b.*?(\w+)$')
      .firstMatch(low);
  if (part != null) {
    final int unit = _unitSeconds(part.group(2)!);
    return seconds(part.group(1) == 'half' ? unit / 2 : unit / 4);
  }
  final RegExpMatch? halfFirst = RegExp(r'^(.+?) and a half (\w+)$')
      .firstMatch(low);
  if (halfFirst != null) {
    return seconds(
      (_number(halfFirst.group(1)!) + 0.5) * _unitSeconds(halfFirst.group(2)!),
    );
  }
  var total = 0.0;
  var last = 0;
  for (final RegExpMatch m in _partPieces.allMatches(low)) {
    last = _unitSeconds(m.group(2)!);
    total += _number(m.group(1)!) * last;
  }
  if (low.endsWith('and a half')) total += last / 2;
  return seconds(total);
}

/// Stands for a length in the sentence shapes. Not a character people type.
const String _mark = '\u0001';

const String _article = r'(?:(?:a|an|the|my|another|new|one)\s+)*';
const String _timer = r'(?:timer|countdown)(?:\s+timer)?';
const String _start =
    r'(?:(?:set|start|begin|create|make|add|put|run|do|give|get|need|want|'
    r'i\s+(?:need|want)|let\s+us|lets)\s+(?:up\s+|on\s+)?(?:me\s+|us\s+)?)?';

/// A name of up to five words.
String _name(String group) => '(?<$group>\\S+(?:\\s+\\S+){0,4}?)';

RegExp _whole(String shape) => RegExp('^$shape\$', caseSensitive: false);

final List<RegExp> _startShapes = <RegExp>[
  // "20 min timer for microwave", "set a ten minute tea timer called green"
  _whole(
    '$_start$_article(?:for\\s+)?$_mark(?:\\s+${_name('b')})?\\s+$_timer'
    '(?:\\s+(?:for|called|named|to|on|of)\\s+${_name('c')})?',
  ),
  // "timer 5 min", "set a rice timer for 20 minutes", "timer 90 sec eggs"
  _whole(
    '$_start$_article(?:${_name('a')}\\s+)?$_timer\\s*[:,-]?\\s*'
    '(?:(?:for|to|of|at|with)\\s+)?$_mark'
    '(?:\\s*[:,-]?\\s*(?:(?:for|called|named|to|on)\\s+)?${_name('c')})?',
  ),
  // "timer for rice 20 min", "set a timer called tea for 5 minutes"
  _whole(
    '$_start$_article$_timer\\s+(?:for|called|named|to)\\s+${_name('c')}'
    '\\s*[:,-]?\\s*(?:(?:for|of|at)\\s+)?$_mark',
  ),
];

/// "set a timer", "start a rice timer", "set a timer called laundry".
final List<RegExp> _noLengthShapes = <RegExp>[
  _whole(
    '(?:set|start|begin|create|make|run)\\s+(?:up\\s+)?(?:me\\s+|us\\s+)?'
    '$_article(?:${_name('a')}\\s+)?$_timer'
    '(?:\\s+(?:for|called|named|to)\\s+${_name('c')})?',
  ),
  _whole('$_article$_timer(?:\\s+(?:called|named)\\s+${_name('c')})?'),
];

/// Words that make a "name" something else: a different request, a sentence
/// about a timer, or a day or clock time that a reminder should read.
final RegExp _notAName = RegExp(
  r'(?:^|\s)(?:remind|reminder|remember|forget|note|i|we|he|she|it|they|that|'
  r'is|was|are|were|broke|broken|ago|spent|spend|paid|pay|bought|buy|sell|'
  r'cost|log|logged|mark|delete|cancel|stop|pause|resume|reset|restart|'
  r'every|everyday|daily|weekly|today|tomorrow|tonight|yesterday|kal|bholi|'
  r'aja|habit|reminders?|tasks?|alarm|how|what|when|why|with|in|am|pm|timer|'
  r'timers|countdown)(?=$|[\s,.!?])|\bat\s+\d|\d\s*:\s*\d',
  caseSensitive: false,
);

/// Null when [raw] cannot be what a timer is for.
String? _cleanName(String? raw) {
  if (raw == null) return '';
  var name = raw.trim();
  if (name.contains(_mark) || _notAName.hasMatch(name)) return null;
  name = name
      .replaceFirst(
        RegExp(r'^(?:(?:for|to|the|my|a|an)\s+)+', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'^[\s,:;-]+|[\s,:;.!?-]+$'), '');
  if (RegExp(r'^[\d\s.]*$').hasMatch(name)) return name.isEmpty ? '' : null;
  if (name.length > 60) name = name.substring(0, 60).trim();
  return capitalizeFirst(name);
}

String? _group(RegExpMatch m, String name) =>
    m.groupNames.contains(name) ? m.namedGroup(name) : null;

/// The name out of the first of [names] that was said. Null refuses.
String? _nameFrom(RegExpMatch m) {
  final List<String> found = <String>[];
  for (final String group in const <String>['c', 'a', 'b']) {
    final String? name = _cleanName(_group(m, group));
    if (name == null) return null;
    if (name.isNotEmpty) found.add(name);
  }
  return found.isEmpty ? '' : found.first;
}

String _clean(String text) {
  var rest = text
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\s.!?]+$'), '');
  final RegExp lead = RegExp(
    r'^(?:(?:please|pls|plz|hey|hi|hello|ok|okay|aurora|so|um)\b[,\s!]*|'
    r'(?:can|could|will|would)\s+(?:you|u)\s+)+',
    caseSensitive: false,
  );
  final RegExp tail = RegExp(
    r'[,\s]+(?:please|pls|plz|now|right now|for me|thanks|thank you|'
    r'laga(?:u|unu|ideu|idinu)?|rakha(?:nu)?|set gara?(?:nu)?|hai|hola)$',
    caseSensitive: false,
  );
  rest = rest.replaceFirst(lead, '');
  while (tail.hasMatch(rest)) {
    rest = rest.replaceFirst(tail, '');
  }
  // "5 more minutes" is "5 minutes"; "20 min ko timer" is "20 min timer".
  return rest
      .replaceAllMapped(
        RegExp('(\\d+|$_wordNumber) more (?=$_hour|$_minute|$_second)'),
        (Match m) => '${m[1]} ',
      )
      .replaceAll(RegExp(r'\s+ko\s+(?=timer)', caseSensitive: false), ' ')
      .trim();
}

/// [text] with every length swapped for [_mark], and the lengths in order.
({String shape, List<Duration> lengths}) _marked(String text) {
  final List<Duration> lengths = <Duration>[];
  final String shape = text
      .replaceAllMapped(_length, (Match m) {
        lengths.add(_lengthOf(m[0]!));
        return ' $_mark ';
      })
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('$_mark -', _mark)
      .trim();
  return (shape: shape, lengths: lengths);
}

/// A message that is only a length, for the answer to "How long should the
/// timer be?". A bare number means minutes.
Duration? parseTimerLength(String text) {
  final String rest = _clean(text);
  if (RegExp(r'^\d{1,4}$').hasMatch(rest)) {
    final int minutes = int.parse(rest);
    return minutes < 1 ? null : Duration(minutes: minutes);
  }
  final ({String shape, List<Duration> lengths}) read = _marked(rest);
  if (read.lengths.length != 1 || read.lengths.single.inSeconds < 1) {
    return null;
  }
  final RegExp only = _whole('(?:(?:for|about|make it)\\s+)*$_mark');
  return only.hasMatch(read.shape) ? read.lengths.single : null;
}

/// Reads a message that is wholly about a timer, or null when it is not.
/// [timerNames] are the timers going now ('' for one without a name): only
/// then can "how long is left on the microwave" be about a timer.
LocalAgentResult? parseTimer(
  String text, {
  List<String> timerNames = const <String>[],
}) {
  final String rest = _clean(text);
  if (rest.isEmpty) return null;
  final LocalAgentResult? question = _question(rest, timerNames);
  if (question != null) return question;
  if (!RegExp(
    r'\b(?:timers?|countdowns?)\b',
    caseSensitive: false,
  ).hasMatch(rest)) {
    return null;
  }
  final ({String shape, List<Duration> lengths}) read = _marked(rest);
  return _change(read.shape, read.lengths) ??
      _several(read.shape, read.lengths) ??
      _one(read.shape, read.lengths) ??
      _withoutLength(read.shape, read.lengths);
}

StartTimer? _one(String shape, List<Duration> lengths) {
  if (lengths.length != 1) return null;
  for (final RegExp start in _startShapes) {
    final RegExpMatch? m = start.firstMatch(shape);
    if (m == null) continue;
    final String? name = _nameFrom(m);
    if (name != null) return StartTimer(length: lengths.single, name: name);
  }
  return null;
}

/// "a 20 min timer and a 5 min timer", "2 timers: 5 min eggs and 10 min rice".
Several? _several(String shape, List<Duration> lengths) {
  if (lengths.length < 2) return null;
  final String body = shape.replaceFirst(
    RegExp(
      '^$_start(?:(?:\\d+|$_wordNumber|some|the|my)\\s+)?'
      r'timers\s*[:,-]?\s*(?:for\s+)?',
      caseSensitive: false,
    ),
    '',
  );
  final List<String> parts = body
      .split(RegExp(r'\s*(?:,\s*and\b|,|;|\band\b|\bthen\b)\s*'))
      .where((String part) => part.isNotEmpty)
      .toList();
  if (parts.length != lengths.length) return null;
  final List<LocalAgentResult> found = <LocalAgentResult>[];
  for (var i = 0; i < parts.length; i++) {
    final bool named = RegExp(r'\b(?:timer|countdown)\b').hasMatch(parts[i]);
    final StartTimer? one =
        _one(named ? parts[i] : 'timer ${parts[i]}', <Duration>[lengths[i]]) ??
        // "eggs 5 min"
        _one(
          '${parts[i].replaceFirst(_mark, '').trim()} timer $_mark',
          <Duration>[lengths[i]],
        );
    if (one == null) return null;
    found.add(one);
  }
  return Several(results: List<LocalAgentResult>.unmodifiable(found));
}

StartTimer? _withoutLength(String shape, List<Duration> lengths) {
  if (lengths.isNotEmpty) return null;
  // "timer 20", "set a timer for 20": a bare number means minutes.
  final RegExpMatch? bare = _whole(
    '$_start$_article$_timer\\s+(?:for\\s+|of\\s+)?(\\d{1,4})',
  ).firstMatch(shape);
  if (bare != null) {
    return StartTimer(length: Duration(minutes: int.parse(bare.group(1)!)));
  }
  for (final RegExp start in _noLengthShapes) {
    final RegExpMatch? m = start.firstMatch(shape);
    if (m == null) continue;
    final String? name = _nameFrom(m);
    if (name != null) return StartTimer(length: Duration.zero, name: name);
  }
  return null;
}

const String _which = r'(?:(?:the|my|this|that|all|of|a)\s+)*';

LocalAgentResult? _change(String shape, List<Duration> lengths) {
  ChangeTimer? named(TimerChangeKind kind, RegExpMatch m, Duration amount) {
    final String? name = _cleanName(_group(m, 'a'));
    if (name == null) return null;
    return ChangeTimer(
      kind: kind,
      name: name.isEmpty ? null : name,
      all: RegExp(r'\b(?:all|every)\b.*\btimers?\b|\btimers\b')
          .hasMatch(shape.toLowerCase()),
      amount: amount,
    );
  }

  if (lengths.isEmpty) {
    const Map<TimerChangeKind, String> verbs = <TimerChangeKind, String>{
      TimerChangeKind.cancel:
          'cancel|stop|clear|remove|end|kill|delete|turn off|dismiss',
      TimerChangeKind.pause: 'pause|hold',
      TimerChangeKind.resume: 'resume|unpause|continue',
    };
    for (final MapEntry<TimerChangeKind, String> verb in verbs.entries) {
      final RegExpMatch? m = _whole(
        '(?:${verb.value})\\s+$_which(?:${_name('a')}\\s+)?(?:timers?|countdowns?)',
      ).firstMatch(shape);
      if (m != null) return named(verb.key, m, Duration.zero);
    }
    if (_whole('(?:reset|restart)\\s+.*(?:timers?|countdowns?)')
        .hasMatch(shape)) {
      return const NotUnderstood(
        suggestion:
            'I can pause, resume, cancel or add time to a timer. To start it '
            'again, say "20 min timer".',
        asks: true,
      );
    }
    return null;
  }
  if (lengths.length != 1 || lengths.single.inSeconds < 1) return null;
  final RegExpMatch? add =
      _whole(
        '(?:add|put|give)\\s+(?:me\\s+|it\\s+)?(?:another\\s+)?$_mark'
        '\\s+(?:more\\s+)?(?:to|on|onto)\\s+$_which(?:${_name('a')}\\s+)?$_timer',
      ).firstMatch(shape) ??
      _whole(
        '(?:extend|increase)\\s+$_which(?:${_name('a')}\\s+)?$_timer\\s+'
        '(?:by|for)\\s+$_mark',
      ).firstMatch(shape);
  return add == null
      ? null
      : named(TimerChangeKind.addTime, add, lengths.single);
}

final RegExp _howLong = _whole(
  r'(?:how\s+long|(?:how\s+)?much\s+time|time)\s+'
  r"(?:(?:is|does|do|'?s)\s+)?(?:there\s+)?"
  '(?:left|remaining|to go)(?:\\s+(?:on|for|in)\\s+$_which${_name('a')})?',
);

LocalAgentResult? _question(String rest, List<String> timerNames) {
  final List<RegExp> shapes = <RegExp>[
    _whole(
      r'(?:(?:is|are)\s+)?(?:there\s+)?(?:any|what|which|my)\s+'
      r'(?:timers?|countdowns?)(?:\s+(?:are|is|do i have|still|currently))*'
      r'(?:\s+(?:running|going|active|left|on|set))?',
    ),
    _whole(
      '(?:is|are)\\s+$_which(?:${_name('a')}\\s+)?(?:timers?|countdowns?)'
      r'\s+(?:still\s+)?(?:running|going|active|on|done|finished|over)(?:\s+yet)?',
    ),
  ];
  for (final RegExp shape in shapes) {
    final RegExpMatch? m = shape.firstMatch(rest);
    if (m == null) continue;
    final String? name = _cleanName(_group(m, 'a'));
    if (name != null) return TimerQuestion(name: name.isEmpty ? null : name);
  }
  final RegExpMatch? left = _howLong.firstMatch(rest);
  if (left == null) return null;
  final String said = (left.namedGroup('a') ?? '').trim();
  final bool saysTimer = RegExp(
    r'\b(?:timers?|countdowns?)$',
    caseSensitive: false,
  ).hasMatch(said);
  final String target = said
      .replaceFirst(
        RegExp(r'\s*\b(?:timers?|countdowns?)$', caseSensitive: false),
        '',
      )
      .trim();
  // Without the word timer this can be about anything ("how long is left on
  // my essay"), so a timer with that name has to be going.
  final bool known = target.isEmpty
      ? timerNames.isNotEmpty
      : timerNames.any(
          (String name) => name.trim().toLowerCase() == target.toLowerCase(),
        );
  if (!saysTimer && !known) return null;
  return TimerQuestion(name: target.isEmpty ? null : capitalizeFirst(target));
}
