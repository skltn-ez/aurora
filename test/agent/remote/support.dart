import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

/// A fake key for tests only. It must never appear in any error, log or URL.
const String kFakeKey = 'FAKEKEY-9f8e7d6c5b4a3210';

final DateTime kToday = DateTime(2026, 12, 22);

typedef Reply = FutureOr<http.Response> Function(http.Request request);

/// Keeps secrets in memory instead of secure storage.
final class MemorySecretStore implements SecretStore {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Answers requests in order and records each one.
final class Script {
  Script(List<Reply> replies) : _replies = List<Reply>.of(replies);

  final List<Reply> _replies;
  final List<http.Request> requests = <http.Request>[];

  http.Client get client => MockClient((http.Request request) async {
    requests.add(request);
    if (_replies.isEmpty) {
      throw StateError(
        'No scripted reply for ${request.method} ${request.url.path}',
      );
    }
    return _replies.removeAt(0)(request);
  });
}

AiTransport transportFor(
  http.Client client, {
  Duration timeout = const Duration(seconds: 5),
  int maxResponseBytes = 2 * 1024 * 1024,
  List<Duration>? slept,
  DateTime Function()? clock,
}) => AiTransport(
  client: client,
  timeout: timeout,
  maxResponseBytes: maxResponseBytes,
  sleep: (Duration d) async => slept?.add(d),
  clock: clock,
);

http.Response jsonReply(
  Object body, {
  int status = 200,
  Map<String, String> headers = const <String, String>{},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json', ...headers},
);

/// A success body whose answer text is [text], in the service's own shape.
Map<String, Object?> textBody(AiService service, String text) =>
    switch (service) {
      AiService.claude => <String, Object?>{
        'stop_reason': 'end_turn',
        'content': <Object?>[
          <String, Object?>{'type': 'text', 'text': text},
        ],
      },
      AiService.openai => <String, Object?>{
        'status': 'completed',
        'output': <Object?>[
          <String, Object?>{
            'type': 'message',
            'content': <Object?>[
              <String, Object?>{'type': 'output_text', 'text': text},
            ],
          },
        ],
      },
      AiService.gemini => <String, Object?>{
        'candidates': <Object?>[
          <String, Object?>{
            'finishReason': 'STOP',
            'content': <String, Object?>{
              'parts': <Object?>[
                <String, Object?>{'text': text},
              ],
            },
          },
        ],
      },
      AiService.own => <String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'finish_reason': 'stop',
            'message': <String, Object?>{'content': text},
          },
        ],
      },
    };

Map<String, Object?> refusalBody(AiService service) => switch (service) {
  AiService.claude => <String, Object?>{
    'stop_reason': 'refusal',
    'content': <Object?>[],
  },
  AiService.openai => <String, Object?>{
    'status': 'completed',
    'output': <Object?>[
      <String, Object?>{
        'type': 'message',
        'content': <Object?>[
          <String, Object?>{'type': 'refusal', 'refusal': 'Declined.'},
        ],
      },
    ],
  },
  AiService.gemini => <String, Object?>{
    'promptFeedback': <String, Object?>{'blockReason': 'SAFETY'},
  },
  AiService.own => <String, Object?>{
    'choices': <Object?>[
      <String, Object?>{
        'finish_reason': 'content_filter',
        'message': <String, Object?>{'content': ''},
      },
    ],
  },
};

Map<String, Object?> cutOffBody(AiService service) => switch (service) {
  AiService.claude => <String, Object?>{
    'stop_reason': 'max_tokens',
    'content': <Object?>[
      <String, Object?>{'type': 'text', 'text': '{"action": "add_t'},
    ],
  },
  AiService.openai => <String, Object?>{
    'status': 'incomplete',
    'incomplete_details': <String, Object?>{'reason': 'max_output_tokens'},
    'output': <Object?>[],
  },
  AiService.gemini => <String, Object?>{
    'candidates': <Object?>[
      <String, Object?>{
        'finishReason': 'MAX_TOKENS',
        'content': <String, Object?>{
          'parts': <Object?>[
            <String, Object?>{'text': '{"action": "add_t'},
          ],
        },
      },
    ],
  },
  AiService.own => <String, Object?>{
    'choices': <Object?>[
      <String, Object?>{
        'finish_reason': 'length',
        'message': <String, Object?>{'content': '{"action": "add_t'},
      },
    ],
  },
};

Map<String, Object?> errorBody(String type, String message) =>
    <String, Object?>{
      'error': <String, Object?>{'type': type, 'message': message},
    };

/// The model-list body a service returns, with one model id.
Map<String, Object?> modelListBody(AiService service, String id) =>
    switch (service) {
      AiService.claude => <String, Object?>{
        'data': <Object?>[
          <String, Object?>{'id': id, 'type': 'model'},
        ],
      },
      AiService.openai => <String, Object?>{
        'data': <Object?>[
          <String, Object?>{'id': id},
        ],
      },
      AiService.gemini => <String, Object?>{
        'models': <Object?>[
          <String, Object?>{'name': 'models/$id'},
        ],
      },
      AiService.own => <String, Object?>{
        'data': <Object?>[
          <String, Object?>{'id': id},
        ],
      },
    };

/// The service's own "billing or quota" failure.
http.Response creditReply(AiService service) => switch (service) {
  AiService.claude => jsonReply(
    errorBody('billing_error', 'Billing problem.'),
    status: 402,
  ),
  AiService.openai => jsonReply(
    errorBody('insufficient_quota', 'You exceeded your quota.'),
    status: 429,
  ),
  AiService.gemini => jsonReply(
    errorBody('RESOURCE_EXHAUSTED', 'Quota exceeded for this key.'),
    status: 429,
  ),
  AiService.own => jsonReply(
    errorBody('insufficient_quota', 'You exceeded your quota.'),
    status: 429,
  ),
};

/// Every field one action object must carry. Tests change one field at a
/// time.
Map<String, Object?> actionBody({
  String action = 'add_task',
  String task = '',
  String title = 'Call Sam',
  String day = '2026-12-23',
  String time = '15:30',
  int leadMinutes = 10,
  int everyMinutes = 0,
  int untilMinutes = 0,
  String repeat = 'never',
  List<int> repeatDays = const <int>[],
  String habit = '',
  String habitKind = 'check',
  num goal = 0,
  String unit = '',
  num amount = 0,
  String category = '',
  String note = '',
  String currency = '',
  String mealType = 'lunch',
  List<Object?> items = const <Object?>[],
  String fact = '',
  String factTopic = 'routine',
  int timerSeconds = 0,
  String timerName = '',
  String timerChange = '',
  String listKind = '',
  String wish = '',
  num wishPrice = 0,
  int wishMonths = 0,
  num wishMonthly = 0,
  num wishAmount = 0,
  bool wishBack = false,
}) => <String, Object?>{
  'action': action,
  'task': task,
  'title': title,
  'day': day,
  'time': time,
  'lead_minutes': leadMinutes,
  'every_minutes': everyMinutes,
  'until_minutes': untilMinutes,
  'repeat': repeat,
  'repeat_days': repeatDays,
  'habit': habit,
  'habit_kind': habitKind,
  'goal': goal,
  'unit': unit,
  'amount': amount,
  'category': category,
  'note': note,
  'currency': currency,
  'meal_type': mealType,
  'items': items,
  'fact': fact,
  'fact_topic': factTopic,
  'timer_seconds': timerSeconds,
  'timer_name': timerName,
  'timer_change': timerChange,
  'list_kind': listKind,
  'wish': wish,
  'wish_price': wishPrice,
  'wish_months': wishMonths,
  'wish_monthly': wishMonthly,
  'wish_amount': wishAmount,
  'wish_back': wishBack,
};

/// A valid text-request answer envelope holding [actions].
String understandJson(
  List<Map<String, Object?>> actions, {
  String answer = 'Done.',
}) => jsonEncode(<String, Object?>{'answer': answer, 'actions': actions});

/// A valid text-request answer that adds a task.
String addTaskJson() =>
    understandJson(<Map<String, Object?>>[actionBody()], answer: 'Added.');

/// A valid food-photo answer.
String foodPhotoJson() => jsonEncode(<String, Object?>{
  'kind': 'food',
  'meal_type': 'lunch',
  'portion': 'About one plate',
  'confidence': 0.7,
  'note': '',
  'items': <Object?>[
    <String, Object?>{
      'name': 'Rice',
      'quantity': 1,
      'kcal': 320,
      'protein': 6,
      'carbs': 70,
      'fat': 1,
    },
  ],
});

/// A valid receipt-photo answer.
String receiptPhotoJson() => jsonEncode(<String, Object?>{
  'kind': 'receipt',
  'total': 12.5,
  'currency': 'Rs',
  'day': '2026-12-21',
  'category': 'Groceries',
  'merchant': 'Corner Shop',
  'note': '',
});

/// A small valid JPEG, optionally with a larger size.
Uint8List sampleJpeg({int width = 40, int height = 30}) =>
    img.encodeJpg(img.Image(width: width, height: height));

AiRequest sampleRequest({String text = 'Add call Sam at 3:30 pm tomorrow'}) =>
    AiRequest(text: text, today: kToday, timeZone: 'Asia/Kathmandu');
