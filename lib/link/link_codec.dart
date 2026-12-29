/// The values that cross the link: drift's own serialized messages, the AI
/// request and answer types, and the calendars. Pure JSON on the wire, so the
/// same code runs on the Dart VM and in a JavaScript browser.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/ai_agent.dart';

/// Largest integer a JavaScript number can hold exactly.
const int kLinkSafeInt = 9007199254740991;

/// Encodes one value into JSON-safe data. Integers outside the safe range,
/// whole doubles, BigInt and byte lists get small tagged maps so no platform
/// loses their type or precision.
Object? linkEncodeValue(Object? value) {
  if (value == null || value is bool || value is String) return value;
  if (value is int) {
    if (value >= -kLinkSafeInt && value <= kLinkSafeInt) return value;
    return <String, Object?>{r'$i': value.toString()};
  }
  if (value is BigInt) {
    return <String, Object?>{r'$big': value.toString()};
  }
  if (value is double) {
    return <String, Object?>{r'$d': value.toString()};
  }
  if (value is Uint8List) {
    return <String, Object?>{r'$b': base64Encode(value)};
  }
  if (value is List) {
    return <Object?>[for (final item in value) linkEncodeValue(item)];
  }
  throw FormatException('Cannot send ${value.runtimeType} over the link');
}

/// The reverse of [linkEncodeValue].
Object? linkDecodeValue(Object? value) {
  if (value == null || value is bool || value is String) return value;
  if (value is int) return value;
  if (value is double) return value;
  if (value is List) {
    return <Object?>[for (final item in value) linkDecodeValue(item)];
  }
  if (value is Map) {
    if (value.containsKey(r'$b')) {
      return base64Decode(value[r'$b'] as String);
    }
    if (value.containsKey(r'$i')) {
      return int.parse(value[r'$i'] as String);
    }
    if (value.containsKey(r'$big')) {
      return BigInt.parse(value[r'$big'] as String);
    }
    if (value.containsKey(r'$d')) {
      return double.parse(value[r'$d'] as String);
    }
  }
  throw FormatException('Cannot read a link value');
}

// ---------------------------------------------------------------------------
// Small shared pieces

String _encodeDate(DateTime value) => value.toIso8601String();
DateTime _decodeDate(Object? value) => DateTime.parse(value as String);

Map<String, Object?> _spans(AgentSpans spans) => <String, Object?>{
  'title': _span(spans.title),
  'time': _span(spans.time),
  'amount': _span(spans.amount),
};

List<int>? _span(AgentSpan? span) =>
    span == null ? null : <int>[span.start, span.end];

AgentSpans _decodeSpans(Object? value) {
  if (value is! Map) return AgentSpans.none;
  AgentSpan? read(Object? raw) => raw is List
      ? AgentSpan((raw[0] as num).toInt(), (raw[1] as num).toInt())
      : null;
  return AgentSpans(
    title: read(value['title']),
    time: read(value['time']),
    amount: read(value['amount']),
  );
}

Map<String, Object?> _repeat(TaskRepeat repeat) => <String, Object?>{
  'type': repeat.type.name,
  'days': <int>[for (final d in repeat.days.toList()..sort()) d],
};

TaskRepeat _decodeRepeat(Object? value) {
  if (value is! Map) return const TaskRepeat.never();
  final type = RepeatType.values.byName(value['type'] as String);
  final days = <int>[
    for (final d in (value['days'] as List? ?? const <Object?>[]))
      (d as num).toInt(),
  ];
  return switch (type) {
    RepeatType.never => const TaskRepeat.never(),
    RepeatType.daily => const TaskRepeat.daily(),
    RepeatType.weekdays => const TaskRepeat.weekdays(),
    RepeatType.weekly => TaskRepeat.weekly(days.toSet()),
  };
}

List<int> _time(LocalTime? time) =>
    time == null ? const <int>[] : <int>[time.hour, time.minute];

LocalTime? _decodeTime(Object? value) {
  if (value is! List || value.isEmpty) return null;
  return LocalTime((value[0] as num).toInt(), (value[1] as num).toInt());
}

String? _optString(Object? value) => value as String?;
int? _optInt(Object? value) => (value as num?)?.toInt();
double? _optDouble(Object? value) => (value as num?)?.toDouble();

List<String> _strings(Object? value) => <String>[
  for (final item in (value as List? ?? const <Object?>[])) item as String,
];

// ---------------------------------------------------------------------------
// The built-in agent's results

Map<String, Object?> encodeLocalResult(LocalAgentResult r) {
  return switch (r) {
    AddTask() => <String, Object?>{
      't': 'AddTask',
      'title': r.title,
      'day': _encodeDate(r.day),
      'time': _time(r.time),
      'leadMinutes': r.leadMinutes,
      'repeat': _repeat(r.repeat),
      'group': r.group,
      'basis': r.basis.name,
      'spans': _spans(r.spans),
    },
    AddHabit() => <String, Object?>{
      't': 'AddHabit',
      'name': r.name,
      'kind': r.kind.name,
      'goal': r.goal,
      'unit': r.unit,
      'repeat': _repeat(r.repeat),
      'time': _time(r.time),
      'everyMinutes': r.everyMinutes,
      'untilMinutes': r.untilMinutes,
      'note': r.note,
      'atMost': r.atMost,
      'spans': _spans(r.spans),
    },
    LogHabit() => <String, Object?>{
      't': 'LogHabit',
      'habit': r.habit,
      'amount': r.amount,
      'spans': _spans(r.spans),
    },
    ChangeHabit() => <String, Object?>{
      't': 'ChangeHabit',
      'habit': r.habit,
      'note': r.note,
      'goal': r.goal,
      'atMostChange': r.atMostChange,
      'clearNote': r.clearNote,
      'spans': _spans(r.spans),
    },
    StartTimer() => <String, Object?>{
      't': 'StartTimer',
      'length': r.length.inMicroseconds,
      'name': r.name,
      'spans': _spans(r.spans),
    },
    ChangeTimer() => <String, Object?>{
      't': 'ChangeTimer',
      'kind': r.kind.name,
      'name': r.name,
      'all': r.all,
      'amount': r.amount.inMicroseconds,
      'spans': _spans(r.spans),
    },
    TimerQuestion() => <String, Object?>{
      't': 'TimerQuestion',
      'name': r.name,
      'spans': _spans(r.spans),
    },
    AddWish() => <String, Object?>{
      't': 'AddWish',
      'name': r.name,
      'priceMinor': r.priceMinor,
      'months': r.months,
      'monthlyMinor': r.monthlyMinor,
      'spans': _spans(r.spans),
    },
    WishMoney() => <String, Object?>{
      't': 'WishMoney',
      'name': r.name,
      'amountMinor': r.amountMinor,
      'back': r.back,
      'spans': _spans(r.spans),
    },
    WishQuestion() => <String, Object?>{
      't': 'WishQuestion',
      'name': r.name,
      'spans': _spans(r.spans),
    },
    ListItems() => <String, Object?>{
      't': 'ListItems',
      'kind': r.kind.name,
      'day': r.day,
      'endDay': r.endDay,
    },
    HabitQuestion() => <String, Object?>{
      't': 'HabitQuestion',
      'habit': r.habit,
      'kind': r.kind.name,
    },
    CompleteTask() => <String, Object?>{
      't': 'CompleteTask',
      'words': r.words,
      'refersBack': r.refersBack,
      'spans': _spans(r.spans),
    },
    ChangeTask() => <String, Object?>{
      't': 'ChangeTask',
      'words': r.words,
      'day': r.day == null ? null : _encodeDate(r.day!),
      'time': _time(r.time),
      'title': r.title,
      'leadMinutes': r.leadMinutes,
      'timeUnclear': r.timeUnclear,
      'shiftMinutes': r.shiftMinutes,
      'group': r.group,
      'spans': _spans(r.spans),
    },
    CreateGroup() => <String, Object?>{
      't': 'CreateGroup',
      'name': r.name,
      'spans': _spans(r.spans),
    },
    DeleteTask() => <String, Object?>{
      't': 'DeleteTask',
      'words': r.words,
      'spans': _spans(r.spans),
    },
    DeleteLast() => <String, Object?>{
      't': 'DeleteLast',
      'spans': _spans(r.spans),
    },
    UndoLast() => <String, Object?>{'t': 'UndoLast', 'spans': _spans(r.spans)},
    NeedsTitle() => <String, Object?>{
      't': 'NeedsTitle',
      'day': _encodeDate(r.day),
      'time': _time(r.time),
      'spans': _spans(r.spans),
    },
    AddMeal() => <String, Object?>{
      't': 'AddMeal',
      'items': <Map<String, Object?>>[
        for (final item in r.items)
          <String, Object?>{
            'name': item.name,
            'quantity': item.quantity,
            'kcal': item.kcal,
            'protein': item.protein,
            'carbs': item.carbs,
            'fat': item.fat,
            'estimated': item.estimated,
          },
      ],
      'mealType': r.mealType.name,
      'spans': _spans(r.spans),
    },
    AddSpending() => _money('AddSpending', r),
    AddIncome() => _money('AddIncome', r),
    RememberFact() => <String, Object?>{
      't': 'RememberFact',
      'text': r.text,
      'topic': r.topic.name,
      'spans': _spans(r.spans),
    },
    ForgetFact() => <String, Object?>{
      't': 'ForgetFact',
      'text': r.text,
      'spans': _spans(r.spans),
    },
    ListFacts() => <String, Object?>{
      't': 'ListFacts',
      'spans': _spans(r.spans),
    },
    RefusedSecret() => <String, Object?>{
      't': 'RefusedSecret',
      'kind': r.kind.name,
    },
    Question() => <String, Object?>{
      't': 'Question',
      'kind': r.kind.name,
      'advice': r.advice,
      'spans': _spans(r.spans),
    },
    SmallTalk() => <String, Object?>{
      't': 'SmallTalk',
      'kind': r.kind.name,
      'spans': _spans(r.spans),
    },
    Several() => <String, Object?>{
      't': 'Several',
      'results': <Map<String, Object?>>[
        for (final child in r.results) encodeLocalResult(child),
      ],
      'spans': _spans(r.spans),
    },
    NotUnderstood() => <String, Object?>{
      't': 'NotUnderstood',
      'suggestion': r.suggestion,
      'asks': r.asks,
      'spans': _spans(r.spans),
    },
  };
}

Map<String, Object?> _money(String type, MoneyResult r) => <String, Object?>{
  't': type,
  'amountMinorUnits': r.amountMinorUnits,
  'category': r.category,
  'note': r.note,
  'day': _encodeDate(r.day),
  'currency': r.currency,
  'spans': _spans(r.spans),
};

LocalAgentResult decodeLocalResult(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  return switch (m['t'] as String) {
    'AddTask' => AddTask(
      title: m['title'] as String,
      day: _decodeDate(m['day']),
      time: _decodeTime(m['time']),
      leadMinutes: (m['leadMinutes'] as num).toInt(),
      repeat: _decodeRepeat(m['repeat']),
      group: _optString(m['group']),
      basis: TaskBasis.values.byName(m['basis'] as String),
      spans: _decodeSpans(m['spans']),
    ),
    'AddHabit' => AddHabit(
      name: m['name'] as String,
      kind: HabitKind.values.byName(m['kind'] as String),
      goal: (m['goal'] as num).toDouble(),
      unit: m['unit'] as String,
      repeat: _decodeRepeat(m['repeat']),
      time: _decodeTime(m['time']),
      everyMinutes: _optInt(m['everyMinutes']),
      untilMinutes: _optInt(m['untilMinutes']),
      note: m['note'] as String,
      atMost: m['atMost'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    'LogHabit' => LogHabit(
      habit: m['habit'] as String,
      amount: (m['amount'] as num).toDouble(),
      spans: _decodeSpans(m['spans']),
    ),
    'ChangeHabit' => ChangeHabit(
      habit: m['habit'] as String,
      note: m['note'] as String,
      goal: (m['goal'] as num).toDouble(),
      atMostChange: m['atMostChange'] as String,
      clearNote: m['clearNote'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    'StartTimer' => StartTimer(
      length: Duration(microseconds: (m['length'] as num).toInt()),
      name: m['name'] as String,
      spans: _decodeSpans(m['spans']),
    ),
    'ChangeTimer' => ChangeTimer(
      kind: TimerChangeKind.values.byName(m['kind'] as String),
      name: _optString(m['name']),
      all: m['all'] as bool,
      amount: Duration(microseconds: (m['amount'] as num).toInt()),
      spans: _decodeSpans(m['spans']),
    ),
    'TimerQuestion' => TimerQuestion(
      name: _optString(m['name']),
      spans: _decodeSpans(m['spans']),
    ),
    'AddWish' => AddWish(
      name: m['name'] as String,
      priceMinor: _optInt(m['priceMinor']),
      months: _optInt(m['months']),
      monthlyMinor: _optInt(m['monthlyMinor']),
      spans: _decodeSpans(m['spans']),
    ),
    'WishMoney' => WishMoney(
      name: m['name'] as String,
      amountMinor: (m['amountMinor'] as num).toInt(),
      back: m['back'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    'WishQuestion' => WishQuestion(
      name: _optString(m['name']),
      spans: _decodeSpans(m['spans']),
    ),
    'ListItems' => ListItems(
      kind: ListKind.values.byName(m['kind'] as String),
      day: m['day'] as String,
      endDay: _optString(m['endDay']),
    ),
    'HabitQuestion' => HabitQuestion(
      habit: m['habit'] as String,
      kind: HabitQuestionKind.values.byName(m['kind'] as String),
    ),
    'CompleteTask' => CompleteTask(
      words: m['words'] as String,
      refersBack: m['refersBack'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    'ChangeTask' => ChangeTask(
      words: m['words'] as String,
      day: m['day'] == null ? null : _decodeDate(m['day']),
      time: _decodeTime(m['time']),
      title: _optString(m['title']),
      leadMinutes: _optInt(m['leadMinutes']),
      timeUnclear: m['timeUnclear'] as bool,
      shiftMinutes: _optInt(m['shiftMinutes']),
      group: _optString(m['group']),
      spans: _decodeSpans(m['spans']),
    ),
    'CreateGroup' => CreateGroup(
      name: m['name'] as String,
      spans: _decodeSpans(m['spans']),
    ),
    'DeleteTask' => DeleteTask(
      words: m['words'] as String,
      spans: _decodeSpans(m['spans']),
    ),
    'DeleteLast' => DeleteLast(spans: _decodeSpans(m['spans'])),
    'UndoLast' => UndoLast(spans: _decodeSpans(m['spans'])),
    'NeedsTitle' => NeedsTitle(
      day: _decodeDate(m['day']),
      time: _decodeTime(m['time']),
      spans: _decodeSpans(m['spans']),
    ),
    'AddMeal' => AddMeal(
      items: <MealItem>[
        for (final item in (m['items'] as List))
          MealItem(
            name: (item as Map)['name'] as String,
            quantity: (item['quantity'] as num).toDouble(),
            kcal: _optDouble(item['kcal']),
            protein: _optDouble(item['protein']),
            carbs: _optDouble(item['carbs']),
            fat: _optDouble(item['fat']),
            // Left out by versions before 0.1.23.
            estimated: item['estimated'] == true,
          ),
      ],
      mealType: MealType.values.byName(m['mealType'] as String),
      spans: _decodeSpans(m['spans']),
    ),
    'AddSpending' => _decodeMoney(m, income: false),
    'AddIncome' => _decodeMoney(m, income: true),
    'RememberFact' => RememberFact(
      text: m['text'] as String,
      topic: FactTopic.values.byName(m['topic'] as String),
      spans: _decodeSpans(m['spans']),
    ),
    'ForgetFact' => ForgetFact(
      text: m['text'] as String,
      spans: _decodeSpans(m['spans']),
    ),
    'ListFacts' => ListFacts(spans: _decodeSpans(m['spans'])),
    'RefusedSecret' => RefusedSecret(
      kind: SecretKind.values.byName(m['kind'] as String),
    ),
    'Question' => Question(
      kind: QuestionKind.values.byName(m['kind'] as String),
      advice: m['advice'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    'SmallTalk' => SmallTalk(
      kind: SmallTalkKind.values.byName(m['kind'] as String),
      spans: _decodeSpans(m['spans']),
    ),
    'Several' => Several(
      results: <LocalAgentResult>[
        for (final child in (m['results'] as List)) decodeLocalResult(child),
      ],
      spans: _decodeSpans(m['spans']),
    ),
    'NotUnderstood' => NotUnderstood(
      suggestion: m['suggestion'] as String,
      asks: m['asks'] as bool,
      spans: _decodeSpans(m['spans']),
    ),
    final other => throw FormatException('Unknown result $other'),
  };
}

MoneyResult _decodeMoney(Map<String, Object?> m, {required bool income}) {
  final amount = (m['amountMinorUnits'] as num).toInt();
  final category = m['category'] as String;
  final note = m['note'] as String;
  final day = _decodeDate(m['day']);
  final currency = m['currency'] as String;
  final spans = _decodeSpans(m['spans']);
  if (income) {
    return AddIncome(
      amountMinorUnits: amount,
      category: category,
      note: note,
      day: day,
      currency: currency,
      spans: spans,
    );
  }
  return AddSpending(
    amountMinorUnits: amount,
    category: category,
    note: note,
    day: day,
    currency: currency,
    spans: spans,
  );
}

// ---------------------------------------------------------------------------
// AI requests and answers

Map<String, Object?> encodeAiRequest(AiRequest r) => <String, Object?>{
  'text': r.text,
  'today': _encodeDate(r.today),
  'timeZone': r.timeZone,
  'currency': r.currency,
  'memoryFacts': r.memoryFacts,
  'recent': r.recent,
  'now': r.now == null ? null : _encodeDate(r.now!),
  'data': <String, Object?>{
    'tasks': r.data.tasks,
    'habits': r.data.habits,
    'habitLines': r.data.habitLines,
    'habitHistory': r.data.habitHistory,
    'pastDays': r.data.pastDays,
    'foodToday': r.data.foodToday,
    'foodBefore': r.data.foodBefore,
    'foodGoals': r.data.foodGoals,
    'spendingThisMonth': r.data.spendingThisMonth,
    'groups': r.data.groups,
    'timerLines': r.data.timerLines,
    'wishLines': r.data.wishLines,
  },
};

AiRequest decodeAiRequest(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  final data = (m['data'] as Map).cast<String, Object?>();
  return AiRequest(
    text: m['text'] as String,
    today: _decodeDate(m['today']),
    timeZone: m['timeZone'] as String,
    currency: m['currency'] as String,
    memoryFacts: _strings(m['memoryFacts']),
    recent: _strings(m['recent']),
    now: m['now'] == null ? null : _decodeDate(m['now']),
    data: AiAppData(
      tasks: _strings(data['tasks']),
      habits: _strings(data['habits']),
      habitLines: _strings(data['habitLines']),
      habitHistory: _strings(data['habitHistory']),
      pastDays: _strings(data['pastDays']),
      foodToday: _strings(data['foodToday']),
      foodBefore: _strings(data['foodBefore']),
      foodGoals: _strings(data['foodGoals']),
      spendingThisMonth: _strings(data['spendingThisMonth']),
      groups: _strings(data['groups']),
      timerLines: _strings(data['timerLines']),
      wishLines: _strings(data['wishLines']),
    ),
  );
}

Map<String, Object?> encodeAiUnderstanding(AiUnderstanding u) =>
    <String, Object?>{
      'text': u.text,
      'result': u.result == null ? null : encodeLocalResult(u.result!),
      'hasQuestion': u.hasQuestion,
      'suggestions': u.suggestions,
    };

AiUnderstanding decodeAiUnderstanding(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  return AiUnderstanding(
    text: m['text'] as String,
    result: m['result'] == null ? null : decodeLocalResult(m['result']),
    hasQuestion: m['hasQuestion'] as bool,
    suggestions: _strings(m['suggestions']),
  );
}

Map<String, Object?> encodePhotoReading(PhotoReading r) => switch (r) {
  PhotoFood() => <String, Object?>{
    't': 'PhotoFood',
    'meal': encodeLocalResult(r.meal),
    'portion': r.portion,
    'confidence': r.confidence,
  },
  PhotoReceipt() => <String, Object?>{
    't': 'PhotoReceipt',
    'spending': encodeLocalResult(r.spending),
    'merchant': r.merchant,
  },
  PhotoUnrecognised() => <String, Object?>{
    't': 'PhotoUnrecognised',
    'text': r.text,
  },
};

PhotoReading decodePhotoReading(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  return switch (m['t'] as String) {
    'PhotoFood' => PhotoFood(
      meal: decodeLocalResult(m['meal']) as AddMeal,
      portion: m['portion'] as String,
      confidence: (m['confidence'] as num).toDouble(),
    ),
    'PhotoReceipt' => PhotoReceipt(
      spending: decodeLocalResult(m['spending']) as AddSpending,
      merchant: m['merchant'] as String,
    ),
    'PhotoUnrecognised' => PhotoUnrecognised(m['text'] as String),
    final other => throw FormatException('Unknown photo reading $other'),
  };
}

Map<String, Object?> _outcomeCommon(String type, RemoteOutcome<Object?> o) {
  return switch (o) {
    RemoteAnswered(:final service, :final value) => <String, Object?>{
      't': 'answered',
      'service': service.name,
      'value': value,
    },
    RemoteRefused(:final service) => <String, Object?>{
      't': 'refused',
      'service': service.name,
    },
    RemoteUnavailable(
      :final reason,
      :final message,
      :final service,
      :final keyRefused,
    ) =>
      <String, Object?>{
        't': 'unavailable',
        'reason': reason.name,
        'message': message,
        'service': service?.name,
        'keyRefused': keyRefused,
      },
    RemoteCancelled() => <String, Object?>{'t': 'cancelled'},
  };
}

Map<String, Object?> encodeUnderstandingOutcome(
  RemoteOutcome<AiUnderstanding> o,
) {
  final m = _outcomeCommon('understanding', o);
  if (o is RemoteAnswered<AiUnderstanding>) {
    m['value'] = encodeAiUnderstanding(o.value);
  }
  return m;
}

RemoteOutcome<AiUnderstanding> decodeUnderstandingOutcome(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  return switch (m['t'] as String) {
    'answered' => RemoteAnswered<AiUnderstanding>(
      AiService.values.byName(m['service'] as String),
      decodeAiUnderstanding(m['value']),
    ),
    'refused' => RemoteRefused<AiUnderstanding>(
      AiService.values.byName(m['service'] as String),
    ),
    'unavailable' => RemoteUnavailable<AiUnderstanding>(
      RemoteUnavailableReason.values.byName(m['reason'] as String),
      m['message'] as String,
      service: m['service'] == null
          ? null
          : AiService.values.byName(m['service'] as String),
      keyRefused: m['keyRefused'] as bool,
    ),
    'cancelled' => const RemoteCancelled<AiUnderstanding>(),
    final other => throw FormatException('Unknown outcome $other'),
  };
}

Map<String, Object?> encodePhotoOutcome(RemoteOutcome<PhotoReading> o) {
  final m = _outcomeCommon('photo', o);
  if (o is RemoteAnswered<PhotoReading>) {
    m['value'] = encodePhotoReading(o.value);
  }
  return m;
}

RemoteOutcome<PhotoReading> decodePhotoOutcome(Object? raw) {
  final m = (raw as Map).cast<String, Object?>();
  return switch (m['t'] as String) {
    'answered' => RemoteAnswered<PhotoReading>(
      AiService.values.byName(m['service'] as String),
      decodePhotoReading(m['value']),
    ),
    'refused' => RemoteRefused<PhotoReading>(
      AiService.values.byName(m['service'] as String),
    ),
    'unavailable' => RemoteUnavailable<PhotoReading>(
      RemoteUnavailableReason.values.byName(m['reason'] as String),
      m['message'] as String,
      service: m['service'] == null
          ? null
          : AiService.values.byName(m['service'] as String),
      keyRefused: m['keyRefused'] as bool,
    ),
    'cancelled' => const RemoteCancelled<PhotoReading>(),
    final other => throw FormatException('Unknown outcome $other'),
  };
}
