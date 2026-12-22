/// Step counter: reads Android's step sensor, keeps per-day totals and
/// feeds habits of the step kind. No sensor and no permission are normal,
/// reported states — nothing is ever asked at startup.
library;

export 'src/counter.dart';
export 'src/native.dart';
export 'src/sync.dart';
