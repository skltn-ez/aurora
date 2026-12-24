/// Downloads the APK and its `.sha256` file into the app's cache folder.
///
/// Clean restart, not resume: a cancelled or failed download deletes its
/// partial file and the next attempt starts over. That is simpler and safer
/// than Range requests — the safety check hashes the whole file anyway, and
/// a stale half-file can never be mistaken for a good one.
library;

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'http_guard.dart';
import 'states.dart';

/// Thrown when [DownloadCancel.cancel] was called mid-download. The
/// controller maps this back to the previous state, not to [UpdateFailed].
final class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// A cancel flag the caller can flip while a download runs. [cancel] also
/// fires an internal callback so a stalled stream is interrupted, not just
/// the next chunk.
class DownloadCancel {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }
}

/// Sentinel returned by the cancel race inside [_fetch].
const Object _cancelledMarker = Object();

/// The files a finished download left in the cache folder.
class DownloadedUpdate {
  const DownloadedUpdate({required this.apk, required this.sha256});

  final File apk;
  final File sha256;
}

class ApkDownloader {
  ApkDownloader({
    required this.client,
    required this.directory,
    this.maxBytes = 200 * 1024 * 1024,
  });

  final http.Client client;

  /// The app's cache subfolder for updates (`<cache>/updates`).
  final Directory directory;

  /// Downloads larger than this are refused.
  final int maxBytes;

  /// Downloads [info]'s checksum first, then the APK, into [directory].
  ///
  /// [onProgress] gets `(received, total)` byte counts; `total` is null when
  /// the server did not send a length. Old files in [directory] are removed
  /// first. On cancel or failure the partial file is deleted.
  Future<DownloadedUpdate> download(
    UpdateInfo info, {
    DownloadCancel? cancel,
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    final token = cancel ?? DownloadCancel();
    await directory.create(recursive: true);
    await _clearDirectory();

    final apk = File('${directory.path}/aurora-${info.versionName}.apk');
    final sha = File('${directory.path}/aurora-${info.versionName}.apk.sha256');

    await _fetch(
      Uri.parse(info.sha256Url),
      sha,
      cancel: token,
      missingChecksum: true,
    );
    await _fetch(
      Uri.parse(info.apkUrl),
      apk,
      cancel: token,
      maxBytes: maxBytes,
      onProgress: onProgress,
    );
    return DownloadedUpdate(apk: apk, sha256: sha);
  }

  Future<void> _fetch(
    Uri uri,
    File target, {
    required DownloadCancel cancel,
    bool missingChecksum = false,
    int? maxBytes,
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    final partial = File('${target.path}.part');
    final response = await guardedStream(client, uri, allowHost: isGitHubHost);
    if (response.statusCode != 200) {
      await _close(response.stream);
      if (missingChecksum && response.statusCode == 404) {
        throw const UpdateMissingFiles();
      }
      throw UpdateDownloadFailed('HTTP ${response.statusCode} for $uri');
    }
    final total = int.tryParse(response.headers['content-length'] ?? '');
    if (maxBytes != null && total != null && total > maxBytes) {
      await _close(response.stream);
      throw UpdateTooLarge(maxBytes);
    }

    final cancelSignal = Completer<void>();
    final previous = cancel._onCancel;
    cancel._onCancel = () {
      previous?.call();
      if (!cancelSignal.isCompleted) cancelSignal.complete();
    };

    var received = 0;
    IOSink? sink;
    StreamIterator<List<int>>? iterator;
    try {
      sink = partial.openWrite();
      final it = StreamIterator<List<int>>(response.stream);
      iterator = it;
      while (true) {
        if (cancel.isCancelled) throw const DownloadCancelled();
        // Race the next chunk against the cancel signal so a stalled
        // connection still stops promptly.
        final hasNext = await Future.any<Object>([
          it.moveNext(),
          cancelSignal.future.then((_) => _cancelledMarker),
        ]);
        if (identical(hasNext, _cancelledMarker)) {
          await it.cancel();
          throw const DownloadCancelled();
        }
        if (hasNext != true) break;
        final chunk = it.current;
        sink.add(chunk);
        received += chunk.length;
        if (maxBytes != null && received > maxBytes) {
          throw UpdateTooLarge(maxBytes);
        }
        onProgress?.call(received, total);
      }
      await it.cancel();
      await sink.flush();
      await sink.close();
      sink = null;
      if (total != null && received != total) {
        throw UpdateDownloadFailed(
          'download truncated: $received of $total bytes',
        );
      }
      await partial.rename(target.path);
    } catch (_) {
      await iterator?.cancel();
      await sink?.close();
      if (await partial.exists()) await partial.delete();
      if (await target.exists()) await target.delete();
      rethrow;
    }
  }

  /// Closes a refused response without reading its body to the end: the
  /// subscription is cancelled immediately so the connection is released.
  static Future<void> _close(Stream<List<int>> stream) async {
    await stream.listen((_) {}).cancel();
  }

  /// Removes every file in [directory] — old APKs and checksums from
  /// earlier attempts.
  Future<void> _clearDirectory() async {
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      if (entity is File) await entity.delete();
    }
  }
}
