part of 'engine.dart';

/// The answer when the user ends a pending reminder.
const String cancelledAnswer = 'Okay, nothing added.';

/// How long "remind me tonight" waits for its title.
const Duration pendingLife = Duration(minutes: 10);

/// How long a wish question waits for its answer.
const Duration wishQuestionLife = Duration(minutes: 30);

const Set<String> _cancelWords = {
  'no',
  'cancel',
  'never mind',
  'nothing',
  'hoina',
};

/// The rules for a reminder that is waiting for its title, and for secrets.
extension _FollowUps on AssistantEngine {
  /// The waiting reminder, if it is still live. Always clears it.
  AskTitleStep? _takePending() {
    final step = _pendingTitle;
    final at = _pendingAt;
    _pendingTitle = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
    if (step == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife ? step : null;
  }

  /// The message waiting for its day, if it is still live. Always clears it.
  ({String rowId, String text, DateTime at})? _takePendingDay() {
    final waiting = _pendingDay;
    _pendingDay = null;
    if (waiting == null) return null;
    return ctx.now().difference(waiting.at) <= pendingLife ? waiting : null;
  }

  void _clearPending() {
    _pendingDay = null;
    _pendingTitle = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
    _pendingTimerName = null;
    _pendingTimerAt = null;
    _pendingTimerPick = null;
    _pendingCorrection = null;
    _pendingWish = null;
    _pendingWishPick = null;
    _pendingWishAt = null;
  }

  /// The waiting "Did you mean ...?", if it is still live. Always clears it.
  ({LocalAgentResult original, String title, DateTime at})?
  _takePendingCorrection() {
    final waiting = _pendingCorrection;
    _pendingCorrection = null;
    if (waiting == null) return null;
    return ctx.now().difference(waiting.at) <= pendingLife ? waiting : null;
  }

  bool _isYes(String text) {
    final t = text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.!?]+$'), '')
        .trim();
    return const {
      'yes',
      'yeah',
      'yep',
      'sure',
      'ok',
      'okay',
      'yes please',
    }.contains(t);
  }

  bool _sameTitle(String text, String title) {
    String clean(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return clean(text) == clean(title);
  }

  LocalAgentResult _correctedResult(LocalAgentResult r, String title) =>
      switch (r) {
        ChangeTask() => ChangeTask(
          words: title,
          day: r.day,
          time: r.time,
          title: r.title,
          leadMinutes: r.leadMinutes,
          timeUnclear: r.timeUnclear,
          shiftMinutes: r.shiftMinutes,
          group: r.group,
          spans: r.spans,
        ),
        CompleteTask() => CompleteTask(words: title, spans: r.spans),
        DeleteTask() => DeleteTask(words: title, spans: r.spans),
        ChangeHabit() => ChangeHabit(
          habit: title,
          note: r.note,
          goal: r.goal,
          atMostChange: r.atMostChange,
          clearNote: r.clearNote,
          spans: r.spans,
        ),
        LogHabit() => LogHabit(habit: title, amount: r.amount, spans: r.spans),
        _ => r,
      };

  /// A chip offered right after the newest card, turned into the write it
  /// promised. Null when the message is not one of those follow-ups.
  Future<List<Step>?> _cardFollowUp(String said) async {
    final rows =
        await (db.select(db.chatMessages)
              ..orderBy([(m) => OrderingTerm.desc(m.seq)])
              ..limit(1))
            .get();
    if (rows.isEmpty) return null;
    final row = rows.single;
    if (row.who != 'card' || row.payload == null) return null;
    final at = DateTime.tryParse(row.atUtc)?.toUtc();
    final now = ctx.now().toUtc();
    if (at == null || at.isAfter(now) || now.difference(at) > hintsLife) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(row.payload!);
    } on FormatException {
      return null;
    }
    final card = CardPayload.fromJson(decoded);
    if (card == null || card.state != CardState.added || card.target == null) {
      return null;
    }
    final text = said.trim();
    if (card.action is AddTaskAction || card.action is ChangeTaskAction) {
      return _taskCardFollowUp(card, text);
    }
    if (card.action is StartTimerAction || card.action is ChangeTimerAction) {
      return _timerCardFollowUp(card, text);
    }
    return null;
  }

  Future<List<Step>?> _taskCardFollowUp(CardPayload card, String said) async {
    final task = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(card.target!))).getSingleOrNull();
    if (task == null) return null;

    final early = RegExp(
      r'^remind me\s+(\d{1,4})\s*(?:min|mins|minutes?)\s+early[.!]?$',
      caseSensitive: false,
    ).firstMatch(said);
    if (early != null) {
      final lead = int.parse(early.group(1)!);
      if (lead < 0 || lead > maxLeadMinutes) return null;
      return <Step>[
        ActStep(
          ChangeTaskAction(
            taskId: task.id,
            title: task.title,
            leadMinutes: lead,
            shownTime: task.timeMinutes,
            repeat: task.repeat,
          ),
        ),
      ];
    }

    final set = RegExp(
      r'^set (?:it|that|this) (?:for|to|at) (.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(said);
    if (set == null) return null;
    final localCtx = await _localContext();
    final parsed = LocalAgent.parse(
      'move ${task.title} to ${set.group(1)!.trim()}',
      ctx.now(),
      localCtx,
    );
    if (parsed is! ChangeTask || parsed.time == null) return null;
    final when = parsed.time!.minutesSinceMidnight;
    final day = parsed.day == null ? null : dayKey(parsed.day!);
    return <Step>[
      ActStep(
        ChangeTaskAction(
          taskId: task.id,
          title: task.title,
          day: day == task.day ? null : day,
          timeMinutes: when,
          shownTime: when,
          repeat: task.repeat,
        ),
      ),
    ];
  }

  List<Step>? _timerCardFollowUp(CardPayload card, String said) {
    final add = RegExp(
      r'^add\s+(\d{1,4})\s*(min|mins|minutes?|sec|secs|seconds?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(said);
    if (add == null) return null;
    final amount = int.parse(add.group(1)!);
    final unit = add.group(2)!.toLowerCase();
    final seconds = unit.startsWith('s') ? amount : amount * 60;
    if (seconds < 1 || seconds > maxTimerSeconds) return null;
    final name = switch (card.action) {
      StartTimerAction(:final name) => name,
      ChangeTimerAction(:final name) => name,
      _ => '',
    };
    return <Step>[
      ActStep(
        ChangeTimerAction(
          timerId: card.target!,
          kind: 'addTime',
          name: name,
          seconds: seconds,
        ),
      ),
    ];
  }

  ({String name, DateTime at})? _takePendingTimer() {
    final String? name = _pendingTimerName;
    final DateTime? at = _pendingTimerAt;
    final bool pick = _pendingTimerPick != null;
    _pendingTimerName = null;
    if (!pick) _pendingTimerAt = null;
    if (name == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife
        ? (name: name, at: at)
        : null;
  }

  ({TimerChangeKind kind, int seconds, List<TimerPick> timers})?
  _takePendingTimerPick() {
    final ({TimerChangeKind kind, int seconds, List<TimerPick> timers})? pick =
        _pendingTimerPick;
    final DateTime? at = _pendingTimerAt;
    final bool length = _pendingTimerName != null;
    _pendingTimerPick = null;
    if (!length) _pendingTimerAt = null;
    if (pick == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife ? pick : null;
  }

  TimerPick? _matchTimerPick(String said, List<TimerPick> timers) {
    String clean(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'\b(?:the|my|a|an|please|timer|one)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final String reply = clean(said);
    if (reply.isEmpty) return null;
    TimerPick? found;
    for (final TimerPick pick in timers) {
      final String name = clean(pick.name);
      if (name.isEmpty) continue;
      if (reply == name || reply.contains(name)) {
        if (found != null) return null;
        found = pick;
      }
    }
    return found;
  }

  WishPick? _matchWishPick(String said, List<WishPick> wishes) {
    String clean(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'\b(?:the|my|a|an|please|wish|one)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final String reply = clean(said);
    if (reply.isEmpty) return null;
    WishPick? exact;
    for (final WishPick pick in wishes) {
      if (clean(pick.name) != reply) continue;
      if (exact != null) return null;
      exact = pick;
    }
    if (exact != null) return exact;
    WishPick? found;
    for (final WishPick pick in wishes) {
      final String name = clean(pick.name);
      if (name.isEmpty) continue;
      if (name.contains(reply) || reply.contains(name)) {
        if (found != null) return null;
        found = pick;
      }
    }
    return found;
  }

  /// The waiting wish question, if it is still live. Always clears it.
  /// When the engine restarted, the question's chat row is read back so the
  /// answer still works after the app was closed for a moment.
  Future<
    ({
      String name,
      int? priceMinor,
      int? months,
      int? monthlyMinor,
      DateTime at,
    })?
  >
  _takePendingWish() async {
    final held = _pendingWish;
    _pendingWish = null;
    if (held != null) {
      return ctx.now().difference(held.at) <= wishQuestionLife ? held : null;
    }
    final rows =
        await (db.select(db.chatMessages)
              ..orderBy([(m) => OrderingTerm.desc(m.seq)])
              ..limit(1))
            .get();
    if (rows.isEmpty) return null;
    final row = rows.single;
    if (row.who != 'text' || row.payload == null) return null;
    final at = DateTime.tryParse(row.atUtc)?.toUtc();
    final now = ctx.now().toUtc();
    if (at == null ||
        at.isAfter(now) ||
        now.difference(at) > wishQuestionLife) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(row.payload!);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final ask = decoded['wishAsk'];
    if (ask is! Map) return null;
    final name = ask['name'];
    if (name is! String || name.trim().isEmpty) return null;
    int? intOf(Object? v) =>
        v is num && v == v.roundToDouble() ? v.toInt() : null;
    return (
      name: name.trim(),
      priceMinor: intOf(ask['price']),
      months: intOf(ask['months']),
      monthlyMinor: intOf(ask['monthly']),
      at: now,
    );
  }

  ({int amountMinor, bool back, bool questionOnly, List<WishPick> wishes})?
  _takePendingWishPick() {
    final pick = _pendingWishPick;
    final at = _pendingWishAt;
    _pendingWishPick = null;
    _pendingWishAt = null;
    if (pick == null || at == null) return null;
    return ctx.now().difference(at) <= wishQuestionLife ? pick : null;
  }

  String _timerKindWord(TimerChangeKind kind) => switch (kind) {
    TimerChangeKind.cancel => 'cancel',
    TimerChangeKind.pause => 'pause',
    TimerChangeKind.resume => 'resume',
    TimerChangeKind.addTime => 'addTime',
  };

  /// True for a refused secret, also when it is one part of several.
  bool _containsSecret(LocalAgentResult r) => switch (r) {
    RefusedSecret() => true,
    Several(:final results) => results.any(_containsSecret),
    _ => false,
  };

  bool _isCancel(String text) {
    final t = text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.!?]+$'), '')
        .trim();
    return _cancelWords.contains(t);
  }

  /// Plain words with no day or time of their own: the reminder's title.
  bool _isPlainTitle(LocalAgentResult r, String today) =>
      r is NotUnderstood ||
      (r is AddTask && r.time == null && dayKey(r.day) == today);

  String _titleFrom(LocalAgentResult r, String text) {
    final title = r is AddTask ? r.title : text.trim();
    return sentenceCase(title.length > 200 ? title.substring(0, 200) : title);
  }
}
