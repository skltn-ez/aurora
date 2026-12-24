import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  AiUnderstanding parse(Map<String, Object?> action) => parseUnderstanding(
    understandJson(<Map<String, Object?>>[action], answer: ''),
    today: kToday,
    currency: 'Rs',
  );

  test('show_list reads list_kind and day', () {
    final ListItems list =
        parse(
              actionBody(
                action: 'show_list',
                listKind: 'events',
                day: '2026-12-24',
              ),
            ).result!
            as ListItems;
    expect(list.kind, ListKind.events);
    expect(list.day, '2026-12-24');
  });

  test('show_list defaults to tasks today when the fields are empty', () {
    final ListItems list =
        parse(actionBody(action: 'show_list', day: '')).result! as ListItems;
    expect(list.kind, ListKind.tasks);
    expect(list.day, '2026-12-22');
  });

  test('show_list refuses an unknown kind and a broken day', () {
    expect(
      () => parse(actionBody(action: 'show_list', listKind: 'weather')),
      throwsA(isA<AiError>()),
    );
    expect(
      () => parse(actionBody(action: 'show_list', day: '2026-13-40')),
      throwsA(isA<AiError>()),
    );
  });

  test('the schema and instructions include show_list and brief answers', () {
    final Map<String, Object?> schema = understandSchema();
    final Map<String, Object?> actions =
        (schema['properties']! as Map)['actions']! as Map<String, Object?>;
    final Map<String, Object?> items =
        actions['items']! as Map<String, Object?>;
    final Map<String, Object?> props =
        items['properties']! as Map<String, Object?>;
    expect((props['action']! as Map)['enum'], contains('show_list'));
    expect(props.keys, contains('list_kind'));
    expect(props['list_kind'], isA<Map<String, Object?>>());
    final String prompt = understandPrompt(
      AiRequest(text: 'show my tasks', today: kToday, timeZone: 'UTC'),
    );
    expect(prompt, contains('show_list'));
    expect(prompt, contains('leave answer empty'));
    expect(prompt, contains('up to six lines'));
    expect(prompt, contains('no headings and no tables'));
  });
}
