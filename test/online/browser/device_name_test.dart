import 'package:aurora/online/browser/device_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String chromeWindows =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  const String edgeWindows =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0';
  const String operaWindows =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 OPR/115.0.0.0';
  const String firefoxLinux =
      'Mozilla/5.0 (X11; Linux x86_64; rv:132.0) Gecko/20100101 Firefox/132.0';
  const String safariMac =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/17.6 Safari/605.1.15';
  const String chromeAndroid =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
  const String safariIphone =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 '
      'Safari/604.1';
  const String safariIpad =
      'Mozilla/5.0 (iPad; CPU OS 17_6 like Mac OS X) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1';

  test('names the browser and the system from the user agent', () {
    expect(browserDeviceName(chromeWindows), 'Chrome on Windows');
    expect(browserDeviceName(edgeWindows), 'Edge on Windows');
    expect(browserDeviceName(operaWindows), 'Opera on Windows');
    expect(browserDeviceName(firefoxLinux), 'Firefox on Linux');
    expect(browserDeviceName(safariMac), 'Safari on Mac');
    expect(browserDeviceName(chromeAndroid), 'Chrome on Android');
    expect(browserDeviceName(safariIphone), 'Safari on iPhone');
    expect(browserDeviceName(safariIpad), 'Safari on iPad');
  });

  test('falls back to Browser', () {
    expect(browserDeviceName('curl/8.5.0'), 'Browser');
  });
}
