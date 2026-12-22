/// Settings > Your own keys: pick the AI agent and voice, paste keys for
/// the services that need them, answer quality, and the key fallback
/// switch. Keys live in [KeyStore]; the UI only ever sees last-4 text.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'key_sheet.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import '../../platform/voice/src/voice_service.dart' show kVoiceServiceSetting;
import 'settings_services.dart';
import 'settings_values.dart';

/// The settings keys for the two provider picks (not in SettingKeys: they
/// belong to this pane). The agent pick stores an AiService name —
/// 'claude', 'openai' or 'gemini' — or 'builtin' for the on-device parser.
const String kPreferredAgentSetting = 'preferredAgent';
const String kVoiceProviderSetting = kVoiceServiceSetting;

const List<(String, String)> _agents = <(String, String)>[
  ('builtin', 'Built in'),
  ('claude', 'Claude'),
  ('openai', 'OpenAI'),
  ('gemini', 'Gemini'),
];

const List<(String, String)> _voices = <(String, String)>[
  ('phone', "Phone's own"),
  ('openai', 'OpenAI'),
  ('eleven', 'ElevenLabs'),
  ('deepgram', 'Deepgram'),
];

/// Settings > Your own keys.
class KeysPane extends ConsumerWidget {
  const KeysPane({super.key, required this.v});

  final SettingsValues v;

  KeyProviderInfo? _info(KeyStore store, String id) {
    for (final KeyProviderInfo p in store.providers) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> _openKey(
    BuildContext context,
    WidgetRef ref,
    SettingsValues v,
    String slot,
    String providerId,
    Map<String, String> saved,
  ) async {
    final KeyStore store = ref.read(keyStoreProvider);
    final KeyProviderInfo? info = _info(store, providerId);
    if (info == null) return;
    final String slotKey = slot == 'ai'
        ? kPreferredAgentSetting
        : kVoiceProviderSetting;
    final String fallback = slot == 'ai' ? 'builtin' : 'phone';
    await showKeySheet(
      context,
      provider: info,
      hasSaved: saved.containsKey(providerId),
      store: store,
      onSaved: (String id) async {
        await v.setString(slotKey, id);
        ref.invalidate(savedKeysProvider);
      },
      onRemoved: () async {
        // A removed key can no longer serve its picker.
        if (v.stringOf(slotKey, fallback: fallback) == providerId) {
          await v.setString(slotKey, fallback);
        }
        ref.invalidate(savedKeysProvider);
      },
    );
    ref.invalidate(savedKeysProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, String> saved =
        ref.watch(savedKeysProvider).value ?? const <String, String>{};
    final KeyStore store = ref.watch(keyStoreProvider);
    final String ai = v.stringOf(kPreferredAgentSetting, fallback: 'builtin');
    final String voice = v.stringOf(kVoiceProviderSetting, fallback: 'phone');
    final bool aiHasKey = saved.containsKey(ai);
    final bool voiceHasKey = saved.containsKey(voice);
    final bool hasOwn = aiHasKey || voiceHasKey;

    String? last4(String id) => saved[id];

    void pick(String slot, String id, String slotKey) {
      // 'builtin' and 'phone' need no key; a saved key can be picked at once.
      if (id == 'builtin' || id == 'phone' || saved.containsKey(id)) {
        v.setString(slotKey, id);
        return;
      }
      _openKey(context, ref, v, slot, id, saved);
    }

    final List<Widget> rows = <Widget>[
      SettingsPickRow<String>(
        label: 'AI agent',
        sub: 'Understands you and reads food photos',
        options: <AuroraSegmentedOption<String>>[
          for (final (String id, String name) in _agents)
            AuroraSegmentedOption<String>(value: id, label: name),
        ],
        selected: ai,
        onSelected: (String id) => pick('ai', id, kPreferredAgentSetting),
      ),
      if (aiHasKey && _info(store, ai) != null)
        SettingsActionRow(
          label: '${_info(store, ai)!.name} key',
          sub: 'Ends in ${last4(ai)}',
          cta: 'Change',
          onTap: () => _openKey(context, ref, v, 'ai', ai, saved),
        ),
      if (aiHasKey)
        SettingsPickRow<String>(
          label: 'Answers',
          sub: 'Smarter costs more per message',
          options: const <AuroraSegmentedOption<String>>[
            AuroraSegmentedOption<String>(value: 'high', label: 'Smarter'),
            AuroraSegmentedOption<String>(value: 'mid', label: 'Balanced'),
            AuroraSegmentedOption<String>(value: 'low', label: 'Faster'),
          ],
          selected: v.stringOf(SettingKeys.answerQuality, fallback: 'mid'),
          onSelected: (String q) => v.setString(SettingKeys.answerQuality, q),
        ),
      SettingsPickRow<String>(
        label: 'Voice',
        sub: 'Hears you and reads answers aloud',
        options: <AuroraSegmentedOption<String>>[
          for (final (String id, String name) in _voices)
            AuroraSegmentedOption<String>(value: id, label: name),
        ],
        selected: voice,
        onSelected: (String id) => pick('voice', id, kVoiceProviderSetting),
      ),
      if (voiceHasKey && _info(store, voice) != null)
        SettingsActionRow(
          label: '${_info(store, voice)!.name} key',
          sub:
              'Ends in ${last4(voice)}'
              '${voice == ai ? ', same as your agent' : ''}',
          cta: 'Change',
          onTap: () => _openKey(context, ref, v, 'voice', voice, saved),
        ),
      if (hasOwn)
        SettingsSwitchRow(
          label: 'If a key stops working',
          sub: 'Switch to built in and tell me',
          value: v.boolOf(SettingKeys.keyFallback),
          onChanged: (bool x) => v.setBool(SettingKeys.keyFallback, x),
        ),
    ];

    return settingsPaneBody(
      rows,
      hasOwn
          ? 'Keys stay locked on this phone. The service bills you for '
                'what you use.'
          : 'Have an account with one of these? Pick it and paste your key.',
    );
  }
}
