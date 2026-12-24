import 'dart:convert';
import 'dart:io';

import 'package:aurora/shell/ports/data_port.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documents;
  late Env env;

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('aurora-export-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return documents.path;
          }
          return null;
        });
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    await env.tasks.createTask(title: 'Pack bag', day: '2025-12-22');
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await env.close();
    if (documents.existsSync()) documents.deleteSync(recursive: true);
  });

  AuroraDataPort port(Future<ShareResultStatus> Function(String path) share) =>
      AuroraDataPort(
        db: env.db,
        ctx: env.ctx,
        keys: MemoryKeys(),
        shareFile: share,
      );

  test('a completed share is saved and writes an Aurora copy', () async {
    String? sharedPath;
    final outcome = await port((path) async {
      sharedPath = path;
      return ShareResultStatus.success;
    }).exportFile();

    expect(outcome, ExportOutcome.saved);
    expect(sharedPath, isNotNull);
    final bytes = await File(sharedPath!).readAsString();
    expect((jsonDecode(bytes) as Map)['app'], 'aurora');
  });

  test('a dismissed share sheet is closed', () async {
    final outcome = await port((_) async => ShareResultStatus.dismissed)
        .exportFile();
    expect(outcome, ExportOutcome.closed);
  });

  test('a share that throws is failed', () async {
    final outcome = await port((_) async {
      throw StateError('no share sheet');
    }).exportFile();
    expect(outcome, ExportOutcome.failed);
  });
}
