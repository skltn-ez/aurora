/// Typed key/value settings. Every write is a logged, undoable change.
library;

import '../aurora_database.dart';
import '../change_log.dart';
import '../settings_keys.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// Human labels for the Analytics sentence, from the design's settings names.
const Map<String, String> settingLabels = {
  SettingKeys.kcalGoal: 'Daily calories',
  SettingKeys.proteinGoalG: 'Protein goal',
  SettingKeys.carbsGoalG: 'Carbs goal',
  SettingKeys.fatGoalG: 'Fat goal',
  SettingKeys.defaultReminderMinutes: 'Default reminder time',
  SettingKeys.reminderLeadMinutes: 'Reminder lead time',
  SettingKeys.snoozeMinutes: 'Snooze time',
  SettingKeys.quietHours: 'Quiet hours',
  SettingKeys.quietFromMinutes: 'Quiet hours start',
  SettingKeys.quietToMinutes: 'Quiet hours end',
  SettingKeys.currency: 'Currency',
  SettingKeys.trackChanges: 'Track changes',
  SettingKeys.suggestionsSchedule: 'Schedule suggestions',
  SettingKeys.suggestionsFood: 'Food tips',
  SettingKeys.suggestionsMoney: 'Money tips',
  SettingKeys.suggestionsInsights: 'Weekly suggestions',
  SettingKeys.askBeforeAdding: 'Ask before adding',
  SettingKeys.sendAfterSpeaking: 'Send when I stop talking',
  SettingKeys.readAloudWhen: 'Read answers aloud',
  SettingKeys.readAloudOwnVoice: 'My own voice for reading aloud',
  SettingKeys.keepPhotos: 'Keep food photos',
  SettingKeys.answerQuality: 'Answer quality',
  SettingKeys.keyFallback: 'Key fallback',
  SettingKeys.habitView: 'Habits view',
  SettingKeys.theme: 'Theme',
  SettingKeys.colourLook: 'Colours',
  SettingKeys.assistantFace: 'Assistant',
  SettingKeys.playfulGreetings: 'Playful greetings',
  SettingKeys.calendarSyncWay: 'Calendar sync',
  SettingKeys.calendarHome: 'Calendar for tasks',
  SettingKeys.calendarSyncBetween: 'Sync between calendars',
  SettingKeys.showWhatsNext: "What's next on Today",
  SettingKeys.useMemory: 'Memory',
  SettingKeys.noticePatterns: 'Noticing patterns',
  SettingKeys.updateAutoCheck: 'Automatic update checks',
  SettingKeys.updateWifiOnly: 'Wi-Fi only downloads',
  SettingKeys.timeZone: 'Time zone',
  SettingKeys.userName: 'Your name',
  SettingKeys.computerLinkIdleOff: 'Turning off the computer link by itself',
  'preferredAgent': 'AI service',
  'voiceService': 'Voice service',
};

/// The names of the colour themes, for History. The ids are stored in the
/// `colourLook` setting; an id not listed here is Aurora.
const Map<String, String> _lookNames = {
  'aurora': 'Aurora',
  'sand': 'Sand',
  'lagoon': 'Lagoon',
  'plum': 'Plum',
  'rose': 'Rose',
  'ink': 'Ink',
};

/// The names of the assistant faces, for History. An id not listed here is
/// Smile.
const Map<String, String> _faceNames = {
  'dot': 'Dot',
  'smile': 'Smile',
  'pip': 'Pip',
};

/// Settings whose stored value is not for people to read. History says only
/// that they changed.
const Map<String, String> _plainSummaries = {
  SettingKeys.knownFoodProducts: 'Changed the foods you typed in',
  'calendarSelection': 'Calendars shown in Aurora changed',
};

/// What the Settings screens call a stored choice.
const Map<String, Map<String, String>> _choiceNames = {
  SettingKeys.theme: {'light': 'Light', 'dark': 'Dark', 'auto': 'Match phone'},
  SettingKeys.habitView: {'stack': 'Stacked cards', 'row': 'Side by side'},
  SettingKeys.answerQuality: {
    'high': 'Smarter',
    'mid': 'Balanced',
    'low': 'Faster',
  },
  SettingKeys.calendarSyncWay: {
    'both': 'Both ways',
    'read': 'Only show my events',
  },
  'preferredAgent': _serviceNames,
  'voiceService': _serviceNames,
};

const Map<String, String> _serviceNames = {
  'builtin': 'Built in',
  'phone': 'Phone',
  'claude': 'Claude',
  'openai': 'OpenAI',
  'gemini': 'Gemini',
  'elevenlabs': 'ElevenLabs',
  'deepgram': 'Deepgram',
};

const Map<String, String> _calendarNames = {
  'google': 'Google',
  'outlook': 'Outlook',
  'phone': 'Phone',
};

/// Times of day, stored as minutes after midnight.
const Set<String> _clockSettings = {
  SettingKeys.defaultReminderMinutes,
  SettingKeys.quietFromMinutes,
  SettingKeys.quietToMinutes,
};

/// Lengths of time, stored as minutes.
const Set<String> _minuteSettings = {
  SettingKeys.reminderLeadMinutes,
  SettingKeys.snoozeMinutes,
};

/// The Analytics sentence for a setting now holding [value]. Never shows a
/// key, an id or stored data: a value it has no words for is left out.
String settingSummary(String key, String type, String value) {
  final String? plain = _plainSummaries[key];
  if (plain != null) return plain;
  if (key == 'calendarConnected') {
    final List<String> names = [
      for (final String id in value.split(','))
        if (id.trim().isNotEmpty) _calendarNames[id.trim()] ?? 'Other',
    ];
    return names.isEmpty
        ? 'Calendars disconnected'
        : 'Calendars connected: ${names.join(', ')}';
  }
  final String? label = settingLabels[key];
  if (label == null) return 'A setting changed';
  if (key == SettingKeys.calendarHome) {
    return value.isEmpty ? '$label cleared' : '$label changed';
  }
  if (key == SettingKeys.userName && value.isEmpty) return '$label cleared';
  if (key == SettingKeys.colourLook) {
    return '$label changed to ${_lookNames[value] ?? 'Aurora'}';
  }
  if (key == SettingKeys.assistantFace) {
    return '$label changed to ${_faceNames[value] ?? 'Smile'}';
  }
  if (key == SettingKeys.readAloudWhen) {
    final String words = switch (value) {
      'always' => 'Always',
      'never' => 'Never',
      _ => 'When I speak',
    };
    return '$label changed to $words';
  }
  final Map<String, String>? choices = _choiceNames[key];
  if (choices != null) {
    final String? words = choices[value];
    return words == null ? '$label changed' : '$label changed to $words';
  }
  if (type == 'bool') {
    return '$label turned ${value == 'true' ? 'on' : 'off'}';
  }
  final int? minutes = int.tryParse(value);
  if (minutes != null && _clockSettings.contains(key)) {
    return '$label changed to ${clockText(minutes)}';
  }
  if (minutes != null && _minuteSettings.contains(key)) {
    return '$label changed to $minutes min';
  }
  return '$label changed to $value';
}

class SettingsRepository {
  SettingsRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  /// All settings as key -> row.
  Future<Map<String, Setting>> all() async => {
    for (final s in await db.select(db.settings).get()) s.key: s,
  };

  /// Stream of all settings, re-emitted on any change.
  Stream<Map<String, Setting>> watchAll() => watchTables(
    db,
    [db.settings],
    () async => {for (final s in await db.select(db.settings).get()) s.key: s},
  );

  /// Typed reads against a snapshot from [all] or [watchAll].
  static String? stringOf(
    Map<String, Setting> all,
    String key, {
    String? fallback,
  }) {
    final row = all[key];
    return row?.value ?? fallback;
  }

  static int intOf(Map<String, Setting> all, String key, {int fallback = 0}) {
    final row = all[key];
    if (row == null) return fallback;
    return int.tryParse(row.value) ?? fallback;
  }

  static double doubleOf(
    Map<String, Setting> all,
    String key, {
    double fallback = 0,
  }) {
    final row = all[key];
    if (row == null) return fallback;
    return double.tryParse(row.value) ?? fallback;
  }

  static bool boolOf(
    Map<String, Setting> all,
    String key, {
    bool fallback = false,
  }) {
    final row = all[key];
    if (row == null) return fallback;
    return row.value == 'true';
  }

  /// Convenience: read one setting without loading all.
  Future<String?> getString(String key) async => (await _rowOf(key))?.value;

  Future<int> getInt(String key, {int fallback = 0}) async {
    final row = await _rowOf(key);
    return row == null ? fallback : int.tryParse(row.value) ?? fallback;
  }

  Future<double> getDouble(String key, {double fallback = 0}) async {
    final row = await _rowOf(key);
    return row == null ? fallback : double.tryParse(row.value) ?? fallback;
  }

  Future<bool> getBool(String key, {bool fallback = false}) async {
    final row = await _rowOf(key);
    return row == null ? fallback : row.value == 'true';
  }

  Future<Setting?> _rowOf(String key) => (db.select(
    db.settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull();

  /// [valueName] is what history calls [value] when the value itself is an id,
  /// such as a calendar's name.
  Future<void> setString(
    String key,
    String value, {
    String who = 'user',
    String? valueName,
  }) => _set(key, 'string', value, who, valueName: valueName);

  Future<void> setInt(String key, int value, {String who = 'user'}) =>
      _set(key, 'int', value.toString(), who);

  Future<void> setDouble(String key, double value, {String who = 'user'}) =>
      _set(key, 'double', value.toString(), who);

  Future<void> setBool(String key, bool value, {String who = 'user'}) =>
      _set(key, 'bool', value.toString(), who);

  Future<void> _set(
    String key,
    String type,
    String value,
    String who, {
    String? valueName,
  }) => db.transaction(() async {
    final target = 'setting:$key';
    final before = {target: await _snap.setting(key)};
    final existing = await _rowOf(key);
    if (existing == null) {
      await db
          .into(db.settings)
          .insert(Setting(key: key, type: type, value: value));
    } else {
      await (db.update(db.settings)..where((s) => s.key.equals(key))).write(
        Setting(key: key, type: type, value: value).toCompanion(false),
      );
    }
    final after = {target: await _snap.setting(key)};
    await _recorder.record(
      who: who,
      kind: 'settings',
      summary: valueName == null
          ? settingSummary(key, type, value)
          : '${settingLabels[key] ?? 'A setting'} changed to $valueName',
      before: before,
      after: after,
      // The tracking toggle itself is always visible in history. Notes
      // the app keeps for itself never are.
      visible: key == SettingKeys.trackChanges
          ? true
          : isInternalSetting(key)
          ? false
          : null,
    );
  });
}
