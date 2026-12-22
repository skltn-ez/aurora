import 'package:aurora/platform/updates/src/http_guard.dart';
import 'package:aurora/platform/updates/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('the first address must be a GitHub host too', () async {
    var asked = false;
    final client = MockClient((_) async {
      asked = true;
      return http.Response('x', 200);
    });
    await expectLater(
      guardedStream(
        client,
        Uri.parse('https://evil.example/aurora-9.9.9.apk'),
        allowHost: isGitHubHost,
      ),
      throwsA(isA<UpdateDownloadFailed>()),
    );
    expect(asked, isFalse);
  });
}
