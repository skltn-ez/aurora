/// The voice service the user picked in Settings, and the setting key that
/// stores it. Values match the design's `voiceService` row: `phone`,
/// `openai`, `eleven`, `deepgram`.
library;

/// Setting key in the settings table. Read it through the settings
/// repository; never store it anywhere else.
const String kVoiceServiceSetting = 'voiceService';

/// Which ears and voice Aurora uses.
enum VoiceService {
  /// The phone's own speech recognition and text-to-speech. No key needed.
  phone,

  /// OpenAI `gpt-transcribe` and `gpt-4o-mini-tts` with the user's key.
  openai,

  /// ElevenLabs Scribe and Eleven v4 Turbo with the user's key.
  eleven,

  /// Deepgram Nova-3 and Aura-2 with the user's key.
  deepgram;

  /// The services that need the user's own API key.
  bool get needsKey => this != VoiceService.phone;

  /// Short name for messages, without naming a key.
  String get displayName => switch (this) {
    VoiceService.phone => "the phone's own voice",
    VoiceService.openai => 'OpenAI voice',
    VoiceService.eleven => 'ElevenLabs voice',
    VoiceService.deepgram => 'Deepgram voice',
  };
}

/// Reads the `voiceService` setting. Anything unknown means the phone.
VoiceService voiceServiceFromSetting(String? value) => switch (value) {
  'openai' => VoiceService.openai,
  'eleven' => VoiceService.eleven,
  'deepgram' => VoiceService.deepgram,
  _ => VoiceService.phone,
};
