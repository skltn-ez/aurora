import 'package:aurora/ui/talk/talk_text_format.dart';
import 'package:flutter_test/flutter_test.dart';

String _plain(String source) =>
    parseTalkText(source).map((TalkBlock b) => b.plainText).join('|');

void main() {
  test('blank lines make separate paragraphs', () {
    final List<TalkBlock> blocks = parseTalkText('First line.\n\nSecond line.');
    expect(blocks, hasLength(2));
    expect(
      blocks.every((TalkBlock b) => b.kind == TalkBlockKind.paragraph),
      isTrue,
    );
    expect(blocks.map((TalkBlock b) => b.plainText), <String>[
      'First line.',
      'Second line.',
    ]);
  });

  test('a single line break stays', () {
    expect(_plain('Monday: rice\nTuesday: dal'), 'Monday: rice\nTuesday: dal');
  });

  test('a long single paragraph stays as written', () {
    const String text =
        'One long sentence that keeps going, with commas, a - b, 3 * 4 '
        'and snake_case all left exactly as written.';
    final List<TalkBlock> blocks = parseTalkText(text);
    expect(blocks, hasLength(1));
    expect(blocks.single.plainText, text);
  });

  test('dashes, stars, bullets and numbers become rows with markers', () {
    final List<TalkBlock> blocks = parseTalkText(
      '- one\n* two\n• three\n1. four',
    );
    expect(blocks, hasLength(4));
    expect(
      blocks.every((TalkBlock b) => b.kind == TalkBlockKind.listItem),
      isTrue,
    );
    expect(blocks.map((TalkBlock b) => b.marker), <String>[
      '•',
      '•',
      '•',
      '1.',
    ]);
    expect(blocks.map((TalkBlock b) => b.plainText), <String>[
      'one',
      'two',
      'three',
      'four',
    ]);
  });

  test('a line that is only a heading becomes medium weight text', () {
    final List<TalkBlock> blocks = parseTalkText('# Today\nSome words.');
    expect(blocks.first.kind, TalkBlockKind.heading);
    expect(blocks.first.plainText, 'Today');
    expect(blocks.last.kind, TalkBlockKind.paragraph);
  });

  test('**bold** is bold and another ** round is normal', () {
    final List<TalkBlock> blocks = parseTalkText(
      'Eat **dal** and **rice** now.',
    );
    final List<TalkSpan> spans = blocks.single.spans;
    expect(spans.map((TalkSpan s) => s.text).join(), 'Eat dal and rice now.');
    expect(
      spans.where((TalkSpan s) => s.bold).map((TalkSpan s) => s.text),
      <String>['dal', 'rice'],
    );
  });

  test('other Markdown signs are removed', () {
    expect(_plain('Use `code` here.'), 'Use code here.');
    expect(_plain('This is _important_ text.'), 'This is important text.');
    expect(_plain('This is ~~old~~ news.'), 'This is old news.');
    expect(_plain('> quoted words'), 'quoted words');
    expect(
      _plain('| Name | Time |\n|---|---|\n| Gym | 6 pm |'),
      'Name, Time|Gym, 6 pm',
    );
    expect(_plain('See [the guide](https://example.com).'), 'See the guide.');
  });

  test('Markdown lookalikes stay as they are', () {
    expect(_plain('3 * 4 = 12'), '3 * 4 = 12');
    expect(_plain('my snake_case_name'), 'my snake_case_name');
    expect(_plain('a - b'), 'a - b');
  });

  test('an unfinished ** is dropped', () {
    expect(_plain('This is **unfinished'), 'This is unfinished');
    expect(_plain('**one** and **two'), 'one and two');
  });

  test('odd input does not throw or show stray markers', () {
    expect(_plain(''), '');
    expect(_plain('\n\n'), '');
    expect(_plain('**'), '');
    expect(_plain('#'), '#');
    expect(_plain('|'), '');
    expect(_plain('- '), '-');
    expect(_plain('1. '), '1.');
    expect(_plain('**a **b** c**'), 'a b c');
  });
}
