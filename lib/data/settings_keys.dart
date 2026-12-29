/// Setting keys stored in the `settings` table.
abstract final class SettingKeys {
  /// The countdown timers on this phone, as JSON. Read and written only by
  /// `TimerRepository`.
  static const countdownTimers = 'countdownTimers';

  // Daily goals (settings > goals).
  static const kcalGoal = 'kcalGoal';
  static const proteinGoalG = 'proteinGoalG';
  static const carbsGoalG = 'carbsGoalG';
  static const fatGoalG = 'fatGoalG';

  // Reminders (settings > reminders).
  static const defaultReminderMinutes = 'defaultReminderMinutes';
  static const reminderLeadMinutes = 'reminderLeadMinutes';
  static const snoozeMinutes = 'snoozeMinutes';
  static const quietHours = 'quietHours';
  static const quietFromMinutes = 'quietFromMinutes';
  static const quietToMinutes = 'quietToMinutes';

  // Money.
  static const currency = 'currency';

  // Analytics.
  static const trackChanges = 'trackChanges';

  // Suggestions (settings > suggestions).
  static const suggestionsSchedule = 'suggestionsSchedule';
  static const suggestionsFood = 'suggestionsFood';
  static const suggestionsMoney = 'suggestionsMoney';
  static const suggestionsInsights = 'suggestionsInsights';

  // Talk and camera.
  static const askBeforeAdding = 'askBeforeAdding';
  static const sendAfterSpeaking = 'sendAfterSpeaking';
  static const readAloud = 'readAloud';
  static const readAloudWhen = 'readAloudWhen';
  static const readAloudOwnVoice = 'readAloudOwnVoice';
  static const keepPhotos = 'keepPhotos';

  // Keys and providers (keys themselves live in secure storage, never here).
  static const answerQuality = 'answerQuality';
  static const keyFallback = 'keyFallback';

  // Appearance and habits.
  static const habitView = 'habitView';
  static const theme = 'theme';
  static const colourLook = 'colourLook';
  static const assistantFace = 'assistantFace';
  static const playfulGreetings = 'playfulGreetings';

  // Calendar.
  static const calendarSyncWay = 'calendarSyncWay';
  static const calendarHome = 'calendarHome';
  static const calendarSyncBetween = 'calendarSyncBetween';
  static const showWhatsNext = 'showWhatsNext';

  // Memory (settings > memory).
  static const useMemory = 'useMemory';
  static const noticePatterns = 'noticePatterns';

  // Updates.
  static const updateAutoCheck = 'updateAutoCheck';
  static const updateWifiOnly = 'updateWifiOnly';

  // Use on your computer.
  static const computerLinkIdleOff = 'computerLinkIdleOff';

  /// What the user asked Aurora to call them (Welcome and Settings share it).
  static const userName = 'userName';

  /// The device's IANA zone, kept so wall times resolve after travel.
  static const timeZone = 'timeZone';

  /// Packaged foods the user typed in, as JSON (see `KnownFoodProducts`).
  static const knownFoodProducts = 'knownFoodProducts';

  /// What the timer countdown notifications last showed on this phone.
  static const timerLastShown = 'timerLastShown';

  /// The turn-taking memory for Today's playful greetings, as JSON.
  static const greetingState = 'greetingState';
}

/// Settings that describe this phone and not the user, so a copy put back
/// never changes them: whether notification permission was asked for, and how
/// alarms were last set.
const Set<String> phoneOnlySettings = <String>{
  'notificationsAsked',
  'reminderExactAlarms',
  'remindersWarnedDay',
  SettingKeys.countdownTimers,
  SettingKeys.timerLastShown,
  SettingKeys.greetingState,
};

/// Notes the app keeps for itself: when it last synced or checked, and the
/// zone it read from the phone. Nobody set these, so history leaves them out.
const Set<String> _appNotes = <String>{
  'welcomeDone',
  'calendarLastSync',
  'calendarSyncFailed',
  'updateLastCheckedAt',
  'reminderZone',
  SettingKeys.timeZone,
};

/// Whether [key] is the app's own bookkeeping and not a choice of the user.
bool isInternalSetting(String key) =>
    phoneOnlySettings.contains(key) ||
    _appNotes.contains(key) ||
    key.startsWith('online.');
