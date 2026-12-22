/// HTTPS-only requests to the keyed voice services. The API key travels only
/// in headers, never in a URL, and errors carry a kind only — never a
/// message, header, body or URL — so a key cannot leak through an exception.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Why a keyed voice call failed. Maps onto a fallback decision; none of
/// these values can contain the key.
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

/// Sends [request] once and buffers the body (up to [maxBytes]).
///
/// The scheme must be `https` and [allowHost] must accept the host before
/// anything is sent. Redirects are not followed: these APIs answer directly,
/// and following one could carry the auth header somewhere unexpected.
///
/// Socket, DNS, TLS and timeout failures become
/// [VoiceCallErrorKind.offline]; anything else unexpected becomes
/// [VoiceCallErrorKind.failed].
Future<VoiceCallResponse> voiceRequest(
  http.Client client,
  http.BaseRequest request, {
  required bool Function(String host) allowHost,
  Duration timeout = const Duration(seconds: 45),
  int maxBytes = 32 * 1024 * 1024,
}) async {
  if (request.url.scheme != 'https' || !allowHost(request.url.host)) {
    throw const VoiceCallError(VoiceCallErrorKind.failed);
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

/// Maps an HTTP status to a call error for the keyed services: 401 and 403
/// mean the key was not accepted.
VoiceCallErrorKind voiceErrorForStatus(int status) =>
    status == 401 || status == 403
    ? VoiceCallErrorKind.badKey
    : VoiceCallErrorKind.failed;
