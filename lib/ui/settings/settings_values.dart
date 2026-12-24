/// Typed reads and writes over the settings map for the Settings panes.
/// Every write goes through [SettingsRepository] so it lands in the change
/// log with Undo and Analytics.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';

/// What a pane needs: the current settings map plus the repository writes.
class SettingsValues {
  const SettingsValues(this._ref, this._all);

  final WidgetRef _ref;
  final Map<String, Setting>? _all;

  bool boolOf(String key, {bool fallback = false}) {
    final Setting? row = _all?[key];
    if (row == null) return fallback;
    return row.value == 'true';
  }

  int intOf(String key, {int fallback = 0}) =>
      SettingsRepository.intOf(_all ?? const {}, key, fallback: fallback);

  String stringOf(String key, {String fallback = ''}) {
    final String? value = _all == null
        ? null
        : SettingsRepository.stringOf(_all, key, fallback: fallback);
    return value == null || value.isEmpty ? fallback : value;
  }

  double doubleOf(String key, {double fallback = 0}) =>
      SettingsRepository.doubleOf(_all ?? const {}, key, fallback: fallback);

  ReadAloudWhen readAloudWhenValue() =>
      readAloudWhenOf(_all ?? const <String, Setting>{});

  Future<void> setBool(String key, bool value) =>
      _ref.read(settingsRepositoryProvider).setBool(key, value);

  Future<void> setInt(String key, int value) =>
      _ref.read(settingsRepositoryProvider).setInt(key, value);

  Future<void> setString(String key, String value) =>
      _ref.read(settingsRepositoryProvider).setString(key, value);

  Future<void> setDouble(String key, double value) =>
      _ref.read(settingsRepositoryProvider).setDouble(key, value);
}
