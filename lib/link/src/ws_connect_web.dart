/// Connects a link socket in a browser. The browser sets Origin by itself.
library;

import 'package:web/web.dart' as web;
import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectLinkSocket(Uri uri, List<String> protocols) =>
    WebSocketChannel.connect(uri, protocols: protocols);

String? linkOriginHeader(Uri base) => null;

String linkUserAgent() => web.window.navigator.userAgent;
