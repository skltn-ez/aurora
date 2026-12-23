/// Internal task parsing ("remind me to call mum at 6", "mark the report
/// done") for the local agent.
library;

import 'models.dart';
import 'repeat_parser.dart';
import 'text_utils.dart';
import 'time_parser.dart';

/// Command words that turn plain text into a task, shared by the anchored
/// prefix pattern and the late-position ("at 9 remind me ...") pattern.
const String _taskCommands =
    // "remind", plus the usual typos ("remnd", "remaind").
    r'rem(?:i|e|a)?nd\s+me\s*(?:(?:to|about)\s+)?|'
    r'set\s+(?:a\s+|an\s+)?(?:reminders?|remainders?)\s+(?:to\s+|for\s+)?|'
    r'remember\s+to\s+|'
    r"(?:dont|don'?t|do\s+not)\s+forget\s+(?:to\s+)?|"
    // Romanised Nepali "yaad dilau" (remind me).
    r'yaad\s+dila\w*\s+(?:(?:ma|malai|mlai|hami)\s+)?|'
    r'add\s+(?:(?:this|it|that)\s+)?to\s+(?:my\s+|the\s+)?'
    r'(?:reminders?|remainders?|tasks?|to-?dos?|list)\s*[:,]?\s*|'
    r'add\s+(?:(?:this|a|an)\s+)?(?:reminders?|remainders?|tasks?|to-?dos?)\s*[:,]\s*|'
    r'(?:add|create|make)\s+(?:(?:a|an|the|my)\s+)?(?:new\s+)?'
    r'(?:tasks?|reminders?|remainders?|to-?dos?)\s+'
    r'(?:(?:with\s+the\s+(?:name|title)|name\s+is|named|called|titled)\b\s*:?\s*)|'
    r'add\s+(?:(?:this|a|an)\s+)?'
    r'(?:(?:reminders?|remainders?|tasks?|to-?dos?)\s+(?:to|for)\s+|'
    r'to\s+my\s+(?:tasks?|reminders?|remainders?|to-?dos?|list|calendar)\s*[:,]?\s*|'
    r'(?:reminders?|remainders?)\s+(?:to|for)\s+)?|'
    r'new\s+(?:reminders?|remainders?|tasks?|to-?dos?)\s*[:,]?\s*|'
    r'to\s+my\s+(?:tasks?|reminders?|remainders?|to-?dos?|list|calendar)\s*[:,]\s*|'
    r'to\s+do\s*[:,]\s*|'
    r'(?:tasks?|to-?dos?|reminders?|remainders?)\s*[:,]\s*|'
    r'(?:reminders?|remainders?)\s+(?:(?:to|about)\s+)?';

/// Command prefixes that turn plain text into a task. The match's group 1
/// tells whether the user asked for a reminder (default time applies).
final RegExp _taskPrefixPattern = RegExp(
  '^\\s*(?:(?:please|hey|hi|hello|ok(?:ay)?|aurora|so|um)[,\\s!]+)*(?:'
  '$_taskCommands'
  r')',
  caseSensitive: false,
);

/// The same commands found after a leading time phrase:
/// "at 9 tonight remind me to charge my phone".
final RegExp _latePrefixPattern = RegExp(
  '\\b(?:$_taskCommands)',
  caseSensitive: false,
);

final RegExp _trailingListPattern = RegExp(
  r'\s+(?:to|in|on)\s+(?:my\s+|the\s+)?'
  r'(?:tasks?|reminders?|remainders?|to-?dos?|list|calendar)(?:\s+list)?\s*[.!]*$',
  caseSensitive: false,
);

/// A polite opening ("please", "ok") before a completion command.
final RegExp _completeOpen = RegExp(
  r'^(?:(?:please|hey|hi|hello|aurora|so|um|yeah|yes|yep|ok|okay|sure)'
  r'\b[,\s!]+)*',
  caseSensitive: false,
);

/// A closing "for me", "please", "now" or "today" is not part of a name.
final RegExp _completeClose = RegExp(
  r'(?:[\s,]+(?:please|for\s+me|now|today))+[.!]*$',
  caseSensitive: false,
);

final RegExp _markDone = RegExp(
  r'^mark\s+(.+?)\s+(?:as\s+)?(?:done|complete|completed|finished)$',
  caseSensitive: false,
);

final RegExp _doneVerb = RegExp(
  r'^(?:complete|finish|tick\s+off|check\s+off|cross\s+off|tick)\s+(.+)$',
  caseSensitive: false,
);

final RegExp _doneWith = RegExp(r'^done\s+with\s+(.+)$', caseSensitive: false);

final RegExp _finished = RegExp(
  r"^(?:i\s+|i've\s+|i have\s+)?finished\s+(?:(?:the|my|a|an)\s+)?(.+)$",
  caseSensitive: false,
);

/// Words that name nothing themselves: "mark it done", "tick that".
const Set<String> _refWords = <String>{'it', 'that', 'this', 'them', 'those'};

/// "tick Stretch at 7", "mark water as done", "done with it" -> [CompleteTask].
///
/// "at 7" inside a name stays in the name: ticking a habit never makes a
/// task. Words that name nothing ("it", "that") set `refersBack`, so the app
/// uses the thing the recent messages last mentioned.
LocalAgentResult? parseCompleteTask(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }
  final bool acknowledged = RegExp(
    r'^(?:yeah|yes|yep|ok|okay|sure)\b',
    caseSensitive: false,
  ).hasMatch(trimmed);
  final String opened = trimmed.replaceFirst(_completeOpen, '');
  final String body = opened
      .replaceFirst(RegExp(r'[.!]+$'), '')
      .replaceFirst(_completeClose, '')
      .trim();
  if (body.isEmpty) {
    return null;
  }
  if (body.toLowerCase() == 'done') {
    return acknowledged
        ? const CompleteTask(words: '', refersBack: true)
        : null;
  }
  final RegExpMatch? match =
      _doneWith.firstMatch(body) ??
      _markDone.firstMatch(body) ??
      _doneVerb.firstMatch(body) ??
      _finished.firstMatch(body);
  if (match == null) {
    return null;
  }
  final String words = collapseWhitespace(match.group(1)!.trim());
  final String clean = trimTrailingSentencePunctuation(words);
  if (clean.isEmpty) {
    return null;
  }
  if (_refWords.contains(clean.toLowerCase())) {
    return const CompleteTask(words: '', refersBack: true);
  }
  return CompleteTask(words: clean);
}

/// Whether bare text (no command prefix) is safe to treat as a task.
/// [hasWhen] is true when a time, day or repeat phrase was found.
bool _bareTextLooksLikeTask(String text, {required bool hasWhen}) {
  final String trimmed = text.trim();
  if (trimmed.contains('?')) {
    return false;
  }
  // Questions we did not understand, and statements, are not tasks.
  // "look" is an imperative in a chore ("look at two flats"), not the
  // linking verb of a remark ("it looks fine"), so it is skipped before a
  // preposition.
  if (RegExp(
    r'^(?:what|whats|how|when|where|which|who|whom|whose|why|can|could|'
    r'do|does|did|is|are|was|were|should|would|will)\b|'
    r'\b(?:is|are|was|were|seems?|feels?|'
    r'looks?\b(?!\s+(?:at|after|for|into|around|through|up|over)\b))\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Romanised Nepali question words: "kati kharcha bhayo" (how much was
  // spent), "ke garne" (what to do).
  if (RegExp(
    r'\b(?:kati|kasari|kaha|kahile|kina|ke)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Greetings and sign-offs.
  if (RegExp(
    r'^(?:good\s+(?:morning|afternoon|evening|night)|hello+|hi+|hey+|'
    r'thanks?|thank\s+you|see\s+you|goodbye|bye+|good\s?night|'
    r"let'?s|let us)\b",
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Hedges and modals mark a musing, not a task ("maybe go for a run",
  // "we should order pizza tonight", "i think we should eat out").
  if (RegExp(
    r'\b(?:maybe|perhaps|probably|should|could|would|might|may|'
    r'i think|i guess|i feel)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Filler and feelings, skipped items and past-tense records are not tasks:
  // "no gym today", "thik cha", "bhok lagyo", "huncha", "skip gym today",
  // "bought shoes" (no amount, so not money).
  // Bulk clears ("clear all my reminders") are never one task.
  if (RegExp(
    r'^(?:clear|wipe|erase|empty)\s+(?:all|every|everything)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  if (RegExp(
    r'^(?:no|skip|thik|bhok|huncha|ok|okay|bought|took|ate|had|drank|'
    r'spent|paid|received|earned|got(?!\s+to\b)|income(?!\s+tax)|kharcha)\b|'
    r'\b(?:cha|chha|lagyo|bhayo|huncha)\s*$',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Past-tense money records with no amount ("i spent a lot today",
  // "we paid the bill") are statements, not tasks.
  if (RegExp(
    r'\b(?:i|we)\s+(?:have\s+)?(?:spent|paid|received|earned|bought|got(?!\s+to\b))\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // "make it 6" and "change that to 7" are follow-ups on the last thing, not
  // new tasks. "Fix this chair" names its own thing and is one.
  if (RegExp(
    r'^(?:make|set|do|turn|fix|change|move)\s+'
    r'(?:(?:it|them)\b|(?:that|this|those|these)'
    r'(?:\s*[.!?]*$|\s+(?:to|at|on|for|by|from|in|as|today|tomorrow|\d)\b))',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // A repeat or interval opener that habit parsing refused ("every few
  // hours stretch") is not a one-off task either.
  if (RegExp(
    r'^(?:every|each|hourly)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Requests aimed at the agent ("tell me a joke") are not tasks.
  if (RegExp(
    r'^(?:tell|show|list|describe|explain|sing|dance|recite|translate|'
    r'define|spell|draw)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return false;
  }
  // Without any time words, a bare statement opener ("i love pizza",
  // "my back hurts", "she sells seashells") is probably not a task.
  if (!hasWhen &&
      RegExp(
        r'^(?:i|me|my|we|us|our|you|your|she|he|they|them|the|a|an|this|'
        r'that|it|its|there|here|once)\b',
        caseSensitive: false,
      ).hasMatch(trimmed)) {
    return false;
  }
  return true;
}

/// True when [head] consists only of time/repeat words, so a command that
/// follows it ("at 9 tonight remind me ...") still counts as a prefix.
bool _headIsOnlyWhen(String head, DateTime now) {
  if (head.trim().isEmpty) {
    return false;
  }
  final ParsedRepeat? repeat = parseRepeat(head);
  final ParsedWhen? when = parseWhen(head, now);
  if (repeat == null && when == null) {
    return false;
  }
  final List<AgentSpan> covered = <AgentSpan>[
    if (when != null) ...when.covered,
    if (repeat != null) repeat.span,
  ];
  return blankRanges(head, covered).trim().isEmpty;
}

/// "delete the gym task", "remove my dentist reminder".
final RegExp _deleteTaskPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*'
  r'(?:delete|remove|cancel)\s+(?:the\s+|my\s+)?(.+?)\s+'
  r'(?:tasks?|reminders?|remainders?|to-?dos?|appointments?)\s*[.!?]*$',
  caseSensitive: false,
);

/// "cancel the dentist", "remove gym" (no "task" word at the end).
final RegExp _deleteWordsPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*'
  r'(?:delete|remove|cancel)\s+(?:the\s+|my\s+)?(.+?)\s*[.!?]*$',
  caseSensitive: false,
);

/// "delete my last task", "cancel the latest reminder".
final RegExp _deleteLastPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*'
  r'(?:delete|remove|cancel)\s+(?:my\s+|the\s+)?'
  r'(?:last|latest|most\s+recent|previous)\s+'
  r'(?:one|task|reminder|to-?do|thing|item)\s*[.!?]*$',
  caseSensitive: false,
);

/// A start-of-tail bare hour with no am/pm: "7", "at 7", "7:30",
/// "7 o'clock", optionally followed by a day ("7 tomorrow"). Not "7am",
/// "7 pm" or "7 baje", which say their period.
final RegExp _bareHourStartPattern = RegExp(
  r"^(?:at\s+)?(\d{1,2})(?::(\d{2}))?(?:\s*o['’]?clock)?\b"
  r'(?!\s*(?:am|pm|a\.m\.|p\.m\.|baje|bajey|:|\d))',
  caseSensitive: false,
);

/// Romanised Nepali "janchhu" ("going to X"): the "X" is the task.
final RegExp _goingVerbPattern = RegExp(
  r'\s+(?:janchhu|janchu|jaanchhu|jaane|jane|janu|jaanu|jaana)\s*$',
  caseSensitive: false,
);

/// Nepali verb forms left in a title mean the sentence is not understood.
final RegExp _nepaliVerbPattern = RegExp(
  r'\b\w*(?:chhu|chha|chhau|chhan|garne|garnu|garchu|garchhu|parne|'
  r'parchha|xu)\b|'
  r'\b(?:khaye|khayo|khaeko|piyo|piye|bhayo|bhaye)\b',
  caseSensitive: false,
);

/// "move gym to 7am", "reschedule the report to friday", "rename the gym
/// task to workout". Group 1 is the verb, group 2 the task words, group 3
/// what comes after "to"/"until"/"for".
final RegExp _changeTaskPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*'
  r'(move|change|reschedule|update|edit|rename|retitle)\s+'
  r'(?:the\s+|my\s+)?(.+?)\s+(?:to|until|till|for)\s+(.+?)\s*[.!?]*$',
  caseSensitive: false,
);

/// "undo", "undo it", "undo that", "undo the last change". The app keeps one
/// undo stack, so "that" means the last change too.
final RegExp _undoPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*undo'
  r'(?:\s+(?:it|that|this|everything|all|'
  r'the\s+last\s+(?:change|thing|action|one|task|reminder)))?'
  r'\s*[.!?]*$',
  caseSensitive: false,
);

/// Words that do not name one concrete task ("delete my last task",
/// "remove the previous reminder"). Such commands need the stored list and
/// stay [NotUnderstood] offline.
const Set<String> _vagueTaskWords = <String>{
  'last',
  'latest',
  'previous',
  'recent',
  'that',
  'this',
  'it',
  'them',
  'everything',
  'all',
  'one',
  'something',
  'anything',
};

/// Task words said by the user ("gym", "the dentist appointment"). Null when
/// the words are empty, vague, start with a time ("6pm reminder") or still
/// hold a place or time phrase ("gym on friday").
String? _taskWords(String raw) {
  final String words = collapseWhitespace(raw).trim();
  if (words.isEmpty || words.length > 200) {
    return null;
  }
  final String lower = words.toLowerCase();
  if (_vagueTaskWords.contains(lower) ||
      _vagueTaskWords.contains(lower.split(' ').first)) {
    return null;
  }
  if (RegExp(r'^\d').hasMatch(lower) ||
      RegExp(
        r'\s(?:from|on|at|for|in|by)\s',
        caseSensitive: false,
      ).hasMatch(words)) {
    return null;
  }
  return words;
}

/// Commands about a task the user already has: delete, change, undo.
///
/// Only self-contained, unambiguous phrasings produce a result. Anything
/// vaguer — "undo that", "move gym to 7" (7 could be morning or evening),
/// "delete my last task", "cancel my 6pm reminder" — returns null so the
/// caller reports [NotUnderstood]. review_test.dart pins those phrases.
LocalAgentResult? parseExistingTask(String text, DateTime now) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }

  if (_deleteLastPattern.hasMatch(trimmed)) {
    return const DeleteLast();
  }

  final RegExpMatch? delete =
      _deleteTaskPattern.firstMatch(trimmed) ??
      _deleteWordsPattern.firstMatch(trimmed);
  if (delete != null) {
    final String? words = _taskWords(delete.group(1)!);
    if (words != null) {
      return DeleteTask(words: words);
    }
    return null;
  }

  if (_undoPattern.hasMatch(trimmed)) {
    return const UndoLast();
  }

  final RegExpMatch? change = _changeTaskPattern.firstMatch(trimmed);
  if (change == null) {
    return null;
  }
  final String? words = _taskWords(change.group(2)!);
  if (words == null) {
    return null;
  }
  final String verb = change.group(1)!.toLowerCase();
  final String tail = collapseWhitespace(change.group(3)!);
  if (verb == 'rename' || verb == 'retitle') {
    final String title = trimTrailingSentencePunctuation(tail);
    if (title.isEmpty || title.length > 200) {
      return null;
    }
    return ChangeTask(words: words, title: title);
  }

  // "move gym to 7": the hour is kept as said. It is marked unclear, so the
  // app can pick the next 7 that fits the task's own morning or evening.
  final RegExpMatch? bareHour = _bareHourStartPattern.firstMatch(tail);
  if (bareHour != null) {
    final int hour = int.parse(bareHour.group(1)!);
    final int minute = int.tryParse(bareHour.group(2) ?? '0') ?? 0;
    if (hour > 23 || minute > 59) {
      return null;
    }
    final String rest = tail.substring(bareHour.end).trim();
    ParsedWhen? restWhen;
    if (rest.isNotEmpty) {
      restWhen = parseWhen(rest, now, allowTimeOnly: false);
      if (restWhen == null || !restWhen.hasDay) {
        return null;
      }
    }
    return ChangeTask(
      words: words,
      day: restWhen?.day,
      time: LocalTime(hour, minute),
      timeUnclear: hour >= 1 && hour <= 12,
    );
  }

  // A new day or time must be stated clearly, so parseWhen decides.
  final ParsedWhen? when = parseWhen(tail, now);
  if (when == null) {
    return null;
  }
  return ChangeTask(
    words: words,
    day: when.hasDay ? when.day : null,
    time: when.hasTime ? when.time : null,
    leadMinutes: parseLeadBefore(tail)?.minutes,
  );
}

LocalAgentResult? parseTask(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }

  // Changing, deleting, snoozing, moving, cancelling or undoing something
  // the user already has is beyond the offline agent: say so instead of
  // turning the words into a brand-new task. A sentence that names its own
  // job and says when ("change that bulb tomorrow at 6 pm") is a new chore,
  // while a bare reference ("change that") or a new value ("change it to 7",
  // "update the report to two pages") is about a saved item.
  final RegExpMatch? existingChange = RegExp(
    r'^\s*(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
    r'(delete|remove|cancel|snooze|move|change|update|edit|undo|'
    r'reschedule|postpone)\b',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (existingChange != null) {
    const Set<String> alwaysSaved = <String>{
      'delete',
      'remove',
      'cancel',
      'snooze',
      'undo',
      'reschedule',
      'postpone',
      'move',
      'edit',
    };
    final String verb = existingChange.group(1)!.toLowerCase();
    final bool changesValue = RegExp(
      r'\b(?:to|until|till|into)\b',
      caseSensitive: false,
    ).hasMatch(trimmed.substring(existingChange.end));
    // "change the meeting tomorrow" is about something already planned.
    final bool namesSaved = RegExp(
      r'\b(?:tasks?|reminders?|events?|meetings?|appointments?|habits?|'
      r'times?|dates?|goals?|limits?|budgets?|names?)\b',
      caseSensitive: false,
    ).hasMatch(trimmed.substring(existingChange.end));
    if (alwaysSaved.contains(verb) || changesValue || namesSaved) {
      return const NotUnderstood(
        suggestion:
            'I can\'t change or remove saved items yet. '
            'Try "remind me to ..." for something new.',
      );
    }
  }

  RegExpMatch? prefix = _taskPrefixPattern.firstMatch(trimmed);
  if (prefix == null) {
    // Command words may come after the time: "at 9 tonight remind me ...".
    for (final RegExpMatch candidate in _latePrefixPattern.allMatches(
      trimmed,
    )) {
      if (candidate.start == 0) {
        continue;
      }
      if (_headIsOnlyWhen(trimmed.substring(0, candidate.start), now)) {
        prefix = candidate;
        break;
      }
    }
  }
  if (prefix == null) {
    // "exam on 3rd january 10am remind me a day before": the command can
    // come after the title.
    final RegExpMatch? mid = _midRemindPattern.firstMatch(trimmed);
    if (mid != null && mid.start > 0) {
      prefix = mid;
    }
  }
  final bool hasPrefix = prefix != null && prefix.end > prefix.start;
  final String prefixText = hasPrefix ? prefix.group(0)! : '';
  final bool reminder = RegExp(
    r'remind|yaad|rem(?:i|e|a)?nd',
    caseSensitive: false,
  ).hasMatch(prefixText);

  final ParsedRepeat? repeat = parseRepeat(trimmed);
  // With "wake", a bare hour means morning ("wake me up at 5").
  final String? wakeHint =
      RegExp(r'\bwake\b|\bwakeup\b', caseSensitive: false).hasMatch(trimmed)
      ? 'am'
      : null;
  // "study from 6 to 8": the start is the time, so the span is read as "at 6"
  // (same length, so spans still line up with [trimmed]).
  final RegExpMatch? fromTo = _fromToPattern.firstMatch(trimmed);
  final String whenText = fromTo == null
      ? trimmed
      : trimmed.replaceRange(
          fromTo.start,
          fromTo.end,
          'at ${fromTo.group(1)}${fromTo.group(2) ?? ''}'.padRight(
            fromTo.end - fromTo.start,
          ),
        );
  final ParsedWhen? when = parseWhen(
    whenText,
    now,
    periodHint: repeat?.periodHint ?? wakeHint,
  );
  final ParsedLead? leadBefore = parseLeadBefore(trimmed);

  if (!hasPrefix) {
    final String bare = trimmed
        .toLowerCase()
        .replaceAll(RegExp(r'[.!]+$'), '')
        .trim();
    if (_bareNouns.contains(bare)) {
      return AddTask(
        title: bare,
        day: dateOnly(now),
        time: null,
        leadMinutes: 0,
        repeat: const TaskRepeat.never(),
        spans: AgentSpans(title: AgentSpan(0, trimmed.length)),
      );
    }
    if (RegExp(
      r'^(?:remember|forget)\b',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return null;
    }
    if (!_bareTextLooksLikeTask(
      trimmed,
      hasWhen: when != null || repeat != null,
    )) {
      return null;
    }
  }

  final List<AgentSpan> ranges = <AgentSpan>[
    if (fromTo != null) AgentSpan(fromTo.start, fromTo.end),
    // "buy ticket before 5pm": the word is a due mark, not part of the title.
    for (final RegExpMatch m in _dueMarkPattern.allMatches(trimmed))
      AgentSpan(m.start, m.end),
    // "bhai lai call garna yaad dilau": the command word belongs to the ask.
    for (final RegExpMatch m in _yaadPattern.allMatches(trimmed))
      AgentSpan(m.start, m.end),
    if (hasPrefix) AgentSpan(prefix.start, prefix.end),
    if (repeat != null) repeat.span,
    if (when != null) ...when.covered,
    if (leadBefore != null) leadBefore.span,
  ];

  // "assignment in today", "assignment by today": the small word belongs to
  // the time, so it leaves the title too.
  if (when != null) {
    for (final AgentSpan span in when.covered) {
      final AgentSpan? word = _wordBeforeWhen(trimmed, span);
      if (word != null) ranges.add(word);
    }
  }

  // Clock-shaped text that is not a real time ("at 25:00") must not end up
  // in the title either.
  for (final RegExpMatch match in RegExp(
    r'\b(?:at\s+)?(\d{1,2}):(\d{2})\b',
    caseSensitive: false,
  ).allMatches(trimmed)) {
    final int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) {
      ranges.add(AgentSpan(match.start, match.end));
    }
  }

  // "... to my tasks" style tails. blankRanges keeps indices aligned with
  // [trimmed], so matches on the blanked text map straight back.
  for (int i = 0; i < 3; i++) {
    final String blankedSoFar = blankRanges(trimmed, ranges);
    final RegExpMatch? tail = _trailingListPattern.firstMatch(blankedSoFar);
    if (tail == null) {
      break;
    }
    ranges.add(AgentSpan(tail.start, tail.end));
  }

  stripNameSyntax(trimmed, ranges, hasWhen: when != null || repeat != null);

  stripEdgeWords(
    trimmed,
    ranges,
    'please|hey|hi|hello|ok|okay|aurora|so|um|just|really|actually|'
    'i|me|we|us|need|needs|want|wants|should|must|have|has|'
    'to|for|about|the|a|an|my|our|your|ma|malai|mlai|hami|mero|meri',
    trailingWords: 'please|just|really|actually|to|for|about|the|ma',
  );

  final String blanked = blankRanges(trimmed, ranges);
  final AgentSpan? titleSpan = nonBlankSpan(blanked);
  String title = collapseWhitespace(blanked);
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  title = trimTrailingSentencePunctuation(title);
  if (title.isEmpty) {
    // "remind me tonight": the when is known, the what is not. The app asks
    // "What should I remind you about?" and keeps the time for the answer.
    if (hasPrefix && reminder && when != null) {
      return NeedsTitle(
        day: when.day,
        time: when.time ?? context.defaultReminderTime,
        spans: AgentSpans(time: when.spans),
      );
    }
    return null;
  }
  // "kal" means both yesterday and tomorrow: not safe to guess.
  if (RegExp(r'\bkal\b', caseSensitive: false).hasMatch(title)) {
    return null;
  }
  // "ma bholi 5 baje jim janchhu" means "going to the gym": the task is
  // "jim". Other Nepali verb forms are not understood, not guessed.
  title = trimTrailingSentencePunctuation(
    title.replaceFirst(_goingVerbPattern, ''),
  );
  if (title.isEmpty || _nepaliVerbPattern.hasMatch(title)) {
    return null;
  }
  // A leftover command word or a bare one-word fragment is not a task,
  // unless a time or day was said ("dentist on friday 10am").
  if (RegExp(
        r'^(?:add|remind|remember|forget|task|todo|to-do|reminder|remainder|'
        r'spent|paid|bought|log|eat|had|drank|thanks?|thank\s+you)$',
        caseSensitive: false,
      ).hasMatch(title) ||
      (!hasPrefix && !title.contains(' ') && when == null)) {
    return null;
  }

  final DateTime today = dateOnly(now);
  DateTime day;
  LocalTime? time;
  if (when != null) {
    day = when.day;
    time = when.time ?? repeat?.defaultTime;
  } else {
    day = today;
    time = repeat?.defaultTime;
  }
  if (time == null && reminder) {
    time = context.defaultReminderTime;
  }
  if (reminder && when == null) {
    // A reminder with no time words lands tomorrow at the default time.
    day = addDays(today, 1);
  }
  final int lead;
  if (time == null) {
    lead = 0;
  } else if (leadBefore != null) {
    // "30 minutes before my 6pm class" rings half an hour early.
    lead = leadBefore.minutes;
  } else if (when?.relative ?? false) {
    // "in 5 minutes" rings exactly then, not early.
    lead = 0;
  } else {
    lead = context.defaultLeadMinutes;
  }

  // An alarm is a wake-up at that time, and rings exactly then.
  final bool alarm = RegExp(
    r'\b(?:set (?:an? )?alarm|alarm for|uthau\w*|uthaun\w*)\b',
    caseSensitive: false,
  ).hasMatch(trimmed);

  return AddTask(
    title: alarm ? 'Wake up' : title,
    day: day,
    time: time,
    leadMinutes: alarm ? 0 : lead,
    repeat: repeat?.repeat ?? const TaskRepeat.never(),
    basis: hasPrefix || time != null || repeat != null
        ? TaskBasis.clear
        : when != null
        ? TaskBasis.dayOnly
        : TaskBasis.guess,
    spans: AgentSpans(title: titleSpan, time: when?.spans ?? repeat?.span),
  );
}

final RegExp _smallWordPattern = RegExp(
  r'\s(in|by|until|till|before)\s+$',
  caseSensitive: false,
);

/// Verbs that need their "in" or "by": "hand it in today", "drop by at 5".
final RegExp _needsSmallWordPattern = RegExp(
  r'\b(?:hand|turn|check|log|sign|clock|fill|drop|plug|bring|move|tuck|let|'
  r'break|come|go|get|put|stop|swing|pop|pass|dial|join|jump|send|call|'
  r'phone|tune|chip|settle|stay|sleep|eat|dine)(?:ing)?\b',
  caseSensitive: false,
);

/// The "in" or "by" left hanging right before the time words at [when], or
/// null when it is part of the task.
AgentSpan? _wordBeforeWhen(String text, AgentSpan when) {
  final String head = text.substring(0, when.start);
  final RegExpMatch? word = _smallWordPattern.firstMatch('$head ');
  if (word == null || _needsSmallWordPattern.hasMatch(head)) return null;
  return AgentSpan(word.start, when.start);
}

/// A reminder command after a title: "exam remind me a day before".
final RegExp _midRemindPattern = RegExp(
  r'\s(remind me|set (?:a )?reminder)\b',
  caseSensitive: false,
);

/// Single everyday errands said on their own: "milk", "groceries".
const Set<String> _bareNouns = <String>{
  'milk',
  'groceries',
  'grocery',
  'bread',
  'eggs',
  'rice',
  'laundry',
  'medicine',
  'vegetables',
  'shopping',
  'haircut',
  'dentist',
};

/// "from 6 to 8", "from 6pm till 8pm": the start is the time.
final RegExp _fromToPattern = RegExp(
  r'\bfrom\s+(\d{1,2}(?::\d{2})?)(\s*(?:am|pm|a\.m\.|p\.m\.))?\s+(?:to|till|until)\s+'
  r'\d{1,2}(?::\d{2})?\s*(?:am|pm|a\.m\.|p\.m\.)?\b',
  caseSensitive: false,
);

/// "before 5pm", "by 6": a due mark before a time, never part of the title.
final RegExp _dueMarkPattern = RegExp(
  r'\b(?:before|by|till|until)\s+(?=\d)',
  caseSensitive: false,
);

/// "yaad dilau" / "yaad dilaunu": a command word inside the sentence.
final RegExp _yaadPattern = RegExp(
  r'\s*\byaad\s+dila\w*\b',
  caseSensitive: false,
);
