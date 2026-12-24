import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/ui/talk/talk_speech.dart';
import 'package:flutter_test/flutter_test.dart';

CardEntry _card({
  CardKind kind = CardKind.task,
  CardState state = CardState.added,
  String label = 'Reminder set',
  String title = 'Take a shower',
  String detail = 'Tomorrow, 2:00 pm',
  bool isTimer = false,
}) => CardEntry(
  id: 'c1',
  kind: kind,
  state: state,
  label: label,
  title: title,
  detail: detail,
  isTimer: isTimer,
);

void main() {
  test('answers lose markdown, links, emoji and list symbols', () {
    const String raw =
        '## Hi **there**\n- read [this page](https://example.test/a)\n'
        '- 🍎 at 2:00 pm\n• 300 g and 540 kcal\n---';
    expect(
      speakableText(raw),
      'Hi there read this page at 2 pm 300 grams and 540 calories',
    );
  });

  test('a long answer stops at a sentence near 300 characters', () {
    final String raw = '${'One short sentence here. ' * 20}Last.';
    final String spoken = speakableText(raw);
    expect(spoken.length, lessThanOrEqualTo(kMaxSpokenChars));
    expect(spoken.endsWith('.'), isTrue);
    expect(raw.startsWith(spoken), isTrue);
  });

  test('a task card reads as one sentence with a spoken time', () {
    expect(
      speakableCard(_card()),
      'Reminder set, Take a shower, tomorrow at 2 pm.',
    );
  });

  test('a meal card says what was added and how many calories', () {
    expect(
      speakableCard(
        _card(
          kind: CardKind.meal,
          label: 'Meal added',
          title: 'Lunch',
          detail: '540 kcal, 20 g protein, lunch',
        ),
      ),
      'Added lunch, 540 calories.',
    );
  });

  test('a timer card spells minutes out', () {
    expect(
      speakableCard(
        _card(
          kind: CardKind.change,
          label: 'Timer started',
          title: 'microwave',
          detail: '20 min',
          isTimer: true,
        ),
      ),
      'Timer started, microwave, 20 minutes.',
    );
  });

  test('a question card is read as the question', () {
    expect(
      speakableCard(
        _card(
          state: CardState.asking,
          label: 'Should I add this?',
          title: 'Call the dentist',
          detail: 'Tomorrow, 10:00 am',
        ),
      ),
      'Should I add this? Call the dentist, tomorrow at 10 am.',
    );
  });

  test('every card kind has a spoken sentence', () {
    for (final CardKind kind in CardKind.values) {
      final String spoken = speakableCard(
        _card(
          kind: kind,
          label: 'Card label',
          title: 'Thing',
          detail: 'Tomorrow, 2:00 pm',
        ),
      );
      expect(spoken, isNotEmpty, reason: kind.name);
      expect(spoken.length, lessThanOrEqualTo(kMaxSpokenChars));
    }
  });

  test('grams and minutes use the singular for one', () {
    expect(speakableText('1 g and 1 min'), '1 gram and 1 minute');
  });
}
