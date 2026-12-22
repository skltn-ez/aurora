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
    r'remind\s+me\s*(?:(?:to|about)\s+)?|'
    r'set\s+(?:a\s+|an\s+)?reminders?\s+(?:to\s+|for\s+)?|'
    r'remember\s+to\s+|'
    r'add\s+(?:(?:this|a|an)\s+)?(?:reminders?|tasks?|to-?dos?)\s*[:,]\s*|'
    r'add\s+(?:(?:this|a|an)\s+)?'
    r'(?:(?:reminders?|tasks?|to-?dos?)\s+(?:to|for)\s+|'
    r'to\s+my\s+(?:tasks?|reminders?|to-?dos?|list|calendar)\s*[:,]?\s*|'
    r'reminders?\s+(?:to|for)\s+)?|'
    r'new\s+(?:reminders?|tasks?|to-?dos?)\s*[:,]?\s*|'
    r'to\s+my\s+(?:tasks?|reminders?|to-?dos?|list|calendar)\s*[:,]\s*|'
    r'(?:tasks?|to-?dos?|reminders?)\s*[:,]\s*';

/// Command prefixes that turn plain text into a task. The match's group 1
/// tells whether the user asked for a reminder (default time applies).
final RegExp _taskPrefixPattern = RegExp(
  '^\\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\\s!]+)*(?:'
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
  r'(?:tasks?|reminders?|to-?dos?|list|calendar)(?:\s+list)?\s*[.!]*$',
  caseSensitive: false,
);

final RegExp _completePattern = RegExp(
  r'^\s*(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
  r'(?:mark\s+(.+?)\s+(?:as\s+)?(?:done|complete|completed|finished)|'
  r'(?:complete|finish|tick\s+off|check\s+off|cross\s+off)\s+(.+)|'
  r'done\s+with\s+(.+)|'
  r"(?:i\s+|i've\s+|i have\s+)?finished\s+"
  r'(?:(?:the|my|a|an)\s+)?(.+?))\s*[.!?]*$',
  caseSensitive: false,
);

/// "mark X done", "complete X", "done with X" -> [CompleteTask].
LocalAgentResult? parseCompleteTask(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }
  final RegExpMatch? match = _completePattern.firstMatch(trimmed);
  if (match == null) {
    return null;
  }
  final String words = collapseWhitespace(
    (match.group(1) ?? match.group(2) ?? match.group(3) ?? match.group(4) ?? '')
        .trim(),
  );
  final String clean = trimTrailingSentencePunctuation(words);
  if (clean.isEmpty) {
    return null;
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
  if (RegExp(
    r'^(?:what|whats|how|when|where|which|who|whom|whose|why|can|could|'
    r'do|does|did|is|are|was|were|should|would|will)\b|'
    r'\b(?:is|are|was|were|seems?|feels?|looks?)\b',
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
  r'(?:delete|remove)\s+(?:the\s+|my\s+)?(.+?)\s+'
  r'(?:tasks?|reminders?|to-?dos?)\s*[.!?]*$',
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

/// "undo", "undo it", "undo the last change". "undo that" stays
/// [NotUnderstood]: "that" can point at something other than the last
/// change, and the offline parser cannot check.
final RegExp _undoPattern = RegExp(
  r'^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*undo'
  r'(?:\s+(?:it|everything|all|'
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

  final RegExpMatch? delete = _deleteTaskPattern.firstMatch(trimmed);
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
  // A new day or time must be stated clearly: "to 7" alone is not enough
  // (morning or evening?), so parseWhen decides.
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
  // turning the words into a brand-new task.
  if (RegExp(
    r'^\s*(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
    r'(?:delete|remove|cancel|snooze|move|change|update|edit|undo|'
    r'reschedule|postpone)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return const NotUnderstood(
      suggestion:
          'I can\'t change or remove saved items yet. '
          'Try "remind me to ..." for something new.',
    );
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
  final bool hasPrefix = prefix != null && prefix.end > prefix.start;
  final String prefixText = hasPrefix ? prefix.group(0)! : '';
  final bool reminder = RegExp(
    r'remind',
    caseSensitive: false,
  ).hasMatch(prefixText);

  final ParsedRepeat? repeat = parseRepeat(trimmed);
  // With "wake", a bare hour means morning ("wake me up at 5").
  final String? wakeHint =
      RegExp(r'\bwake\b|\bwakeup\b', caseSensitive: false).hasMatch(trimmed)
      ? 'am'
      : null;
  final ParsedWhen? when = parseWhen(
    trimmed,
    now,
    periodHint: repeat?.periodHint ?? wakeHint,
  );
  final ParsedLead? leadBefore = parseLeadBefore(trimmed);

  if (!hasPrefix) {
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
    if (hasPrefix) AgentSpan(prefix.start, prefix.end),
    if (repeat != null) repeat.span,
    if (when != null) ...when.covered,
    if (leadBefore != null) leadBefore.span,
  ];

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

  stripEdgeWords(
    trimmed,
    ranges,
    'please|hey|ok|okay|aurora|so|um|just|really|actually|'
    'i|me|we|us|need|needs|want|wants|should|must|have|has|'
    'to|for|about|the|a|an|my|our|your',
    trailingWords: 'please|just|really|actually|to|for|about|the',
  );

  final String blanked = blankRanges(trimmed, ranges);
  final AgentSpan? titleSpan = nonBlankSpan(blanked);
  String title = collapseWhitespace(blanked);
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  title = trimTrailingSentencePunctuation(title);
  if (title.isEmpty) {
    return null;
  }
  // A leftover command word or a bare one-word fragment is not a task,
  // unless a time or day was said ("dentist on friday 10am").
  if (RegExp(
        r'^(?:add|remind|remember|forget|task|todo|to-do|reminder|spent|paid|'
        r'bought|log|eat|had|drank|thanks?|thank\s+you)$',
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

  return AddTask(
    title: title,
    day: day,
    time: time,
    leadMinutes: lead,
    repeat: repeat?.repeat ?? const TaskRepeat.never(),
    spans: AgentSpans(title: titleSpan, time: when?.spans ?? repeat?.span),
  );
}
