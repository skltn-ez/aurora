import 'package:aurora/platform/steps/steps.dart';

import '../../data/helpers.dart';

/// A fake [StepsNative]: the test sets sensor/permission/reading directly.
class FakeStepsNative implements StepsNative {
  bool sensor = true;
  String permission = 'granted';
  StepCounterReading reading = const StepCounterReading(available: false);
  bool permissionRequested = false;

  @override
  Future<bool> hasSensor() async => sensor;

  @override
  Future<String> permissionState() async => permission;

  @override
  Future<void> requestPermission() async {
    permissionRequested = true;
  }

  @override
  Future<StepCounterReading> readCounter() async => reading;
}

/// Build a [StepsSync] over [env]'s database and [native].
StepsSync stepsSyncOf(Env env, FakeStepsNative native) =>
    StepsSync(db: env.db, ctx: env.ctx, native: native);

/// Change-log rows of [kind] (or all rows when null).
Future<int> changeLogCount(Env env, {String? kind}) async {
  final rows = await env.db.select(env.db.changeLogs).get();
  if (kind == null) return rows.length;
  return rows.where((r) => r.kind == kind).length;
}
