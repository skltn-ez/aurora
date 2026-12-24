/// The name the phone shows for this browser, such as "Chrome on Windows".
library;

/// Builds a short device name from a browser user agent.
String browserDeviceName(String userAgent) {
  final String ua = userAgent;
  String browser = '';
  if (ua.contains('Edg/') || ua.contains('EdgA/') || ua.contains('EdgiOS/')) {
    browser = 'Edge';
  } else if (ua.contains('OPR/') || ua.contains('Opera')) {
    browser = 'Opera';
  } else if (ua.contains('Firefox/') || ua.contains('FxIOS/')) {
    browser = 'Firefox';
  } else if (ua.contains('Chrome/') || ua.contains('CriOS/')) {
    browser = 'Chrome';
  } else if (ua.contains('Safari/')) {
    browser = 'Safari';
  }

  String system = '';
  if (ua.contains('iPhone')) {
    system = 'iPhone';
  } else if (ua.contains('iPad')) {
    system = 'iPad';
  } else if (ua.contains('Android')) {
    system = 'Android';
  } else if (ua.contains('Windows')) {
    system = 'Windows';
  } else if (ua.contains('Mac OS X') || ua.contains('Macintosh')) {
    system = 'Mac';
  } else if (ua.contains('Linux')) {
    system = 'Linux';
  }

  if (browser.isEmpty && system.isEmpty) return 'Browser';
  if (browser.isEmpty) return system;
  if (system.isEmpty) return browser;
  return '$browser on $system';
}
