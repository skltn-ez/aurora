/// Connects a link socket on the Dart VM, adding the Origin header the
/// browser would add by itself.
library;

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectLinkSocket(Uri uri, List<String> protocols) {
  final String origin = Uri(
    scheme: 'http',
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  ).toString();
  return IOWebSocketChannel.connect(
    uri,
    protocols: protocols,
    headers: <String, String>{'Origin': origin},
  );
}

String? linkOriginHeader(Uri base) => Uri(
  scheme: 'http',
  host: base.host,
  port: base.hasPort ? base.port : null,
).toString();

String linkUserAgent() => '';
