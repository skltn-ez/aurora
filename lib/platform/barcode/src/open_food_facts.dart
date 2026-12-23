/// One lookup of a scanned barcode at Open Food Facts. The code in the
/// address is always a validated barcode, the request carries only the
/// User-Agent, and there are no automatic retries.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'gtin.dart';
import 'product.dart';

/// What one lookup found.
sealed class BarcodeLookupResult {
  const BarcodeLookupResult();
}

/// A product with enough values to show a result sheet.
final class BarcodeFound extends BarcodeLookupResult {
  const BarcodeFound(this.product);

  final FoodProduct product;
}

/// The database does not know the code, or knows it without usable values.
final class BarcodeNotFound extends BarcodeLookupResult {
  const BarcodeNotFound();
}

/// HTTP 429 or 503: the database asked us to wait.
final class BarcodeBusy extends BarcodeLookupResult {
  const BarcodeBusy();
}

/// No network, or the request timed out.
final class BarcodeOffline extends BarcodeLookupResult {
  const BarcodeOffline();
}

/// Anything else: a bad reply, a refused redirect or a bad code.
final class BarcodeLookupFailed extends BarcodeLookupResult {
  const BarcodeLookupFailed(this.reason);

  final String reason;
}

/// The lookup a screen calls. Tests replace it with a fake.
abstract interface class BarcodeLookup {
  Future<BarcodeLookupResult> lookup(String code, {required String appVersion});
}

/// The real lookup: one GET to world.openfoodfacts.org.
final class OpenFoodFactsLookup implements BarcodeLookup {
  OpenFoodFactsLookup({
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
    this.maxBytes = 1024 * 1024,
  }) : _client = client ?? http.Client();

  static const String host = 'world.openfoodfacts.org';
  static const String _fields =
      'code,product_name,brands,quantity,product_quantity,'
      'product_quantity_unit,serving_size,serving_quantity,'
      'serving_quantity_unit,nutriments';

  final http.Client _client;
  final Duration timeout;
  final int maxBytes;

  @override
  Future<BarcodeLookupResult> lookup(
    String code, {
    required String appVersion,
  }) async {
    final ValidBarcode? barcode = validateBarcode(code);
    if (barcode == null) {
      return const BarcodeLookupFailed('the number is not a barcode');
    }
    final Uri uri = Uri.https(
      host,
      '/api/v3/product/${lookupNumber(barcode)}',
      {'fields': _fields},
    );
    final String version = appVersion.trim().isEmpty
        ? '0.0.0'
        : appVersion.trim();
    final _Reply reply;
    try {
      reply = await _get(uri, 'Aurora/$version (Android)').timeout(timeout);
    } on TimeoutException {
      return const BarcodeOffline();
    } on SocketException {
      return const BarcodeOffline();
    } on http.ClientException {
      return const BarcodeOffline();
    } on IOException {
      return const BarcodeOffline();
    } on _TooLarge {
      return const BarcodeLookupFailed('the reply is too large');
    } on _BadRedirect {
      return const BarcodeLookupFailed('the reply redirects elsewhere');
    }

    final Map<String, Object?>? json = _decode(reply.body);
    final String? resultId = _resultId(json);

    if (reply.status == 429 || reply.status == 503) {
      return const BarcodeBusy();
    }
    if (reply.status == 404) {
      return resultId == 'product_not_found'
          ? const BarcodeNotFound()
          : const BarcodeLookupFailed('the database answered 404');
    }
    if (reply.status != 200) {
      return BarcodeLookupFailed('the database answered ${reply.status}');
    }
    if (json == null) {
      return const BarcodeLookupFailed('the reply is not JSON');
    }
    if (resultId == 'product_not_found') return const BarcodeNotFound();
    final FoodProduct? product = parseOpenFoodFactsProduct(
      json,
      code: barcode.code,
    );
    if (product == null) {
      return const BarcodeLookupFailed('the reply has no product');
    }
    return product.isUsable ? BarcodeFound(product) : const BarcodeNotFound();
  }

  Future<_Reply> _get(Uri start, String userAgent) async {
    Uri current = start;
    for (var hop = 0; hop <= 2; hop++) {
      if (current.scheme != 'https' || current.host != host) {
        throw const _BadRedirect();
      }
      final http.Request request = http.Request('GET', current)
        ..followRedirects = false
        ..headers['User-Agent'] = userAgent;
      final http.StreamedResponse response = await _client
          .send(request)
          .timeout(timeout);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final String? location = response.headers['location'];
        await response.stream.drain<void>();
        if (location == null) throw const _BadRedirect();
        final Uri next = current.resolve(location);
        if (next.scheme != 'https' || next.host != host) {
          throw const _BadRedirect();
        }
        current = next;
        continue;
      }
      if (response.statusCode == 429 || response.statusCode == 503) {
        // Busy is busy whatever its body says; do not read it.
        await response.stream.drain<void>();
        return _Reply(response.statusCode, Uint8List(0));
      }
      final Uint8List body = await _readLimited(response.stream);
      return _Reply(response.statusCode, body);
    }
    throw const _BadRedirect();
  }

  Future<Uint8List> _readLimited(Stream<List<int>> stream) async {
    final BytesBuilder builder = BytesBuilder(copy: false);
    await for (final List<int> chunk in stream.timeout(timeout)) {
      builder.add(chunk);
      if (builder.length > maxBytes) throw const _TooLarge();
    }
    return builder.takeBytes();
  }

  static Map<String, Object?>? _decode(Uint8List body) {
    try {
      final Object? decoded = jsonDecode(
        utf8.decode(body, allowMalformed: true),
      );
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String? _resultId(Map<String, Object?>? json) {
    final Object? result = json?['result'];
    if (result is Map) {
      final Object? id = result['id'];
      if (id is String) return id;
    }
    return null;
  }
}

final class _Reply {
  const _Reply(this.status, this.body);

  final int status;
  final Uint8List body;
}

final class _TooLarge implements Exception {
  const _TooLarge();
}

final class _BadRedirect implements Exception {
  const _BadRedirect();
}
