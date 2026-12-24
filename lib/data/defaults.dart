import 'settings_keys.dart';

/// (type, canonical value) pairs for every seeded setting.
const Map<String, (String, String)> defaultSettings = {
  SettingKeys.kcalGoal: ('int', '2100'),
  SettingKeys.proteinGoalG: ('int', '120'),
  SettingKeys.carbsGoalG: ('int', '240'),
  SettingKeys.fatGoalG: ('int', '70'),
  SettingKeys.defaultReminderMinutes: ('int', '540'), // 9:00
  SettingKeys.reminderLeadMinutes: ('int', '10'),
  SettingKeys.snoozeMinutes: ('int', '10'),
  SettingKeys.quietHours: ('bool', 'true'),
  SettingKeys.quietFromMinutes: ('int', '1320'), // 22:00
  SettingKeys.quietToMinutes: ('int', '420'), // 07:00
  SettingKeys.currency: ('string', 'Rs'),
  SettingKeys.trackChanges: ('bool', 'true'),
  SettingKeys.suggestionsSchedule: ('bool', 'true'),
  SettingKeys.suggestionsFood: ('bool', 'true'),
  SettingKeys.suggestionsMoney: ('bool', 'true'),
  SettingKeys.suggestionsInsights: ('bool', 'true'),
  SettingKeys.askBeforeAdding: ('bool', 'false'),
  SettingKeys.sendAfterSpeaking: ('bool', 'false'),
  SettingKeys.readAloud: ('bool', 'false'),
  SettingKeys.readAloudWhen: ('string', 'spoken'),
  SettingKeys.readAloudOwnVoice: ('bool', 'false'),
  SettingKeys.keepPhotos: ('bool', 'true'),
  SettingKeys.answerQuality: ('string', 'mid'),
  SettingKeys.keyFallback: ('bool', 'true'),
  SettingKeys.habitView: ('string', 'stack'),
  SettingKeys.theme: ('string', 'auto'),
  SettingKeys.colourLook: ('string', 'aurora'),
  SettingKeys.assistantFace: ('string', 'smile'),
  SettingKeys.playfulGreetings: ('bool', 'true'),
  SettingKeys.calendarSyncWay: ('string', 'both'),
  SettingKeys.calendarHome: ('string', ''),
  SettingKeys.calendarSyncBetween: ('bool', 'false'),
  SettingKeys.showWhatsNext: ('bool', 'true'),
  SettingKeys.useMemory: ('bool', 'true'),
  SettingKeys.noticePatterns: ('bool', 'true'),
  SettingKeys.updateAutoCheck: ('bool', 'true'),
  SettingKeys.updateWifiOnly: ('bool', 'true'),
  SettingKeys.computerLinkIdleOff: ('bool', 'true'),
  // '' means "the device's zone", resolved at read time.
  SettingKeys.timeZone: ('string', ''),
};

/// Seeded categories: id, name, kind, monthly limit in minor units (null for
/// income). Limits come from the design: Rs 12,000 / 6,000 / 4,000 / 8,000 /
/// 5,000 a month, stored as minor units (1 rupee = 100).
const List<(String, String, String, int?)> defaultCategories = [
  ('groceries', 'Groceries', 'expense', 1200000),
  ('out', 'Eating out', 'expense', 600000),
  ('travel', 'Transport', 'expense', 400000),
  ('bills', 'Bills', 'expense', 800000),
  ('fun', 'Fun', 'expense', 500000),
  ('salary', 'Salary', 'income', null),
  ('side', 'Side work', 'income', null),
  ('gift', 'Gift', 'income', null),
  ('other', 'Other', 'income', null),
];
