import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/platform/calendar/calendar.dart';

// The answer to the calendar prompt must come back to Dart. Activity
// Recognition results on Android are delivered to the Activity, not to a
// plugin, so the request is made through permission_handler, which returns
// the answer.

class FakePermissionSource implements CalendarPermissionSource {
  FakePermissionSource(this.state, {this.answer = 'granted'});

  String state;
  final String answer;
  int requests = 0;

  @override
  Future<String> current() async => state;

  @override
  Future<String> request() async {
    requests++;
    state = answer;
    return answer;
  }

  int settingsOpened = 0;

  @override
  Future<void> openSettings() async => settingsOpened++;
}

void main() {
  test('asking for calendar access returns the answer the user gave', () async {
    final source = FakePermissionSource('denied');
    final perms = CalendarPermissions(source);
    expect(await perms.state(), 'denied');

    expect(await perms.requestAccess(), 'granted');
    expect(source.requests, 1);
    expect(await perms.state(), 'granted');
  });

  test(
    'a refused prompt comes back as denied, and nothing is granted',
    () async {
      final source = FakePermissionSource('denied', answer: 'denied');
      final perms = CalendarPermissions(source);
      expect(await perms.requestAccess(), 'denied');
      expect(await perms.state(), 'denied');
    },
  );
}
