/// The one place where the app talks to an AI service over HTTPS.
///
/// Keys go only in headers, never in URLs. Errors never include a header,
/// body or URL, so a key cannot leak through an exception.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:http/http.dart' as http;

typedef AiSleep = Future<void> Function(Duration duration);

final class AiResponse {
  AiResponse(this.status, this.body, {this.retryAfter});

  final int status;
  final Uint8List body;
  final Duration? retryAfter;

  late final Map<String, Object?>? json = _decode();

  Map<String, Object?>? _decode() {
    try {
      final Object? decoded = jsonDecode(
        utf8.decode(body, allowMalformed: true),
      );
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}

/// Only these failures are retried once. Quota and billing errors are not.
const Set<AiErrorKind> _retriable = <AiErrorKind>{
  AiErrorKind.rateLimited,
  AiErrorKind.server,
};

final class AiTransport {
  AiTransport({
    required this.client,
    this.timeout = const Duration(seconds: 60),
    this.maxResponseBytes = 2 * 1024 * 1024,
    this.maxRetryAfter = const Duration(seconds: 30),
    AiSleep? sleep,
    DateTime Function()? clock,
  }) : _sleep = sleep ?? Future<void>.delayed,
       _clock = clock ?? DateTime.now;

  final http.Client client;
  final Duration timeout;
  final int maxResponseBytes;

  /// A longer retry-after is not waited for; the caller reports rate limiting.
  final Duration maxRetryAfter;
  final AiSleep _sleep;

  /// The clock used to read HTTP-date `retry-after` values. Tests fix it.
  final DateTime Function() _clock;

  /// Sends one request. Retries once on 429 or 5xx, waiting for retry-after
  /// when the service gives it and one second otherwise.
  Future<AiResponse> send({
    required AiService service,
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    AiCancelToken? cancel,
  }) async {
    final bool allowedScheme =
        uri.scheme == 'https' ||
        (service == AiService.own &&
            uri.scheme == 'http' &&
            isHomeHost(uri.host));
    if (!allowedScheme) {
      throw AiError(AiErrorKind.badRequest, service: service);
    }
    for (int attempt = 1; ; attempt++) {
      final AiResponse response = await _once(
        service: service,
        method: method,
        uri: uri,
        headers: withoutOpenKey(uri, headers),
        body: body,
        cancel: cancel,
      );
      final bool retriable =
          (response.status == 429 || response.status >= 500) &&
          _retriable.contains(failureFor(service, response).kind);
      if (!retriable || attempt >= 2) {
        return response;
      }
      final Duration wait = response.retryAfter ?? const Duration(seconds: 1);
      if (wait > maxRetryAfter) {
        return response;
      }
      final Future<void> pause = _sleep(wait);
      if (cancel == null) {
        await pause;
      } else {
        await cancel.race(pause);
      }
    }
  }

  Future<AiResponse> _once({
    required AiService service,
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    AiCancelToken? cancel,
  }) async {
    // An abortable request closes the connection when [cancel] fires, not
    // just the answer the caller is waiting for.
    final http.AbortableRequest request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: cancel?.abortTrigger,
    )..followRedirects = false;
    request.headers.addAll(headers);
    if (body != null) {
      request.body = body;
    }

    Future<AiResponse> run() async {
      final http.StreamedResponse streamed = await client.send(request);
      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        await streamed.stream.drain<void>();
        throw AiError(AiErrorKind.badRequest, service: service);
      }
      final BytesBuilder bytes = BytesBuilder(copy: false);
      await for (final List<int> chunk in streamed.stream) {
        bytes.add(chunk);
        if (bytes.length > maxResponseBytes) {
          throw AiError(AiErrorKind.tooLarge, service: service);
        }
      }
      return AiResponse(
        streamed.statusCode,
        bytes.takeBytes(),
        retryAfter: _retryAfter(streamed.headers['retry-after'], _clock()),
      );
    }

    try {
      final Future<AiResponse> pending = run().timeout(timeout);
      return cancel == null ? await pending : await cancel.race(pending);
    } on AiError catch (e) {
      throw AiError(e.kind, service: service, retryAfter: e.retryAfter);
    } on http.RequestAbortedException {
      // The abort trigger fired: the connection is already closed.
      throw AiError(AiErrorKind.cancelled, service: service);
    } on TimeoutException {
      throw AiError(AiErrorKind.timeout, service: service);
    } catch (_) {
      // Socket, DNS and TLS failures all mean the service could not be reached.
      // The original error is dropped on purpose: it may carry the URL.
      throw AiError(AiErrorKind.offline, service: service);
    }
  }
}

/// Parses `retry-after`: either a number of seconds or an HTTP date
/// ("Wed, 21 Oct 2015 07:28:00 GMT"). Anything else is ignored.
Duration? _retryAfter(String? raw, DateTime now) {
  if (raw == null) {
    return null;
  }
  final String value = raw.trim();
  final int? seconds = int.tryParse(value);
  if (seconds != null) {
    return seconds < 0 ? null : Duration(seconds: seconds);
  }
  final DateTime? date = _httpDate(value);
  if (date == null) {
    return null;
  }
  final Duration delay = date.difference(now);
  return delay.isNegative ? Duration.zero : delay;
}

const Map<String, int> _httpMonths = <String, int>{
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

int? _httpMonth(String name) => _httpMonths[name.toLowerCase()];

/// Parses the three HTTP-date formats (IMF-fixdate, RFC 850, asctime) into a
/// UTC instant. Returns null for anything else.
DateTime? _httpDate(String value) {
  String rest = value.trim();
  // IMF-fixdate and RFC 850 start with a weekday name: drop it.
  final int comma = rest.indexOf(',');
  if (comma >= 0) {
    rest = rest.substring(comma + 1).trim();
  }
  // "06 Nov 1994 08:49:37 GMT" or "06-Nov-94 08:49:37 GMT".
  final RegExpMatch? dayFirst = RegExp(
    r'^(\d{1,2})[\s-]([A-Za-z]{3})[\s-](\d{2,4})\s+'
    r'(\d{1,2}):(\d{2}):(\d{2})\s+(?:GMT|UT|UTC)\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (dayFirst != null) {
    return _utcDateTime(
      dayFirst.group(3)!,
      _httpMonth(dayFirst.group(2)!),
      dayFirst.group(1)!,
      dayFirst.group(4)!,
      dayFirst.group(5)!,
      dayFirst.group(6)!,
    );
  }
  // asctime: "Nov  6 08:49:37 1994" (always GMT).
  final RegExpMatch? monthFirst = RegExp(
    r'^([A-Za-z]{3})\s+(\d{1,2})\s+(\d{1,2}):(\d{2}):(\d{2})\s+(\d{4})\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (monthFirst != null) {
    return _utcDateTime(
      monthFirst.group(6)!,
      _httpMonth(monthFirst.group(1)!),
      monthFirst.group(2)!,
      monthFirst.group(3)!,
      monthFirst.group(4)!,
      monthFirst.group(5)!,
    );
  }
  return null;
}

DateTime? _utcDateTime(
  String yearRaw,
  int? month,
  String dayRaw,
  String hourRaw,
  String minuteRaw,
  String secondRaw,
) {
  if (month == null) {
    return null;
  }
  int year = int.parse(yearRaw);
  if (yearRaw.length == 2) {
    year += year < 70 ? 2000 : 1900;
  }
  final DateTime date = DateTime.utc(
    year,
    month,
    int.parse(dayRaw),
    int.parse(hourRaw),
    int.parse(minuteRaw),
    int.parse(secondRaw),
  );
  // Reject overflow like "32 Nov" or "25:00".
  if (date.year != year ||
      date.month != month ||
      date.day != int.parse(dayRaw) ||
      date.hour != int.parse(hourRaw) ||
      date.minute != int.parse(minuteRaw) ||
      date.second != int.parse(secondRaw)) {
    return null;
  }
  return date;
}

/// Maps a failed response to a typed error. Only the status and the error
/// type or code are read; the message text is used for matching and dropped.
AiError failureFor(AiService service, AiResponse response) {
  final String text = _errorText(response.json);
  final AiErrorKind kind = switch (response.status) {
    403
        when service == AiService.gemini &&
            _has(text, const ['denied access', 'verification_required']) =>
      AiErrorKind.accessBlocked,
    401 || 403 => AiErrorKind.badKey,
    402 => AiErrorKind.noCredit,
    404 => AiErrorKind.unknownModel,
    429 =>
      _has(text, const ['quota', 'credit', 'billing', 'spend'])
          ? AiErrorKind.noCredit
          : AiErrorKind.rateLimited,
    400 =>
      _has(text, const ['credit', 'spend', 'billing', 'quota'])
          ? AiErrorKind.noCredit
          : _has(text, const ['api key', 'api_key', 'api-key'])
          ? AiErrorKind.badKey
          : AiErrorKind.badRequest,
    >= 500 => AiErrorKind.server,
    _ => AiErrorKind.badRequest,
  };
  return AiError(
    kind,
    service: service,
    retryAfter: kind == AiErrorKind.rateLimited ? response.retryAfter : null,
  );
}

String _errorText(Map<String, Object?>? json) {
  if (json == null) {
    return '';
  }
  final Object? error = json['error'];
  if (error is! Map<String, Object?>) {
    return '';
  }
  final StringBuffer out = StringBuffer();
  for (final String key in const ['type', 'code', 'status', 'message']) {
    final Object? v = error[key];
    if (v is String) {
      out.write(' ${v.toLowerCase()}');
    }
  }
  final Object? details = error['details'];
  if (details is List<Object?>) {
    for (final Object? d in details) {
      if (d is Map<String, Object?> && d['reason'] is String) {
        out.write(' ${(d['reason']! as String).toLowerCase()}');
      }
    }
  }
  return out.toString();
}

bool _has(String text, List<String> words) =>
    words.any((String w) => text.contains(w));
