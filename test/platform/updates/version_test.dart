import 'package:aurora/platform/updates/updates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Version', () {
    test('parses plain, v-prefixed and suffixed versions', () {
      expect(Version.tryParse('1.2.3')!.parts, [1, 2, 3]);
      expect(Version.tryParse('v1.2')!.parts, [1, 2]);
      expect(Version.tryParse('1.2.0-rc1')!.parts, [1, 2]);
      expect(Version.tryParse('not-a-version'), isNull);
      expect(Version.tryParse(''), isNull);
    });

    test('compares as numbers, never as text', () {
      expect(Version.tryParse('1.10.0')! > Version.tryParse('1.9.0')!, isTrue);
      expect(Version.tryParse('1.9.0')! < Version.tryParse('1.10.0')!, isTrue);
      expect(Version.tryParse('2.0')! > Version.tryParse('1.99.99')!, isTrue);
      expect(Version.tryParse('1.2')! == Version.tryParse('1.2.0')!, isTrue);
      expect(Version.tryParse('1.2.1')! > Version.tryParse('1.2')!, isTrue);
    });
  });

  group('UpdateInfo.noteLines', () {
    test('splits notes into plain lines without markdown markers', () {
      final info = UpdateInfo(
        version: Version([1]),
        versionName: '1',
        apkUrl: 'https://github.com/x/y.apk',
        sha256Url: 'https://github.com/x/y.apk.sha256',
        notes: '# Head\n\n- first\n* second\nplain',
      );
      expect(info.noteLines, ['Head', 'first', 'second', 'plain']);
    });
  });
}
