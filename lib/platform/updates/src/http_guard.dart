/// HTTPS-only fetching with redirects followed by hand, so every hop can
/// be checked against an allowed-host rule before it is requested.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'states.dart';

/// A buffered reply grew past the caller's size limit.
final class ResponseTooLarge implements Exception {
  const ResponseTooLarge(this.maxBytes);

  final int maxBytes;

  @override
  String toString() => 'response body is over $maxBytes bytes';
}

/// True for `github.com` and any of its subdomains, plus
/// `githubusercontent.com` — where GitHub serves release assets from.
bool isGitHubHost(String host) =>
    host == 'github.com' ||
    host.endsWith('.github.com') ||
    host == 'githubusercontent.com' ||
    host.endsWith('.githubusercontent.com');

/// Sends a GET for [uri] and returns the final [http.StreamedResponse].
///
/// Redirects are never followed automatically: each `Location` must resolve
/// to an `https` URL whose host passes [allowHost], up to [maxRedirects]
/// hops. The response body is left unread for the caller to consume.
///
/// Throws [UpdateDownloadFailed] for a refused scheme or host, too many
/// redirects, or a missing `Location`; socket and timeout errors propagate
/// as [http.ClientException]/[TimeoutException] for the caller to map.
Future<http.StreamedResponse> guardedStream(
  http.Client client,
  Uri uri, {
  required bool Function(String host) allowHost,
  Map<String, String>? headers,
  int maxRedirects = 5,
}) async {
  var current = uri;
  for (var hop = 0; hop <= maxRedirects; hop++) {
    // Every address is checked, not just redirects: the first URL must be
    // HTTPS on an allowed host before any request is sent.
    if (current.scheme != 'https') {
      throw UpdateDownloadFailed('refused non-HTTPS URL: $current');
    }
    if (!allowHost(current.host)) {
      throw UpdateDownloadFailed('refused host: ${current.host}');
    }
    final request = http.Request('GET', current)
      ..followRedirects = false
      ..headers.addAll(headers ?? const {});
    final response = await client.send(request);
    final status = response.statusCode;
    if (status >= 300 && status < 400) {
      final location = response.headers['location'];
      await response.stream.drain<void>();
      if (location == null) {
        throw const UpdateDownloadFailed('redirect without a location');
      }
      final next = current.resolve(location);
      if (next.scheme != 'https' || !allowHost(next.host)) {
        throw UpdateDownloadFailed(
          'redirect to a non-GitHub host refused: ${next.host}',
        );
      }
      current = next;
      continue;
    }
    return response;
  }
  throw const UpdateDownloadFailed('too many redirects');
}

/// Like [guardedStream] but buffers the whole body into a
/// [http.Response]. Used for the small update metadata reply.
///
/// When [maxBytes] is set, a reply whose body is larger throws
/// [ResponseTooLarge] without reading the rest.
Future<http.Response> guardedGet(
  http.Client client,
  Uri uri, {
  required bool Function(String host) allowHost,
  Map<String, String>? headers,
  Duration? timeout,
  int? maxBytes,
}) async {
  final effectiveTimeout = timeout ?? const Duration(seconds: 30);
  final streamed = await guardedStream(
    client,
    uri,
    allowHost: allowHost,
    headers: headers,
  ).timeout(effectiveTimeout);
  final declared = streamed.contentLength;
  if (maxBytes != null && declared != null && declared > maxBytes) {
    await streamed.stream.listen((_) {}).cancel();
    throw ResponseTooLarge(maxBytes);
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in streamed.stream.timeout(effectiveTimeout)) {
    bytes.add(chunk);
    if (maxBytes != null && bytes.length > maxBytes) {
      // Leaving the loop cancels the subscription and releases the
      // connection.
      throw ResponseTooLarge(maxBytes);
    }
  }
  return http.Response.bytes(
    bytes.takeBytes(),
    streamed.statusCode,
    headers: streamed.headers,
    isRedirect: streamed.isRedirect,
    persistentConnection: streamed.persistentConnection,
    reasonPhrase: streamed.reasonPhrase,
    request: streamed.request,
  );
}
