import 'dart:convert';
import 'dart:io';

import 'package:aurora/platform/barcode/barcode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _code = '4006381333931';

String _foundBody() => jsonEncode(<String, Object?>{
  'code': _code,
  'result': <String, Object?>{'id': 'product_found'},
  'product': <String, Object?>{
    'code': _code,
    'product_name': 'Sample spread',
    'brands': 'Sample brand',
    'quantity': '400 g',
    'nutriments': <String, Object?>{
      'energy-kcal_100g': '500',
      'proteins_100g': '5',
    },
  },
});

Future<BarcodeLookupResult> _lookup(
  MockClient client,
  String code, {
  Duration timeout = const Duration(seconds: 10),
  int maxBytes = 1024 * 1024,
}) => OpenFoodFactsLookup(
  client: client,
  timeout: timeout,
  maxBytes: maxBytes,
).lookup(code, appVersion: '1.2.3');

void main() {
  test('asks the v3 endpoint with only the User-Agent', () async {
    late http.Request seen;
    final MockClient client = MockClient((http.Request request) async {
      seen = request;
      return http.Response(_foundBody(), 200);
    });

    final BarcodeLookupResult result = await _lookup(client, _code);

    expect(result, isA<BarcodeFound>());
    expect(seen.method, 'GET');
    expect(seen.url.scheme, 'https');
    expect(seen.url.host, 'world.openfoodfacts.org');
    expect(seen.url.path, '/api/v3/product/$_code');
    expect(
      seen.url.queryParameters['fields'],
      'code,product_name,brands,quantity,product_quantity,'
      'product_quantity_unit,serving_size,serving_quantity,'
      'serving_quantity_unit,nutriments',
    );
    expect(
      seen.headers['user-agent'] ?? seen.headers['User-Agent'],
      'Aurora/1.2.3 (Android)',
    );
    expect(seen.headers.containsKey('cookie'), isFalse);
    expect(seen.headers.containsKey('authorization'), isFalse);
    final FoodProduct product = (result as BarcodeFound).product;
    expect(product.name, 'Sample spread');
    expect(product.per100!.kcal, 500);
  });

  test('a 404 with product_not_found is not found', () async {
    final MockClient client = MockClient(
      (http.Request request) async => http.Response(
        jsonEncode(<String, Object?>{
          'result': <String, Object?>{'id': 'product_not_found'},
        }),
        404,
      ),
    );
    expect(await _lookup(client, _code), isA<BarcodeNotFound>());
  });

  test('a 404 without that id is a failure', () async {
    final MockClient client = MockClient(
      (http.Request request) async => http.Response('nope', 404),
    );
    expect(await _lookup(client, _code), isA<BarcodeLookupFailed>());
  });

  test('429 and 503 mean the database is busy', () async {
    for (final int status in <int>[429, 503]) {
      final MockClient client = MockClient(
        (http.Request request) async => http.Response('busy', status),
      );
      expect(await _lookup(client, _code), isA<BarcodeBusy>());
    }
  });

  test('a 200 with product_not_found is not found', () async {
    final MockClient client = MockClient(
      (http.Request request) async => http.Response(
        jsonEncode(<String, Object?>{
          'result': <String, Object?>{'id': 'product_not_found'},
        }),
        200,
      ),
    );
    expect(await _lookup(client, _code), isA<BarcodeNotFound>());
  });

  test('a product without usable values is not found', () async {
    final MockClient client = MockClient(
      (http.Request request) async => http.Response(
        jsonEncode(<String, Object?>{
          'result': <String, Object?>{'id': 'product_found'},
          'product': <String, Object?>{
            'product_name': 'Empty',
            'nutriments': <String, Object?>{},
          },
        }),
        200,
      ),
    );
    expect(await _lookup(client, _code), isA<BarcodeNotFound>());
  });

  test('a 500 is a failure', () async {
    final MockClient client = MockClient(
      (http.Request request) async => http.Response('oops', 500),
    );
    expect(await _lookup(client, _code), isA<BarcodeLookupFailed>());
  });

  test('no network and a timeout mean offline', () async {
    final MockClient broken = MockClient(
      (http.Request request) async => throw http.ClientException('down'),
    );
    expect(await _lookup(broken, _code), isA<BarcodeOffline>());

    final MockClient socket = MockClient(
      (http.Request request) async => throw const SocketException('down'),
    );
    expect(await _lookup(socket, _code), isA<BarcodeOffline>());

    final MockClient slow = MockClient((http.Request request) async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      return http.Response(_foundBody(), 200);
    });
    expect(
      await _lookup(slow, _code, timeout: const Duration(milliseconds: 10)),
      isA<BarcodeOffline>(),
    );
  });

  test('a body over the limit is refused', () async {
    final MockClient client = MockClient(
      (http.Request request) async =>
          http.Response(List<String>.filled(200, 'x').join(), 200),
    );
    expect(
      await _lookup(client, _code, maxBytes: 100),
      isA<BarcodeLookupFailed>(),
    );
  });

  test('a redirect to another host is refused', () async {
    var calls = 0;
    final MockClient client = MockClient((http.Request request) async {
      calls++;
      return http.Response(
        '',
        302,
        headers: <String, String>{'location': 'https://example.com/elsewhere'},
      );
    });
    expect(await _lookup(client, _code), isA<BarcodeLookupFailed>());
    expect(calls, 1);
  });

  test('a redirect on the same host is followed', () async {
    var calls = 0;
    final MockClient client = MockClient((http.Request request) async {
      calls++;
      if (calls == 1) {
        return http.Response(
          '',
          302,
          headers: <String, String>{
            'location': 'https://world.openfoodfacts.org/api/v3/product/$_code',
          },
        );
      }
      return http.Response(_foundBody(), 200);
    });
    expect(await _lookup(client, _code), isA<BarcodeFound>());
    expect(calls, 2);
  });

  test('only a validated barcode reaches the address', () async {
    var calls = 0;
    final MockClient client = MockClient((http.Request request) async {
      calls++;
      return http.Response(_foundBody(), 200);
    });
    expect(await _lookup(client, 'not a code'), isA<BarcodeLookupFailed>());
    expect(await _lookup(client, '4006381333932'), isA<BarcodeLookupFailed>());
    expect(calls, 0);
  });
}
