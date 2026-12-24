/// The name the app's sync engine registers while it lives, and the ping the
/// background isolate uses to tell a live engine from a stale port.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

const String kOnlineEnginePortName = 'aurora.online.engine';

/// True when this app has a living engine that answers within [timeout].
/// A stale port never answers, so it counts as not alive.
Future<bool> onlineEngineAlive({
  Duration timeout = const Duration(seconds: 1),
}) async {
  final SendPort? port = IsolateNameServer.lookupPortByName(
    kOnlineEnginePortName,
  );
  if (port == null) return false;
  final ReceivePort reply = ReceivePort();
  final Completer<bool> done = Completer<bool>();
  final StreamSubscription<Object?> sub = reply.listen((Object? _) {
    if (!done.isCompleted) done.complete(true);
  });
  try {
    port.send(reply.sendPort);
    return await done.future.timeout(timeout, onTimeout: () => false);
  } catch (_) {
    return false;
  } finally {
    await sub.cancel();
    reply.close();
  }
}
