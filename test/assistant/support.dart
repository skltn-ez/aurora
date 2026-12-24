import 'package:drift/drift.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import '../data/helpers.dart';

export '../data/helpers.dart' show Env, nextEmission;

/// A key-value store kept in memory, standing in for the phone's keystore.
final class MemorySecrets implements SecretStore {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// An AI service that answers from a script. Each call takes the next reply:
/// a [http.Response], or the word 'offline' for a failed connection.
class FakeAi {
  FakeAi({this.delay = Duration.zero});

  final Duration delay;
  final List<Object> script = <Object>[];
  final List<http.Request> requests = <http.Request>[];

  late final http.Client client = MockClient((http.Request request) async {
    requests.add(request);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (script.isEmpty) {
      throw StateError('the fake AI service has no reply left');
    }
    final Object next = script.removeAt(0);
    if (next == 'offline') {
      throw http.ClientException('no network');
    }
    return next as http.Response;
  });

  AiTransport get transport =>
      AiTransport(client: client, sleep: (Duration _) async {});
}

/// A Claude reply whose text is [text].
http.Response claudeText(String text) => http.Response(
  jsonEncode(<String, Object?>{
    'stop_reason': 'end_turn',
    'content': <Object?>[
      <String, Object?>{'type': 'text', 'text': text},
    ],
  }),
  200,
);

/// A text-request answer with [actions] (each made by [aiAction]).
String understandText(
  List<Map<String, Object?>> actions, {
  String answer = 'Done.',
}) => jsonEncode(<String, Object?>{'answer': answer, 'actions': actions});

/// One AI action. Every field is required by the schema, so all are set.
Map<String, Object?> aiAction({
  String action = 'none',
  String task = '',
  String title = '',
  String day = '',
  String time = '',
  int leadMinutes = 0,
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
  String group = '',
  String note = '',
  String currency = '',
  String mealType = 'lunch',
  List<Object?> items = const <Object?>[],
  String fact = '',
  String factTopic = 'routine',
  String habitNote = '',
  bool atMost = false,
  String atMostChange = '',
  bool clearNote = false,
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
  'group': group,
  'note': note,
  'currency': currency,
  'meal_type': mealType,
  'items': items,
  'fact': fact,
  'fact_topic': factTopic,
  'habit_note': habitNote,
  'at_most': atMost,
  'at_most_change': atMostChange,
  'clear_note': clearNote,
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

/// A valid food photo: one item with calories.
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

/// A food photo whose calories cannot be estimated (-1).
String unknownFoodPhotoJson() => jsonEncode(<String, Object?>{
  'kind': 'food',
  'meal_type': 'lunch',
  'portion': 'A bowl',
  'confidence': 0.4,
  'note': '',
  'items': <Object?>[
    <String, Object?>{
      'name': 'Stew',
      'quantity': 1,
      'kcal': -1,
      'protein': -1,
      'carbs': -1,
      'fat': -1,
    },
  ],
});

/// A valid receipt photo.
String receiptPhotoJson() => jsonEncode(<String, Object?>{
  'kind': 'receipt',
  'total': 12.5,
  'currency': 'Rs',
  'day': '2026-12-21',
  'category': 'Groceries',
  'merchant': 'Corner Shop',
  'note': '',
});

/// A small valid JPEG.
Uint8List sampleJpeg() => img.encodeJpg(img.Image(width: 40, height: 30));

/// An engine over [env], with an AI [remote] (none saved unless a key is put
/// in the vault by the test).
class Rig {
  Rig(this.env, {AiTransport? transport, this.serviceLimit}) {
    vault = KeyVault(
      store: secrets,
      transport:
          transport ??
          AiTransport(
            client: MockClient((_) async => throw StateError('no network')),
            sleep: (Duration _) async {},
          ),
    );
    remote = RemoteAgent(vault: vault, transport: vault.transport);
    engine = engineOver(env, remote);
  }

  final Env env;
  final MemorySecrets secrets = MemorySecrets();
  late final KeyVault vault;
  late final RemoteAgent remote;
  late AssistantEngine engine;

  /// Shortens the wait for the AI service, so a slow service can be tested.
  final Duration? serviceLimit;

  /// Saves a key for Claude, as the Settings screen would.
  Future<void> saveClaudeKey() => secrets.write(
    KeyVault.storageKeyFor(AiService.claude),
    'test-key-0123456789abcdef',
  );

  /// Starts a fresh engine over the same database, as after a restart.
  void restart() => engine = engineOver(env, remote);

  /// Every chat row, oldest first.
  Future<List<ChatMessage>> rows() => env.db
      .select(env.db.chatMessages)
      .get()
      .then(
        (List<ChatMessage> all) =>
            all.toList()..sort((a, b) => a.seq.compareTo(b.seq)),
      );

  /// The newest screen list of the chat.
  Future<List<ChatEntry>> chat() => engine.watchChat().first;
}

AssistantEngine engineOver(
  Env env,
  RemoteAgent remote, {
  Duration? serviceLimit,
}) => AssistantEngine(
  db: env.db,
  ctx: env.ctx,
  remote: remote,
  settings: env.settings,
  chat: env.chat,
  tasks: env.tasks,
  habits: env.habits,
  food: env.food,
  money: env.money,
  calendar: env.calendar,
  memory: env.memory,
  history: env.history,
  groups: env.groups,
  serviceLimit: serviceLimit ?? defaultServiceLimit,
);

/// The cards in [entries], in order.
List<CardEntry> cardsOf(List<ChatEntry> entries) =>
    entries.whereType<CardEntry>().toList();

/// The plain answers in [entries], in order.
List<String> textsOf(List<ChatEntry> entries) =>
    entries.whereType<TextEntry>().map((TextEntry e) => e.text).toList();

/// The newest card in [entries].
CardEntry lastCard(List<ChatEntry> entries) => cardsOf(entries).last;

/// Row counts of every table in [db].
Future<Map<String, int>> rowCounts(AuroraDatabase db) async {
  final names = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      )
      .get();
  final out = <String, int>{};
  for (final row in names) {
    final name = row.read<String>('name');
    final count = await db
        .customSelect('SELECT COUNT(*) AS c FROM "$name"')
        .getSingle();
    out[name] = count.read<int>('c');
  }
  return out;
}

/// Random row ids are hex and can hold any four digits by chance.
final RegExp _rowIds = RegExp('[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}');

/// Every table whose any column holds [needle], searched as text.
Future<List<String>> tablesHolding(AuroraDatabase db, String needle) async {
  final names = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      )
      .get();
  final found = <String>[];
  for (final table in names) {
    final name = table.read<String>('name');
    final rows = await db.customSelect('SELECT * FROM "$name"').get();
    for (final row in rows) {
      for (final value in row.data.values) {
        if (value is String && value.replaceAll(_rowIds, '').contains(needle)) {
          found.add(name);
        }
      }
    }
  }
  return found;
}
