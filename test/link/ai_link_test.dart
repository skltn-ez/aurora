import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_codec.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/link/remote_ai.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../agent/remote/support.dart' as remote_support;
import 'support.dart';

void main() {
  late LinkEnv env;
  late LinkClient client;
  late RemoteAi ai;

  setUp(() async {
    env = LinkEnv();
    await env.start();
    client = env.client();
    await client.connect(env.host.state.code!);
    await waitFor(() => client.state.stage == BrowserLinkStage.connected);
    ai = client.session!.ai;
  });

  tearDown(() async {
    await env.dispose();
  });

  test('understand carries the whole request and answer', () async {
    final AiRequest request = AiRequest(
      text: 'remind me to study at 7',
      today: DateTime(2026, 12, 24),
      timeZone: 'Asia/Kolkata',
      currency: 'Rs',
      memoryFacts: const <String>['Likes tea'],
      recent: const <String>['hello'],
      now: DateTime.utc(2026, 12, 24, 11, 30),
      data: const AiAppData(
        tasks: <String>['study'],
        habits: <String>['water'],
        habitLines: <String>['Water: 2 of 8'],
        foodToday: <String>['Rice 300'],
        foodGoals: <String>['1600 left'],
        spendingThisMonth: <String>['Food 1200'],
        groups: <String>['School'],
        timerLines: <String>['Tea 4m'],
        wishLines: <String>['Phone 60%'],
      ),
    );
    env.agent.onUnderstand =
        (AiRequest r, AiCancelToken? c, Duration? l) async {
          return RemoteAnswered<AiUnderstanding>(
            AiService.openai,
            AiUnderstanding(
              text: 'Sure',
              result: AddTask(
                title: 'Study',
                day: DateTime(2026, 12, 24),
                time: LocalTime(19, 0),
                group: 'School',
              ),
              hasQuestion: true,
              suggestions: const <String>['Yes', 'No'],
            ),
          );
        };

    final RemoteOutcome<AiUnderstanding> outcome = await ai.understand(request);
    expect(outcome, isA<RemoteAnswered<AiUnderstanding>>());
    final RemoteAnswered<AiUnderstanding> answered =
        outcome as RemoteAnswered<AiUnderstanding>;
    expect(answered.service, AiService.openai);
    expect(answered.value.text, 'Sure');
    expect(answered.value.suggestions, <String>['Yes', 'No']);
    final AddTask task = answered.value.result! as AddTask;
    expect(task.title, 'Study');
    expect(task.time, const LocalTime(19, 0));
    expect(task.group, 'School');

    expect(env.agent.requests, hasLength(1));
    final AiRequest sent = env.agent.requests.single;
    expect(encodeAiRequest(sent), encodeAiRequest(request));
  });

  test('refusals and unavailable reasons come back the same', () async {
    env.agent.onUnderstand = (
      AiRequest r,
      AiCancelToken? c,
      Duration? l,
    ) async => const RemoteRefused<AiUnderstanding>(AiService.gemini);
    expect(
      await ai.understand(
        AiRequest(text: 'x', today: DateTime(2026, 12, 24), timeZone: 'UTC'),
      ),
      isA<RemoteRefused<AiUnderstanding>>(),
    );

    env.agent.onUnderstand =
        (AiRequest r, AiCancelToken? c, Duration? l) async =>
            const RemoteUnavailable<AiUnderstanding>(
              RemoteUnavailableReason.allKeysFailed,
              'None of your saved keys worked. Using the built-in answers.',
              service: AiService.claude,
              keyRefused: true,
            );
    final RemoteOutcome<AiUnderstanding> outcome = await ai.understand(
      AiRequest(text: 'x', today: DateTime(2026, 12, 24), timeZone: 'UTC'),
    );
    final RemoteUnavailable<AiUnderstanding> unavailable =
        outcome as RemoteUnavailable<AiUnderstanding>;
    expect(unavailable.reason, RemoteUnavailableReason.allKeysFailed);
    expect(unavailable.keyRefused, isTrue);
    expect(unavailable.service, AiService.claude);
  });

  test('readPhoto carries exact bytes and the reading back', () async {
    final Uint8List photo = Uint8List.fromList(<int>[1, 2, 3, 250, 0, 255]);
    env.agent.onReadPhoto =
        (Uint8List bytes, PhotoKind kind, AiCancelToken? c) async {
          expect(kind, PhotoKind.food);
          return const RemoteAnswered<PhotoReading>(
            AiService.claude,
            PhotoUnrecognised('Not food'),
          );
        };
    final RemoteOutcome<PhotoReading> outcome = await ai.readPhoto(
      photo,
      PhotoKind.food,
      today: DateTime(2026, 12, 24),
      currency: 'Rs',
    );
    expect(outcome, isA<RemoteAnswered<PhotoReading>>());
    expect(env.agent.photos.single, photo);
  });

  test('order asks the phone with its own options', () async {
    env.agent.services = <AiService>[AiService.claude, AiService.own];
    expect(await ai.order(), <AiService>[AiService.claude, AiService.own]);
    expect(await ai.order(null, true), <AiService>[
      AiService.claude,
      AiService.own,
    ]);
    expect(env.agent.orders, <bool>[false, true]);
  });

  test('calendars come from the phone', () async {
    final List<LinkCalendar> list = await client.session!.calendars();
    expect(list.single.id, 'c1');
    expect(list.single.name, 'Work');
    expect(list.single.colour, 0xFF112233);
  });

  test('cancel stops the phone call and gives RemoteCancelled', () async {
    final Completer<void> phoneCancelled = Completer<void>();
    env.agent.onUnderstand = (AiRequest r, AiCancelToken? c, Duration? l) {
      final Completer<RemoteOutcome<AiUnderstanding>> wait =
          Completer<RemoteOutcome<AiUnderstanding>>();
      c!.abortTrigger.then((void _) {
        if (!phoneCancelled.isCompleted) phoneCancelled.complete();
        if (!wait.isCompleted) {
          wait.complete(const RemoteCancelled<AiUnderstanding>());
        }
      });
      return wait.future;
    };
    final AiCancelToken token = AiCancelToken();
    final Future<RemoteOutcome<AiUnderstanding>> pending = ai.understand(
      AiRequest(text: 'slow', today: DateTime(2026, 12, 24), timeZone: 'UTC'),
      cancel: token,
    );
    await waitFor(() => env.agent.requests.isNotEmpty);
    token.cancel();
    final RemoteOutcome<AiUnderstanding> outcome = await pending.timeout(
      const Duration(seconds: 3),
    );
    expect(outcome, isA<RemoteCancelled<AiUnderstanding>>());
    await phoneCancelled.future.timeout(const Duration(seconds: 3));
  });

  test('the limit travels to the phone', () async {
    env.agent.onUnderstand =
        (AiRequest r, AiCancelToken? c, Duration? l) async {
          return const RemoteUnavailable<AiUnderstanding>(
            RemoteUnavailableReason.timeout,
            'The AI service took too long to answer.',
          );
        };
    await ai.understand(
      AiRequest(text: 'slow', today: DateTime(2026, 12, 24), timeZone: 'UTC'),
      limit: const Duration(seconds: 12),
    );
    expect(env.agent.requests, hasLength(1));
  });

  test('no key, header or service address crosses the link', () async {
    final remote_support.MemorySecretStore store =
        remote_support.MemorySecretStore();
    await store.write(
      KeyVault.storageKeyFor(AiService.claude),
      remote_support.kFakeKey,
    );
    final http.Client mock = MockClient((http.Request request) async {
      // The service echoes the key and its address in the failure body.
      return http.Response(
        'bad key ${remote_support.kFakeKey} at https://api.example.test',
        401,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final AiTransport transport = remote_support.transportFor(mock);
    final RemoteAgent real = RemoteAgent(
      vault: KeyVault(store: store, transport: transport),
      transport: transport,
    );
    final LinkEnv realEnv = LinkEnv(ai: real);
    addTearDown(realEnv.dispose);
    await realEnv.start();
    final LinkClient realClient = realEnv.client();
    await realClient.connect(realEnv.host.state.code!);
    await waitFor(() => realClient.state.stage == BrowserLinkStage.connected);
    final RemoteOutcome<AiUnderstanding> outcome = await realClient.session!.ai
        .understand(
          AiRequest(
            text: 'hello',
            today: DateTime(2026, 12, 24),
            timeZone: 'UTC',
          ),
        );
    final String wire = jsonEncode(encodeUnderstandingOutcome(outcome));
    expect(wire, isNot(contains(remote_support.kFakeKey)));
    expect(wire, isNot(contains('api.example.test')));
    expect(wire, isNot(contains('authorization')));
    expect(wire, isNot(contains('x-api-key')));

    // A thrown exception's text never becomes the error message either.
    env.agent.onUnderstand = (AiRequest r, AiCancelToken? c, Duration? l) {
      throw StateError(
        'leak ${remote_support.kFakeKey} https://api.example.test',
      );
    };
    Object? failure;
    try {
      await ai.understand(
        AiRequest(
          text: 'hello',
          today: DateTime(2026, 12, 24),
          timeZone: 'UTC',
        ),
      );
    } catch (e) {
      failure = e;
    }
    expect(failure, isA<LinkRemoteFailure>());
    expect(failure.toString(), isNot(contains(remote_support.kFakeKey)));
    expect(failure.toString(), isNot(contains('api.example.test')));
  });

  test('RemoteAi never sends options, keys or headers', () async {
    final List<(String, Map<String, Object?>)> calls =
        <(String, Map<String, Object?>)>[];
    final RemoteAi bare = RemoteAi(_RecordingCaller(calls));
    env.agent.onUnderstand =
        (AiRequest r, AiCancelToken? c, Duration? l) async =>
            const RemoteAnswered<AiUnderstanding>(
              AiService.claude,
              AiUnderstanding(text: 'ok'),
            );
    await bare.understand(
      AiRequest(text: 'hello', today: DateTime(2026, 12, 24), timeZone: 'UTC'),
    );
    final String sent = jsonEncode(calls.single.$2);
    expect(sent, isNot(contains('key')));
    expect(sent, isNot(contains('url')));
    expect(sent, isNot(contains('header')));
    expect(sent, isNot(contains('quality')));
    expect(sent, isNot(contains('preferred')));
  });
}

final class _RecordingCaller implements LinkCaller {
  _RecordingCaller(this.calls);

  final List<(String, Map<String, Object?>)> calls;

  @override
  Future<Object?> call(
    String call,
    Map<String, Object?> args, {
    AiCancelToken? cancel,
  }) async {
    calls.add((call, args));
    return encodeUnderstandingOutcome(
      const RemoteAnswered<AiUnderstanding>(
        AiService.claude,
        AiUnderstanding(text: 'ok'),
      ),
    );
  }
}
