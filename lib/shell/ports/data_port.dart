/// The Your data pane's port: the export file (shared through the system
/// sheet) and "Delete everything", which cancels alarms, clears keys and
/// empties the database, chat included.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the picker and returns the chosen file, or null when it is closed.
typedef RestoreFilePicker = Future<XFile?> Function();

/// Shares the export file and says how the share sheet ended.
typedef ExportFileSharer = Future<ShareResultStatus> Function(String path);

/// [DataPort] over the database and the phone.
final class AuroraDataPort implements DataPort {
  AuroraDataPort({
    required this.db,
    required this.ctx,
    required this.keys,
    this.cancelAlarms,
    this.afterRestore,
    this.pickFile,
    this.shareFile,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final KeyStore keys;

  /// Cancels every scheduled alarm. Defaults to the notification plugin.
  final Future<void> Function()? cancelAlarms;

  /// Runs after a restore succeeded and the old alarms were cancelled, so
  /// the shell can plan reminders and read the calendar again.
  final Future<void> Function()? afterRestore;

  final RestoreFilePicker? pickFile;

  /// Opens the system share sheet for the export file. Defaults to
  /// share_plus; tests pass a scripted one.
  final ExportFileSharer? shareFile;

  late final RestoreService _restore = RestoreService(db);

  /// 50 MB: larger files are refused before they are read into memory.
  static const int _maxCopyBytes = 50 * 1024 * 1024;

  @override
  bool get isAvailable => true;

  @override
  Future<ExportOutcome> exportFile() async {
    try {
      final String json = await ExportService(db, ctx).exportJson();
      final Directory dir = await getApplicationDocumentsDirectory();
      final String day = ctx.today();
      final File file = File('${dir.path}/aurora-export-$day.json');
      await file.writeAsString(json, flush: true);
      final ShareResultStatus status = await (shareFile ?? _share)(file.path);
      // Closing the sheet means nothing was sent, so the pane must not say
      // the export was saved.
      return status == ShareResultStatus.dismissed
          ? ExportOutcome.closed
          : ExportOutcome.saved;
    } catch (_) {
      return ExportOutcome.failed;
    }
  }

  static Future<ShareResultStatus> _share(String path) async {
    final ShareResult result = await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(path)], subject: 'Aurora export'),
    );
    return result.status;
  }

  @override
  Future<String?> pickCopy() async {
    // No type filter: Android does not know the type of every .json file.
    final RestoreFilePicker choose = pickFile ?? () => openFile();
    final XFile? file = await choose();
    if (file == null) return null;
    if (await file.length() > _maxCopyBytes) {
      throw const RestoreException(RestoreProblem.damaged);
    }
    final Uint8List bytes = await file.readAsBytes();
    if (bytes.length > _maxCopyBytes) {
      throw const RestoreException(RestoreProblem.damaged);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const RestoreException(RestoreProblem.notAurora);
    }
  }

  @override
  RestorePreview previewCopy(String json) => _restore.preview(json);

  @override
  Future<void> putBack(String json) async {
    await _restore.restore(json);
    try {
      await (cancelAlarms ?? _cancelAll)();
    } catch (_) {
      // The data is already back; a notification plugin failure must not
      // turn a successful restore into "Nothing was changed".
    }
    try {
      await afterRestore?.call();
    } catch (_) {
      // Reminders are still watched and planned on the next change or resume.
    }
  }

  @override
  Future<bool> deleteEverything() async {
    try {
      await (cancelAlarms ?? _cancelAll)();
      for (final KeyProviderInfo p in keys.providers) {
        await keys.remove(p.id);
      }
      await db.deleteEverything();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _cancelAll() =>
      FlutterLocalNotificationsPlugin().cancelAll();
}
