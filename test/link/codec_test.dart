import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/src/ai_agent.dart';
import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/link/link_codec.dart';
import 'package:flutter_test/flutter_test.dart';

String _source(String path) => File(path).readAsStringSync();

/// The names of a class's constructor parameters, read from its source. A
/// field added there without a codec change fails the tests below.
Set<String> constructorParams(String source, String className) {
  final RegExp classPattern = RegExp(
    '(?:sealed |final |abstract |base |interface )*class $className\\b',
  );
  final RegExpMatch? classMatch = classPattern.firstMatch(source);
  if (classMatch == null) fail('class $className not found');
  final String tail = source.substring(classMatch.end);
  final RegExpMatch? ctorMatch = RegExp('(?:const )?$className\\(')
      .firstMatch(tail);
  if (ctorMatch == null) fail('constructor for $className not found');
  final int open = ctorMatch.end - 1;
  int depth = 0;
  int close = -1;
  for (int i = open; i < tail.length; i++) {
    final String ch = tail[i];
    if (ch == '(') depth++;
    if (ch == ')') {
      depth--;
      if (depth == 0) {
        close = i;
        break;
      }
    }
  }
  if (close < 0) fail('unterminated constructor for $className');
  final String text = tail.substring(open + 1, close);

  final List<String> parts = <String>[];
  final StringBuffer current = StringBuffer();
  int nesting = 0;
  for (int i = 0; i < text.length; i++) {
    final String ch = text[i];
    if (ch == '(' || ch == '[') nesting++;
    if (ch == ')' || ch == ']') nesting--;
    if (ch == ',' && nesting == 0) {
      parts.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  parts.add(current.toString());

  final Set<String> names = <String>{};
  for (String part in parts) {
    // The braces of a named parameter list are not a separator.
    part = part.replaceAll('{', '').replaceAll('}', '').trim();
    if (part.isEmpty) continue;
    // Drop a default value.
    final int eq = part.indexOf('=');
    final String head = (eq < 0 ? part : part.substring(0, eq)).trim();
    final RegExpMatch? name = RegExp(r'([A-Za-z_][A-Za-z0-9_]*)$')
        .firstMatch(head);
    if (name != null) names.add(name.group(1)!);
  }
  return names;
}

Set<String> keysOf(Map<String, Object?> map) =>
    map.keys.where((String k) => k != 't').toSet();

void main() {
  group('the value codec', () {
    Object? viaJson(Object? value) =>
        linkDecodeValue(jsonDecode(jsonEncode(linkEncodeValue(value))));

    test('keeps every primitive and nested list', () {
      final Object? value = <Object?>[
        null,
        true,
        false,
        'text',
        4,
        -17,
        0.5,
        3.0,
        -0.0,
        <Object?>[
          'a',
          <Object?>[1, 2, 3],
        ],
      ];
      final List<Object?> back = viaJson(value)! as List<Object?>;
      expect(back[0], isNull);
      expect(back[1], isTrue);
      expect(back[2], isFalse);
      expect(back[3], 'text');
      expect(back[4], 4);
      expect(back[5], -17);
      expect(back[6], 0.5);
      expect(back[7], isA<double>());
      expect(back[7], 3.0);
      expect(back[8], isA<double>());
      expect(back[8], -0.0);
      expect(back[9], <Object?>[
        'a',
        <Object?>[1, 2, 3],
      ]);
    });

    test('whole doubles stay doubles and know their type', () {
      final Object? encoded = linkEncodeValue(2.0);
      expect(encoded, <String, Object?>{r'$d': '2.0'});
      final Object? back = linkDecodeValue(jsonDecode(jsonEncode(encoded)));
      expect(back, isA<double>());
      expect(back, 2.0);
    });

    test('large integers keep their exact value', () {
      const int big = 9007199254740993;
      final Object? encoded = linkEncodeValue(big);
      expect(encoded, <String, Object?>{r'$i': '9007199254740993'});
      final Object? back = linkDecodeValue(jsonDecode(jsonEncode(encoded)));
      expect(back, big);
      expect(back, isA<int>());
      expect(linkDecodeValue(linkEncodeValue(-big)), -big);
      expect(linkEncodeValue(9007199254740991), 9007199254740991);
    });

    test('BigInt keeps every digit', () {
      final BigInt value = BigInt.parse('123456789012345678901234567890');
      final Object? encoded = linkEncodeValue(value);
      expect(encoded, <String, Object?>{r'$big': value.toString()});
      expect(linkDecodeValue(jsonDecode(jsonEncode(encoded))), value);
    });

    test('byte lists travel as base64 maps and come back as bytes', () {
      final Uint8List bytes = Uint8List.fromList(<int>[0, 1, 2, 250, 255]);
      final Object? encoded = linkEncodeValue(bytes);
      final Map<Object?, Object?> map = encoded! as Map<Object?, Object?>;
      expect(map.keys, <Object?>[r'$b']);
      expect(map[r'$b'], base64Encode(bytes));
      final Object? back = linkDecodeValue(jsonDecode(jsonEncode(encoded)));
      expect(back, isA<Uint8List>());
      expect(back, bytes);
    });

    test('drift messages survive a whole round trip', () {
      final Object? message = <Object?>[
        0,
        1,
        <Object?>[
          3,
          2,
          'SELECT ?',
          <Object?>[
            5,
            1.5,
            3.0,
            'x',
            null,
            true,
            <int>[1, 2, 3],
            <int>[0, 255],
          ],
          null,
        ],
      ];
      final Object? back = linkDecodeValue(
        jsonDecode(jsonEncode(linkEncodeValue(message))),
      );
      expect(back, message);
    });

    test('an unknown value is refused', () {
      expect(() => linkEncodeValue(Object()), throwsFormatException);
    });
  });

  group('AI codecs', () {
    final AgentSpans spans = AgentSpans(
      title: AgentSpan(0, 4),
      time: AgentSpan(5, 9),
      amount: AgentSpan(10, 14),
    );

    final Map<String, LocalAgentResult> results = <String, LocalAgentResult>{
      'AddTask': AddTask(
        title: 'Study',
        day: DateTime(2026, 12, 24),
        time: LocalTime(9, 30),
        leadMinutes: 15,
        repeat: TaskRepeat.weekly(<int>{1, 3, 5}),
        group: 'School',
        basis: TaskBasis.dayOnly,
        spans: spans,
      ),
      'AddHabit': AddHabit(
        name: 'Water',
        kind: HabitKind.count,
        goal: 8,
        unit: 'glasses',
        repeat: TaskRepeat.daily(),
        time: LocalTime(8, 0),
        everyMinutes: 90,
        untilMinutes: 1200,
        note: 'after meals',
        atMost: true,
        spans: spans,
      ),
      'LogHabit': LogHabit(habit: 'Coffee', amount: 2.5, spans: spans),
      'ChangeHabit': ChangeHabit(
        habit: 'Coffee',
        note: 'less',
        goal: 2,
        atMostChange: 'at_most',
        clearNote: true,
        spans: spans,
      ),
      'StartTimer': StartTimer(
        length: const Duration(minutes: 5),
        name: 'Tea',
        spans: spans,
      ),
      'ChangeTimer': ChangeTimer(
        kind: TimerChangeKind.addTime,
        name: 'Tea',
        all: true,
        amount: const Duration(seconds: 60),
        spans: spans,
      ),
      'TimerQuestion': TimerQuestion(name: 'Tea', spans: spans),
      'AddWish': AddWish(
        name: 'Phone',
        priceMinor: 5000000,
        months: 10,
        monthlyMinor: 500000,
        spans: spans,
      ),
      'WishMoney': WishMoney(
        name: 'Phone',
        amountMinor: 100000,
        back: true,
        spans: spans,
      ),
      'WishQuestion': WishQuestion(name: 'Phone', spans: spans),
      'ListItems': ListItems(
        kind: ListKind.spending,
        day: '2026-12-01',
        endDay: '2026-12-24',
      ),
      'HabitQuestion': HabitQuestion(
        habit: 'Coffee',
        kind: HabitQuestionKind.over,
      ),
      'CompleteTask': CompleteTask(
        words: 'study',
        refersBack: true,
        spans: spans,
      ),
      'ChangeTask': ChangeTask(
        words: 'study',
        day: DateTime(2026, 12, 25),
        time: LocalTime(7, 15),
        title: 'Read',
        leadMinutes: 5,
        timeUnclear: true,
        shiftMinutes: -30,
        group: 'School',
        spans: spans,
      ),
      'CreateGroup': CreateGroup(name: 'School', spans: spans),
      'DeleteTask': DeleteTask(words: 'study', spans: spans),
      'DeleteLast': DeleteLast(spans: spans),
      'UndoLast': UndoLast(spans: spans),
      'NeedsTitle': NeedsTitle(
        day: DateTime(2026, 12, 24),
        time: LocalTime(20, 0),
        spans: spans,
      ),
      'AddMeal': AddMeal(
        items: <MealItem>[
          const MealItem(
            name: 'Rice',
            quantity: 1.5,
            kcal: 300,
            protein: 6,
            carbs: 65,
            fat: 1,
          ),
          const MealItem(name: 'Mystery'),
        ],
        mealType: MealType.lunch,
        spans: spans,
      ),
      'AddSpending': AddSpending(
        amountMinorUnits: 1250,
        category: 'Food',
        note: 'lunch',
        day: DateTime(2026, 12, 24),
        currency: 'Rs',
        spans: spans,
      ),
      'AddIncome': AddIncome(
        amountMinorUnits: 900000,
        category: 'Salary',
        note: 'December',
        day: DateTime(2026, 12, 1),
        currency: 'Rs',
        spans: spans,
      ),
      'RememberFact': RememberFact(
        text: 'Tea in the morning',
        topic: FactTopic.routine,
        spans: spans,
      ),
      'ForgetFact': ForgetFact(text: 'Tea', spans: spans),
      'ListFacts': ListFacts(spans: spans),
      'RefusedSecret': RefusedSecret(kind: SecretKind.apiKey),
      'Question': Question(
        kind: QuestionKind.foodLeft,
        advice: true,
        spans: spans,
      ),
      'SmallTalk': SmallTalk(kind: SmallTalkKind.thanks, spans: spans),
      'Several': Several(
        results: <LocalAgentResult>[
          CreateGroup(name: 'One'),
          AddTask(title: 'Two', day: DateTime(2026, 12, 24)),
        ],
        spans: spans,
      ),
      'NotUnderstood': NotUnderstood(
        suggestion: 'Say what?',
        asks: true,
        spans: spans,
      ),
    };

    test('every LocalAgentResult subclass and field comes back', () {
      for (final MapEntry<String, LocalAgentResult> entry in results.entries) {
        final Object? encoded = encodeLocalResult(entry.value);
        final Object? throughJson = jsonDecode(jsonEncode(encoded));
        final LocalAgentResult back = decodeLocalResult(throughJson);
        expect(
          encodeLocalResult(back),
          encoded,
          reason: 'round trip of ${entry.key}',
        );
        expect(
          (encoded as Map<String, Object?>)['t'],
          entry.key,
          reason: 'tag of ${entry.key}',
        );
      }
    });

    test('every result codec keeps every constructor field', () {
      final String source = _source('lib/agent/local/src/models.dart');
      for (final MapEntry<String, LocalAgentResult> entry in results.entries) {
        final Set<String> params = constructorParams(source, entry.key);
        final Set<String> encoded = keysOf(
          (encodeLocalResult(entry.value) as Map).cast<String, Object?>(),
        );
        expect(encoded, params, reason: '${entry.key} codec fields');
      }
    });

    test('AiRequest and AiAppData keep every field', () {
      final AiRequest request = AiRequest(
        text: 'hello',
        today: DateTime(2026, 12, 24),
        timeZone: 'Asia/Kolkata',
        currency: 'Rs',
        memoryFacts: const <String>['one'],
        recent: const <String>['two'],
        now: DateTime.utc(2026, 12, 24, 4, 30),
        data: const AiAppData(
          tasks: <String>['t'],
          habits: <String>['h'],
          habitLines: <String>['hl'],
          habitHistory: <String>['hh'],
          pastDays: <String>['pd'],
          foodToday: <String>['f'],
          foodBefore: <String>['fb'],
          foodGoals: <String>['fg'],
          spendingThisMonth: <String>['s'],
          groups: <String>['g'],
          timerLines: <String>['ti'],
          wishLines: <String>['w'],
        ),
      );
      final Object? encoded = jsonDecode(jsonEncode(encodeAiRequest(request)));
      final AiRequest back = decodeAiRequest(encoded);
      expect(encodeAiRequest(back), encodeAiRequest(request));

      final String source = _source('lib/agent/remote/src/ai_common.dart');
      expect(
        keysOf((encoded as Map).cast<String, Object?>()),
        constructorParams(source, 'AiRequest'),
      );
      expect(
        keysOf(((encoded['data'] as Map).cast<String, Object?>())),
        constructorParams(source, 'AiAppData'),
      );
    });

    test('missing habit history and past days decode to empty lists', () {
      final Map<String, Object?> encoded = encodeAiRequest(
        AiRequest(
          text: 'hello',
          today: DateTime(2026, 12, 24),
          timeZone: 'UTC',
          data: const AiAppData(habits: <String>['Water']),
        ),
      );
      final Map<String, Object?> data = (encoded['data'] as Map)
          .cast<String, Object?>();
      data.remove('habitHistory');
      data.remove('pastDays');

      final AiRequest back = decodeAiRequest(encoded);

      expect(back.data.habitHistory, isEmpty);
      expect(back.data.pastDays, isEmpty);
    });

    test('AiUnderstanding keeps every field', () {
      final AiUnderstanding value = AiUnderstanding(
        text: 'answer',
        result: results['AddTask'],
        hasQuestion: true,
        suggestions: const <String>['yes', 'no'],
      );
      final Object? encoded = jsonDecode(
        jsonEncode(encodeAiUnderstanding(value)),
      );
      final AiUnderstanding back = decodeAiUnderstanding(encoded);
      expect(encodeAiUnderstanding(back), encodeAiUnderstanding(value));
      final String source = _source('lib/agent/remote/src/ai_common.dart');
      expect(
        keysOf((encoded as Map).cast<String, Object?>()),
        constructorParams(source, 'AiUnderstanding'),
      );
    });

    test('every PhotoReading subclass keeps every field', () {
      final List<PhotoReading> readings = <PhotoReading>[
        PhotoFood(
          meal: results['AddMeal']! as AddMeal,
          portion: 'one plate',
          confidence: 0.75,
        ),
        PhotoReceipt(
          spending: results['AddSpending']! as AddSpending,
          merchant: 'Cafe',
        ),
        const PhotoUnrecognised('nothing here'),
      ];
      for (final PhotoReading reading in readings) {
        final Object? encoded = jsonDecode(
          jsonEncode(encodePhotoReading(reading)),
        );
        expect(
          encodePhotoReading(decodePhotoReading(encoded)),
          encodePhotoReading(reading),
        );
      }
      final String source = _source('lib/agent/remote/src/ai_common.dart');
      for (final PhotoReading reading in readings) {
        final String type = reading.runtimeType.toString();
        final Object? encoded = encodePhotoReading(reading);
        expect(
          keysOf((encoded as Map).cast<String, Object?>()),
          constructorParams(source, type),
          reason: '$type codec fields',
        );
      }
    });

    test('every RemoteOutcome subclass keeps every field', () {
      final List<RemoteOutcome<AiUnderstanding>> outcomes =
          <RemoteOutcome<AiUnderstanding>>[
            const RemoteAnswered<AiUnderstanding>(
              AiService.openai,
              AiUnderstanding(text: 'yes'),
            ),
            const RemoteRefused<AiUnderstanding>(AiService.gemini),
            const RemoteUnavailable<AiUnderstanding>(
              RemoteUnavailableReason.allKeysFailed,
              'None worked.',
              service: AiService.claude,
              keyRefused: true,
            ),
            const RemoteCancelled<AiUnderstanding>(),
          ];
      for (final RemoteOutcome<AiUnderstanding> outcome in outcomes) {
        final Object? encoded = jsonDecode(
          jsonEncode(encodeUnderstandingOutcome(outcome)),
        );
        final RemoteOutcome<AiUnderstanding> back = decodeUnderstandingOutcome(
          encoded,
        );
        expect(
          encodeUnderstandingOutcome(back),
          encodeUnderstandingOutcome(outcome),
        );
      }

      final List<RemoteOutcome<PhotoReading>> photoOutcomes =
          <RemoteOutcome<PhotoReading>>[
            const RemoteAnswered<PhotoReading>(
              AiService.own,
              PhotoUnrecognised('no'),
            ),
            const RemoteRefused<PhotoReading>(AiService.claude),
            const RemoteUnavailable<PhotoReading>(
              RemoteUnavailableReason.timeout,
              'Too slow.',
              service: AiService.own,
              keyRefused: false,
            ),
            const RemoteCancelled<PhotoReading>(),
          ];
      for (final RemoteOutcome<PhotoReading> outcome in photoOutcomes) {
        final Object? encoded = jsonDecode(
          jsonEncode(encodePhotoOutcome(outcome)),
        );
        expect(
          encodePhotoOutcome(decodePhotoOutcome(encoded)),
          encodePhotoOutcome(outcome),
        );
      }

      final String source = _source('lib/agent/remote/src/ai_agent.dart');
      final Map<String, RemoteOutcome<Object?>> byType =
          <String, RemoteOutcome<Object?>>{
            'RemoteAnswered': const RemoteAnswered<Object?>(
              AiService.claude,
              null,
            ),
            'RemoteRefused': const RemoteRefused<Object?>(AiService.claude),
            'RemoteUnavailable': const RemoteUnavailable<Object?>(
              RemoteUnavailableReason.failed,
              'x',
            ),
            'RemoteCancelled': const RemoteCancelled<Object?>(),
          };
      for (final MapEntry<String, RemoteOutcome<Object?>> entry
          in byType.entries) {
        final Map<String, Object?> encoded = _outcomeKeys(entry.value);
        expect(
          keysOf(encoded),
          constructorParams(source, entry.key),
          reason: '${entry.key} codec fields',
        );
      }
    });
  });
}

Map<String, Object?> _outcomeKeys(RemoteOutcome<Object?> outcome) {
  // The common part of every outcome codec, without a typed value.
  return switch (outcome) {
    RemoteAnswered(:final service) => <String, Object?>{
      't': 'answered',
      'service': service.name,
      'value': null,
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
