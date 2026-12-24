import 'package:aurora/online/online_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a build without the online flags has no online account', () {
    expect(onlineUrl, isEmpty);
    expect(onlineKey, isEmpty);
    expect(onlineAddress, isEmpty);
    expect(onlineConfigured, isFalse);
  });
}
