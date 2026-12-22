/// The Your data pane's port: the export file (shared through the system
/// sheet) and "Delete everything", which cancels alarms, clears keys and
/// empties the database, chat included.
library;

import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// [DataPort] over the database and the phone.
final class AuroraDataPort implements DataPort {
  AuroraDataPort({
    required this.db,
    required this.ctx,
    required this.keys,
    this.cancelAlarms,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final KeyStore keys;

  /// Cancels every scheduled alarm. Defaults to the notification plugin.
  final Future<void> Function()? cancelAlarms;

  @override
  bool get isAvailable => true;

  @override
  Future<String?> exportFile() async {
    try {
      final String json = await ExportService(db, ctx).exportJson();
      final Directory dir = await getApplicationDocumentsDirectory();
      final String day = ctx.today();
      final File file = File('${dir.path}/aurora-export-$day.json');
      await file.writeAsString(json, flush: true);
      await SharePlus.instance.share(
        ShareParams(files: <XFile>[XFile(file.path)], subject: 'Aurora export'),
      );
      return file.path;
    } catch (_) {
      return null;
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
