/// What the event sheet reads from the phone's calendar when it opens: the
/// notes and how the event repeats. Read live and never stored, so meeting
/// codes in the notes stay in the calendar.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

class EventDetails {
  const EventDetails({this.notes, this.repeats});

  /// The description as plain text, null when there is none.
  final String? notes;

  /// `Repeats every week`, null for an event that happens once.
  final String? repeats;
}

/// Which stored event to read: its calendar id and its key there.
typedef EventDetailsKey = ({String source, String externalId});

/// The details of one event. Null until the shell connects it, in the browser
/// version, and when the calendar can't be read.
final eventDetailsProvider = FutureProvider.autoDispose
    .family<EventDetails?, EventDetailsKey>((ref, key) async => null);

/// A calendar description as plain text: Google's HTML and Aurora's own
/// markers removed. Null when nothing is left.
String? plainNotes(String? description) {
  String text = (description ?? '').replaceAll(
    RegExp(r'\[aurora:(task|copy) [^\]]*\]'),
    '',
  );
  if (RegExp(r'</?[a-zA-Z][^>]*>').hasMatch(text)) {
    text = text
        .replaceAll(
          RegExp(r'<br\s*/?>|</(p|div|li|h\d)>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
        .replaceAll(RegExp(r'</?[a-zA-Z][^>]*>'), '');
  }
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return text.isEmpty ? null : text;
}

/// An RFC 5545 rule in words, such as `Repeats every 2 weeks`. Null when the
/// event does not repeat or the rule is not understood.
String? repeatText(String? rrule) {
  final String rule = (rrule ?? '').toUpperCase();
  final String? unit = switch (RegExp(r'FREQ=(\w+)')
      .firstMatch(rule)
      ?.group(1)) {
    'DAILY' => 'day',
    'WEEKLY' => 'week',
    'MONTHLY' => 'month',
    'YEARLY' => 'year',
    _ => null,
  };
  if (unit == null) return null;
  final int every =
      int.tryParse(
        RegExp(r'INTERVAL=(\d+)').firstMatch(rule)?.group(1) ?? '',
      ) ??
      1;
  return every <= 1 ? 'Repeats every $unit' : 'Repeats every $every ${unit}s';
}
