/// Requests to the voice services. The API key travels only in headers,
/// never in a URL, and errors carry a kind only — never a message, header,
/// body or URL — so a key cannot leak through an exception.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:http/http.dart' as http;

/// Why a voice call failed. Maps onto a fallback decision; none of these
/// values can contain the key.
enum VoiceCallErrorKind { badKey, offline, failed, cancelled }

/// A sanitized failure from a voice service call.
final class VoiceCallError implements Exception {
  const VoiceCallError(this.kind);

  final VoiceCallErrorKind kind;

  @override
  String toString() => 'VoiceCallError(${kind.name})';
}

/// A completed response: status plus raw body bytes.
final class VoiceCallResponse {
  const VoiceCallResponse(this.status, this.body);

  final int status;
  final Uint8List body;
}

/// True when a request to [url] may be sent at all.
///
/// Without [pinnedOrigin] (the built-in services) the scheme must be https.
/// With it (a user's own service), the scheme, host and port must match the
/// saved address exactly, and plain http is allowed only for a home-network
/// host. [allowHost] must accept the host in every case.
bool destinationAllowed(
  Uri url, {
  required bool Function(String host) allowHost,
  Uri? pinnedOrigin,
}) {
  if (!allowHost(url.host)) return false;
  final Uri? pin = pinnedOrigin;
  if (pin == null) return url.scheme == 'https';
  if (url.scheme != pin.scheme ||
      url.host != pin.host ||
      url.port != pin.port) {
    return false;
  }
  return url.scheme == 'https' ||
      (url.scheme == 'http' && isHomeHost(url.host));
}

/// Sends [request] once and buffers the body (up to [maxBytes]).
///
/// The destination must pass [destinationAllowed] before anything is sent.
/// Redirects are never followed: these APIs answer directly, and following
/// one could carry the auth header somewhere unexpected.
///
/// Socket, DNS, TLS and timeout failures become
/// [VoiceCallErrorKind.offline]; anything else unexpected becomes
/// [VoiceCallErrorKind.failed].
Future<VoiceCallResponse> voiceRequest(
  http.Client client,
  http.BaseRequest request, {
  required bool Function(String host) allowHost,
  Uri? pinnedOrigin,
  Duration timeout = const Duration(seconds: 45),
  int maxBytes = 32 * 1024 * 1024,
}) async {
  if (!destinationAllowed(
    request.url,
    allowHost: allowHost,
    pinnedOrigin: pinnedOrigin,
  )) {
    throw const VoiceCallError(VoiceCallErrorKind.failed);
  }
  request.followRedirects = false;
  if (!keyMayTravel(request.url)) {
    request.headers.removeWhere(
      (String name, _) => name.toLowerCase() == 'authorization',
    );
  }
  try {
    final http.StreamedResponse streamed = await client
        .send(request)
        .timeout(timeout);
    if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
      await streamed.stream.drain<void>();
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    final BytesBuilder bytes = BytesBuilder(copy: false);
    await for (final List<int> chunk in streamed.stream.timeout(timeout)) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw const VoiceCallError(VoiceCallErrorKind.failed);
      }
    }
    return VoiceCallResponse(streamed.statusCode, bytes.takeBytes());
  } on VoiceCallError {
    rethrow;
  } on TimeoutException {
    throw const VoiceCallError(VoiceCallErrorKind.offline);
  } on SocketException {
    throw const VoiceCallError(VoiceCallErrorKind.offline);
  } on http.ClientException {
    throw const VoiceCallError(VoiceCallErrorKind.offline);
  }
}

/// Reads a JSON object body; null when it is not one.
Map<String, Object?>? jsonObjectOf(Uint8List body) {
  try {
    final Object? decoded = jsonDecode(utf8.decode(body));
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Throws [VoiceCallError] for a non-2xx status.
void expectStatusOk(VoiceCallResponse response) {
  if (response.status >= 200 && response.status < 300) return;
  throw VoiceCallError(voiceErrorForStatus(response.status));
}

/// Maps an HTTP status to a call error for the keyed services: 401 and 403
/// mean the key was not accepted.
VoiceCallErrorKind voiceErrorForStatus(int status) =>
    status == 401 || status == 403
    ? VoiceCallErrorKind.badKey
    : VoiceCallErrorKind.failed;
