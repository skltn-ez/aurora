/// Email links from Aurora online, carried in the address fragment.
///
/// Supabase puts `access_token`, `refresh_token` and `type` in the hash, or
/// `error` and `error_code` when a link was used up. The router uses the same
/// hash for its pages, so these parameters are read and removed before the
/// router ever looks.
library;

enum IncomingLinkKind {
  /// Not an email link.
  none,

  /// The sign-up link was opened.
  emailConfirmed,

  /// The password reset link was opened.
  recovery,

  /// The link worked once already, or was refused.
  tooOld,
}

final class IncomingLink {
  const IncomingLink(
    this.kind, {
    this.accessToken,
    this.refreshToken,
    this.expiresInSeconds,
  });

  static const IncomingLink none = IncomingLink(IncomingLinkKind.none);

  final IncomingLinkKind kind;
  final String? accessToken;
  final String? refreshToken;
  final int? expiresInSeconds;

  bool get isLink => kind != IncomingLinkKind.none;
}

final class IncomingAddress {
  const IncomingAddress({required this.link, required this.hash});

  /// What the link asks the page to show.
  final IncomingLink link;

  /// The fragment with the link parameters removed, ready for the router.
  final String hash;
}

const Set<String> _linkParams = <String>{
  'access_token',
  'refresh_token',
  'expires_in',
  'expires_at',
  'token_type',
  'provider_token',
  'type',
  'error',
  'error_code',
  'error_description',
};

/// Reads an email link out of [fragment] and returns the fragment without it.
///
/// A plain route such as `#/money` is left exactly as it was.
IncomingAddress readIncomingAddress(String fragment) {
  if (fragment.isEmpty) {
    return const IncomingAddress(link: IncomingLink.none, hash: '');
  }
  final String raw = fragment.startsWith('#')
      ? fragment.substring(1)
      : fragment;
  if (raw.isEmpty) {
    return IncomingAddress(link: IncomingLink.none, hash: fragment);
  }

  // The router's pages live after `/`, for example `#/today?x=1`. Supabase
  // appends its parameters as a query string, either after the route or as
  // the whole fragment.
  String route = '';
  String query = raw;
  if (raw.startsWith('/')) {
    final int cut = raw.indexOf('?');
    if (cut < 0) {
      return IncomingAddress(link: IncomingLink.none, hash: fragment);
    }
    route = raw.substring(0, cut);
    query = raw.substring(cut + 1);
  } else if (!raw.contains('=')) {
    return IncomingAddress(link: IncomingLink.none, hash: fragment);
  }

  final Map<String, String> params;
  try {
    params = Uri(query: query).queryParameters;
  } catch (_) {
    return IncomingAddress(link: IncomingLink.none, hash: fragment);
  }
  if (!params.keys.any(_linkParams.contains)) {
    return IncomingAddress(link: IncomingLink.none, hash: fragment);
  }

  final String? errorCode = params['error_code'];
  final IncomingLink link;
  if (params.containsKey('error') || errorCode == 'otp_expired') {
    link = const IncomingLink(IncomingLinkKind.tooOld);
  } else if (params['type'] == 'recovery' &&
      (params['access_token'] ?? '').isNotEmpty) {
    link = IncomingLink(
      IncomingLinkKind.recovery,
      accessToken: params['access_token'],
      refreshToken: params['refresh_token'],
      expiresInSeconds: int.tryParse(params['expires_in'] ?? ''),
    );
  } else if ((params['access_token'] ?? '').isNotEmpty) {
    link = IncomingLink(
      IncomingLinkKind.emailConfirmed,
      accessToken: params['access_token'],
      refreshToken: params['refresh_token'],
      expiresInSeconds: int.tryParse(params['expires_in'] ?? ''),
    );
  } else {
    link = const IncomingLink(IncomingLinkKind.none);
  }
  if (link.kind == IncomingLinkKind.none) {
    return IncomingAddress(link: link, hash: fragment);
  }

  // A link that failed replaces the whole fragment. A good link keeps the
  // route it was sent to.
  final String clean = route.isEmpty ? '' : '#$route';
  return IncomingAddress(link: link, hash: clean);
}
