import 'dart:convert';
import 'dart:io';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

Map<String, Object?> bodyOf(http.Request request) =>
    jsonDecode(request.body) as Map<String, Object?>;

/// The id a provider should move to when its first model is refused as unknown.
const Map<AiService, String> _replacementId = <AiService, String>{
  AiService.claude: 'claude-opus-5-6',
  AiService.openai: 'gpt-6.4-astra',
  AiService.gemini: 'gemini-4-carbon-2',
};

const List<AiService> _keyedServices = <AiService>[
  AiService.claude,
  AiService.openai,
  AiService.gemini,
];

void main() {
  for (final AiService service in _keyedServices) {
    group('${service.displayName} provider', () => _providerTests(service));
  }
  group('Gemini blocked project', _blockedProjectTests);
}

const String _denied =
    'Your project has been denied access. Please contact support.';

/// Google lists its models for a project it blocks, then refuses to answer.
void _blockedProjectTests() {
  Script script(int status, Map<String, Object?> body) => Script(<Reply>[
    (_) => jsonReply(<String, Object?>{'models': <Object?>[]}),
    (_) => jsonReply(body, status: status),
  ]);
  AiProvider gemini(Script s) =>
      providerFor(AiService.gemini, kFakeKey, transportFor(s.client));

  test('the key check notices a blocked project', () async {
    final Script s = script(403, errorBody('PERMISSION_DENIED', _denied));
    await expectLater(
      gemini(s).testKey(),
      throwsA(_error(AiErrorKind.accessBlocked, AiService.gemini)),
    );
    expect(s.requests.last.method, 'POST');
    expect(s.requests.last.url.toString(), isNot(contains(kFakeKey)));
  });

  test('a leaked key is still a bad key', () async {
    final Script s = script(
      403,
      errorBody('PERMISSION_DENIED', 'Your API key was reported as leaked.'),
    );
    await expectLater(
      gemini(s).testKey(),
      throwsA(_error(AiErrorKind.badKey, AiService.gemini)),
    );
  });

  test('a busy service does not fail the key check', () async {
    http.Response busy(http.Request _) =>
        jsonReply(errorBody('UNAVAILABLE', 'Overloaded.'), status: 503);
    // The question is sent twice: a busy service gets one retry.
    final Script s = Script(<Reply>[
      (_) => jsonReply(<String, Object?>{'models': <Object?>[]}),
      busy,
      busy,
    ]);
    await gemini(s).testKey();
    expect(s.requests, hasLength(3));
  });

  test('a question to a blocked project says so', () async {
    final Script s = Script(<Reply>[
      (_) => jsonReply(errorBody('PERMISSION_DENIED', _denied), status: 403),
    ]);
    await expectLater(
      gemini(s).understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.accessBlocked, AiService.gemini)),
    );
  });
}

void _providerTests(AiService service) {
  AiProvider providerWith(http.Client client, {Duration? timeout}) =>
      providerFor(
        service,
        kFakeKey,
        transportFor(client, timeout: timeout ?? const Duration(seconds: 5)),
      );

  test('success returns a typed action from the model', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, addTaskJson())),
    ]);
    final AiUnderstanding result = await providerWith(script.client)
        .understand(sampleRequest(), quality: AnswerQuality.mid);
    expect(result.result, isA<AddTask>());
    final AddTask task = result.result! as AddTask;
    expect(task.title, 'Call Sam');
    expect(task.time, const LocalTime(15, 30));
    expect(task.day, DateTime(2026, 12, 23));
    expect(result.text, 'Added.');
  });

  test('sends a JSON schema so the answer has a fixed shape', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, addTaskJson())),
    ]);
    await providerWith(script.client)
        .understand(sampleRequest(), quality: AnswerQuality.mid);
    final Map<String, Object?> body = bodyOf(script.requests.single);
    switch (service) {
      case AiService.claude:
        final Map<String, Object?> format =
            (body['output_config']! as Map<String, Object?>)['format']!
                as Map<String, Object?>;
        expect(format['type'], 'json_schema');
        expect(body.containsKey('temperature'), isFalse);
        expect(body.containsKey('tools'), isFalse);
      case AiService.openai:
        final Map<String, Object?> format =
            (body['text']! as Map<String, Object?>)['format']!
                as Map<String, Object?>;
        expect(format['type'], 'json_schema');
        expect(format['strict'], isTrue);
      case AiService.gemini:
        final Map<String, Object?> config =
            body['generationConfig']! as Map<String, Object?>;
        expect(config['responseMimeType'], 'application/json');
        expect(config['responseJsonSchema'], isA<Map<String, Object?>>());
      case AiService.own:
        final Map<String, Object?> format =
            body['response_format']! as Map<String, Object?>;
        expect(format['type'], 'json_schema');
    }
  });

  test('bad key is reported as a bad key', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(
        errorBody('authentication_error', 'Invalid key.'),
        status: 401,
      ),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.badKey, service)),
    );
  });

  test('out of credit is reported as no credit', () async {
    final Script script = Script(<Reply>[(_) => creditReply(service)]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.noCredit, service)),
    );
  });

  test('rate limit is retried once after the retry-after wait', () async {
    final List<Duration> slept = <Duration>[];
    final Script script = Script(<Reply>[
      (_) => jsonReply(
        errorBody('rate_limit_error', 'Slow down.'),
        status: 429,
        headers: <String, String>{'retry-after': '2'},
      ),
      (_) => jsonReply(textBody(service, addTaskJson())),
    ]);
    final AiProvider provider = providerFor(
      service,
      kFakeKey,
      transportFor(script.client, slept: slept),
    );
    final AiUnderstanding result = await provider.understand(
      sampleRequest(),
      quality: AnswerQuality.mid,
    );
    expect(result.result, isA<AddTask>());
    expect(script.requests, hasLength(2));
    expect(slept, <Duration>[const Duration(seconds: 2)]);
  });

  test('a long retry-after is not waited for and reports the wait', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(
        errorBody('rate_limit_error', 'Slow down.'),
        status: 429,
        headers: <String, String>{'retry-after': '120'},
      ),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(
        isA<AiError>()
            .having((AiError e) => e.kind, 'kind', AiErrorKind.rateLimited)
            .having(
              (AiError e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 120),
            ),
      ),
    );
    expect(script.requests, hasLength(1));
  });

  test('a second server error is reported after one retry', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(errorBody('api_error', 'Oops.'), status: 500),
      (_) => jsonReply(errorBody('api_error', 'Oops.'), status: 500),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.server, service)),
    );
    expect(script.requests, hasLength(2));
  });

  test('refusal is reported as refused, not as an answer', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(refusalBody(service)),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.refused, service)),
    );
  });

  test('a cut-off answer is reported as cut off', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(cutOffBody(service)),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.cutOff, service)),
    );
  });

  test('broken JSON in the answer is a bad response', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, '{"action": "add_task",')),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.badResponse, service)),
    );
  });

  test('offline is reported as offline', () async {
    final Script script = Script(<Reply>[
      (_) => throw const SocketException('no route to host'),
    ]);
    await expectLater(
      providerWith(script.client)
          .understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.offline, service)),
    );
  });

  test('a slow service times out', () async {
    final Script script = Script(<Reply>[
      (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return jsonReply(textBody(service, addTaskJson()));
      },
    ]);
    await expectLater(
      providerWith(
        script.client,
        timeout: const Duration(milliseconds: 20),
      ).understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(_error(AiErrorKind.timeout, service)),
    );
  });

  test('cancel stops a waiting call', () async {
    final Script script = Script(<Reply>[
      (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return jsonReply(textBody(service, addTaskJson()));
      },
    ]);
    final AiCancelToken token = AiCancelToken();
    final Future<AiUnderstanding> pending = providerWith(script.client)
        .understand(sampleRequest(), quality: AnswerQuality.mid, cancel: token);
    Future<void>.delayed(const Duration(milliseconds: 5), token.cancel);
    await expectLater(pending, throwsA(_error(AiErrorKind.cancelled, service)));
  });

  test('the key goes in a header and never in the URL', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, addTaskJson())),
    ]);
    await providerWith(script.client)
        .understand(sampleRequest(), quality: AnswerQuality.mid);
    final http.Request request = script.requests.single;
    expect(request.url.toString(), isNot(contains(kFakeKey)));
    expect(request.url.scheme, 'https');
    expect(
      request.headers.values.any((String v) => v.contains(kFakeKey)),
      isTrue,
    );
  });

  test('a photo is sent as an inline JPEG and read as food', () async {
    final PreparedPhoto photo = preparePhoto(sampleJpeg());
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, foodPhotoJson())),
    ]);
    final PhotoReading reading = await providerWith(script.client).readPhoto(
      photo,
      PhotoKind.food,
      quality: AnswerQuality.mid,
      today: kToday,
      currency: 'Rs',
    );
    final String sent = script.requests.single.body;
    expect(sent, contains(photo.base64));
    expect(sent, contains('image/jpeg'));
    expect(reading, isA<PhotoFood>());
    final PhotoFood food = reading as PhotoFood;
    expect(food.confidence, closeTo(0.7, 0.0001));
    expect(food.meal.totalKcal, 320);
  });

  test('a receipt photo becomes a spending line in minor units', () async {
    final PreparedPhoto photo = preparePhoto(sampleJpeg());
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(service, receiptPhotoJson())),
    ]);
    final PhotoReading reading = await providerWith(script.client).readPhoto(
      photo,
      PhotoKind.receipt,
      quality: AnswerQuality.mid,
      today: kToday,
      currency: 'Rs',
    );
    expect(reading, isA<PhotoReceipt>());
    final PhotoReceipt receipt = reading as PhotoReceipt;
    expect(receipt.spending.amountMinorUnits, 1250);
    expect(receipt.spending.currency, 'Rs');
    expect(receipt.merchant, 'Corner Shop');
  });

  test('an unknown model is replaced with one from the model list', () async {
    final String replacement = _replacementId[service]!;
    final Script script = Script(<Reply>[
      (_) => jsonReply(
        errorBody('not_found_error', 'Model not found.'),
        status: 404,
      ),
      (_) => jsonReply(modelListBody(service, replacement)),
      (_) => jsonReply(textBody(service, addTaskJson())),
    ]);
    final AiUnderstanding result = await providerWith(script.client)
        .understand(sampleRequest(), quality: AnswerQuality.high);
    expect(result.result, isA<AddTask>());
    expect(script.requests, hasLength(3));
    final http.Request retry = script.requests.last;
    final String sentTo = service == AiService.gemini
        ? retry.url.path
        : retry.body;
    expect(sentTo, contains(replacement));
  });

  test('key test uses the free listing call and reports bad keys', () async {
    final Script ok = Script(<Reply>[
      (_) => jsonReply(modelListBody(service, 'any-model')),
      if (service == AiService.gemini)
        (_) => jsonReply(textBody(service, 'Hello')),
    ]);
    await providerWith(ok.client).testKey();
    expect(ok.requests.first.method, 'GET');
    expect(ok.requests.first.body, isEmpty);
    // Google also gets one tiny question; see the blocked project tests.
    expect(ok.requests, hasLength(service == AiService.gemini ? 2 : 1));

    final Script bad = Script(<Reply>[
      (_) => jsonReply(
        errorBody('authentication_error', 'Invalid key.'),
        status: 401,
      ),
    ]);
    await expectLater(
      providerWith(bad.client).testKey(),
      throwsA(_error(AiErrorKind.badKey, service)),
    );
  });

  test('toString never shows the key', () {
    final AiProvider provider = providerFor(
      service,
      kFakeKey,
      transportFor(Script(const <Reply>[]).client),
    );
    expect(provider.toString(), isNot(contains(kFakeKey)));
  });
}

Matcher _error(AiErrorKind kind, AiService service) => isA<AiError>()
    .having((AiError e) => e.kind, 'kind', kind)
    .having((AiError e) => e.service, 'service', service);
