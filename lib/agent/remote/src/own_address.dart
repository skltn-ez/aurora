/// Address parsing, validation and home-network checks for OpenAI-compatible
/// services. Pure Dart: no network, no storage.
library;

enum OwnAddressProblem { badAddress, notHttps }

sealed class OwnAddressResult {
  const OwnAddressResult();
}

final class OwnAddressValid extends OwnAddressResult {
  const OwnAddressValid({
    required this.uri,
    required this.url,
    required this.name,
    required this.isHome,
  });

  /// Normalized base URI (scheme, host, port, base path without trailing slash).
  final Uri uri;

  /// Canonical string representation of [uri].
  final String url;

  /// Display name derived from the host.
  final String name;

  /// True when the host is on a local/home network.
  final bool isHome;

  @override
  String toString() => 'OwnAddressValid($name, isHome: $isHome)';
}

final class OwnAddressInvalid extends OwnAddressResult {
  const OwnAddressInvalid(this.problem);

  final OwnAddressProblem problem;

  @override
  String toString() => 'OwnAddressInvalid(${problem.name})';
}

const List<String> _endpointSuffixes = <String>[
  '/chat/completions',
  '/models',
  '/responses',
  '/audio/speech',
  '/audio/transcriptions',
];

/// Parses and normalizes an OpenAI-compatible base URL.
///
/// Rules:
/// - Trims whitespace.
/// - Allows `https`, or `http` only for a home network host.
/// - Refuses userinfo, query, fragment, invalid port, or empty host.
/// - Strips trailing slashes and pasted endpoint suffixes (`/chat/completions`,
///   `/models`, `/responses`, `/audio/speech`, `/audio/transcriptions`).
OwnAddressResult parseOwnAddress(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }
  final Uri? parsed = Uri.tryParse(trimmed);
  if (parsed == null) {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }
  final String scheme = parsed.scheme;
  if (scheme != 'https' && scheme != 'http') {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }
  if (!parsed.hasAuthority ||
      parsed.host.isEmpty ||
      parsed.userInfo.isNotEmpty ||
      parsed.authority.contains('@') ||
      parsed.hasQuery ||
      parsed.hasFragment ||
      trimmed.contains('?') ||
      trimmed.contains('#')) {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }
  if (parsed.hasPort && (parsed.port <= 0 || parsed.port > 65535)) {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }

  String host = parsed.host;
  if (host.startsWith('[') && host.endsWith(']') && host.length > 2) {
    host = host.substring(1, host.length - 1);
  }
  if (host.isEmpty ||
      (!host.contains(':') &&
          (host.startsWith('.') ||
              host.endsWith('.') ||
              host.contains('..')))) {
    return const OwnAddressInvalid(OwnAddressProblem.badAddress);
  }
  final bool home = isHomeHost(host);
  if (scheme == 'http' && !home) {
    return const OwnAddressInvalid(OwnAddressProblem.notHttps);
  }

  String path = _stripTrailingSlashes(parsed.path);
  final String lowerPath = path.toLowerCase();
  for (final String suffix in _endpointSuffixes) {
    if (lowerPath == suffix || lowerPath.endsWith(suffix)) {
      path = path.substring(0, path.length - suffix.length);
      path = _stripTrailingSlashes(path);
      break;
    }
  }

  final Uri normalized = Uri(
    scheme: scheme,
    host: host,
    port: parsed.hasPort ? parsed.port : null,
    path: path,
  );
  return OwnAddressValid(
    uri: normalized,
    url: normalized.toString(),
    name: ownNameFromHost(host),
    isHome: home,
  );
}

String _stripTrailingSlashes(String path) {
  int end = path.length;
  while (end > 0 && path.codeUnitAt(end - 1) == 47) {
    end--;
  }
  return end == path.length ? path : path.substring(0, end);
}

/// True when [host] is `localhost`, `*.local`, or a real numeric address in
/// `127/8`, `10/8`, `172.16/12`, `192.168/16`, `169.254/16`, `::1`, `fc00::/7`,
/// or `fe80::/10`.
bool isHomeHost(String host) {
  if (host.isEmpty) return false;
  String h = host.toLowerCase();
  if (h.startsWith('[') && h.endsWith(']') && h.length > 2) {
    h = h.substring(1, h.length - 1);
  }
  if (h == 'localhost') return true;
  if (h.endsWith('.local')) {
    final String prefix = h.substring(0, h.length - '.local'.length);
    if (prefix.isNotEmpty &&
        !prefix.startsWith('.') &&
        !prefix.endsWith('.') &&
        !prefix.contains('..')) {
      return true;
    }
    return false;
  }
  final List<int>? v4 = _tryParseIpv4(h);
  if (v4 != null) {
    return _isPrivateIpv4(v4);
  }
  final List<int>? v6 = _tryParseIpv6(h);
  if (v6 != null) {
    return _isPrivateIpv6(v6);
  }
  return false;
}

/// Whether a key may be sent to [uri]. Plain http can be read by anyone on
/// the same network, so a key only goes over https, or to this phone itself.
bool keyMayTravel(Uri uri) => uri.scheme == 'https' || _isThisDevice(uri.host);

bool _isThisDevice(String host) {
  final String h = host.toLowerCase();
  if (h == 'localhost') return true;
  final List<int>? v4 = _tryParseIpv4(h);
  if (v4 != null) return v4[0] == 127;
  final List<int>? v6 = _tryParseIpv6(h);
  return v6 != null && v6[15] == 1 && v6.take(15).every((int b) => b == 0);
}

/// [headers] for a request to [uri], without the key when it may not travel.
Map<String, String> withoutOpenKey(Uri uri, Map<String, String> headers) =>
    keyMayTravel(uri)
    ? headers
    : <String, String>{
        for (final MapEntry<String, String> e in headers.entries)
          if (e.key.toLowerCase() != 'authorization') e.key: e.value,
      };

List<int>? _tryParseIpv4(String host) {
  try {
    return Uri.parseIPv4Address(host);
  } on FormatException {
    return null;
  }
}

List<int>? _tryParseIpv6(String host) {
  if (!host.contains(':')) return null;
  try {
    return Uri.parseIPv6Address(host);
  } on FormatException {
    return null;
  }
}

bool _isPrivateIpv4(List<int> b) {
  final int a = b[0];
  final int second = b[1];
  if (a == 127) return true; // 127.0.0.0/8
  if (a == 10) return true; // 10.0.0.0/8
  if (a == 172 && second >= 16 && second <= 31) return true; // 172.16.0.0/12
  if (a == 192 && second == 168) return true; // 192.168.0.0/16
  if (a == 169 && second == 254) return true; // 169.254.0.0/16
  return false;
}

bool _isPrivateIpv6(List<int> b) {
  // ::1
  bool isLoopback = b[15] == 1;
  for (int i = 0; i < 15 && isLoopback; i++) {
    if (b[i] != 0) isLoopback = false;
  }
  if (isLoopback) return true;

  // ::ffff:a.b.c.d (IPv4-mapped IPv6)
  bool isMappedV4 = b[10] == 0xff && b[11] == 0xff;
  for (int i = 0; i < 10 && isMappedV4; i++) {
    if (b[i] != 0) isMappedV4 = false;
  }
  if (isMappedV4) {
    return _isPrivateIpv4(b.sublist(12, 16));
  }

  // fc00::/7 (fc00..fdff)
  if ((b[0] & 0xfe) == 0xfc) return true;

  // fe80::/10 (fe80..febf)
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true;

  return false;
}

/// True when [a] and [b] share the exact same scheme, host, and effective port.
bool sameOwnOrigin(Uri a, Uri b) =>
    a.scheme == b.scheme && a.host == b.host && a.port == b.port;

/// True when [urlA] and [urlB] parse and share the exact same scheme, host, and
/// effective port.
bool sameOwnUrlOrigin(String urlA, String urlB) {
  final Uri? a = Uri.tryParse(urlA);
  final Uri? b = Uri.tryParse(urlB);
  if (a == null || b == null) return false;
  return sameOwnOrigin(a, b);
}

/// Builds an endpoint URI by appending [endpointPath] (e.g. `'/models'`) to
/// the saved base [baseUri], preserving exact scheme, host, port and base path.
Uri ownEndpointUri(Uri baseUri, String endpointPath) {
  final String cleanEndpoint = endpointPath.startsWith('/')
      ? endpointPath
      : '/$endpointPath';
  return baseUri.replace(path: '${baseUri.path}$cleanEndpoint');
}

/// Derives a display name from a validated [host].
String ownNameFromHost(String host) {
  if (isHomeHost(host)) return 'My server';
  final List<String> parts = host
      .split('.')
      .where((String p) => p.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) return 'My service';
  final String main = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  if (main.isEmpty) return 'My service';
  return main[0].toUpperCase() + main.substring(1);
}
