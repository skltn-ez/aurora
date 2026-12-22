/// The native side of the step counter, behind a small interface so tests
/// can fake it. On Android this is a MethodChannel into `StepsChannel.kt`,
/// which reads `Sensor.TYPE_STEP_COUNTER` and the ACTIVITY_RECOGNITION
/// permission state. No sensor is a normal state: [StepsNative.hasSensor]
/// simply returns false.
library;

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// What the step counter sensor reported.
class StepCounterReading {
  const StepCounterReading({
    required this.available,
    this.countSinceBoot,
    this.elapsedRealtimeMs,
    this.bootTimeUtcMs,
  });

  /// False when the phone has no step counter sensor.
  final bool available;

  /// `SensorEvent.values[0]`: steps since the counter last reset
  /// (boot or sensor reset), or null when [available] is false.
  final int? countSinceBoot;

  /// `SystemClock.elapsedRealtime()`: milliseconds since boot.
  final int? elapsedRealtimeMs;

  /// UTC milliseconds when the phone booted (now - elapsedRealtime).
  /// Used to tell "counter started today" from "counter spans days".
  final int? bootTimeUtcMs;
}

abstract interface class StepsNative {
  /// Whether a step counter sensor exists. Never prompts.
  Future<bool> hasSensor();

  /// 'granted' or 'denied' for ACTIVITY_RECOGNITION (always 'granted'
  /// below API 29, where the permission does not exist).
  Future<String> permissionState();

  /// Shows the system permission prompt. Only call this from a user
  /// action — never at startup.
  Future<void> requestPermission();

  /// One reading of the counter. Null fields when there is no sensor.
  Future<StepCounterReading> readCounter();
}

/// [StepsNative] over the `com.skltn.aurora/steps` MethodChannel.
class MethodChannelStepsNative implements StepsNative {
  MethodChannelStepsNative({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('com.skltn.aurora/steps');

  final MethodChannel channel;

  @override
  Future<bool> hasSensor() async =>
      await channel.invokeMethod<bool>('hasSensor') ?? false;

  @override
  Future<String> permissionState() async =>
      await channel.invokeMethod<String>('permissionState') ?? 'denied';

  @override
  Future<void> requestPermission() async {
    await Permission.activityRecognition.request();
  }

  @override
  Future<StepCounterReading> readCounter() async {
    final raw = await channel.invokeMapMethod<String, Object?>('readCounter');
    if (raw == null) return const StepCounterReading(available: false);
    int? intOf(String key) {
      final v = raw[key];
      return v is int ? v : int.tryParse('$v');
    }

    return StepCounterReading(
      available: raw['available'] == true,
      countSinceBoot: intOf('countSinceBoot'),
      elapsedRealtimeMs: intOf('elapsedRealtimeMs'),
      bootTimeUtcMs: intOf('bootTimeUtcMs'),
    );
  }
}
