/// Settings > Your own keys: pick the AI agent and voice, paste keys for
/// the services that need them, answer quality, and the key fallback
/// switch. Keys live in [KeyStore]; the UI only ever sees last-4 text.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'key_sheet.dart';
import 'own_service_rows.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import '../../platform/voice/src/voice_service.dart' show kVoiceServiceSetting;
import 'settings_services.dart';
import 'settings_values.dart';

/// The settings keys for the two provider picks (not in SettingKeys: they
/// belong to this pane). The agent pick stores an AiService name —
/// 'claude', 'openai' or 'gemini' — or 'builtin' for the on-device parser,
/// or the id of a saved OpenAI-compatible service.
const String kPreferredAgentSetting = 'preferredAgent';
const String kVoiceProviderSetting = kVoiceServiceSetting;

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
    final AsyncValue<List<OwnServiceView>> servicesAsync = ref.watch(
      ownServicesListProvider,
    );
    final List<OwnServiceView> services =
        servicesAsync.value ?? const <OwnServiceView>[];
    final bool loadingServices = !servicesAsync.hasValue;

    final String aiRaw = v.stringOf(
      kPreferredAgentSetting,
      fallback: 'builtin',
    );
    final String voiceRaw = v.stringOf(
      kVoiceProviderSetting,
      fallback: 'phone',
    );

    final bool aiIsOwn = isOwnServiceId(aiRaw);
    final bool voiceIsOwn = isOwnServiceId(voiceRaw);
    final OwnServiceView? aiService = aiIsOwn
        ? ownServiceById(services, aiRaw)
        : null;
    final OwnServiceView? voiceService = voiceIsOwn
        ? ownServiceById(services, voiceRaw)
        : null;
    // Missing own id: show as builtin/phone once we know the list; never overwrite.
    final String ai = (aiIsOwn && !loadingServices && aiService == null)
        ? 'builtin'
        : aiRaw;
    final String voice =
        (voiceIsOwn && !loadingServices && voiceService == null)
        ? 'phone'
        : voiceRaw;

    // While loading, keep an unknown selected own id selectable (no overwrite).
    final List<AuroraSegmentedOption<String>> aiOptions = agentOptions(
      services,
    );
    final List<AuroraSegmentedOption<String>> voiceOpts = voiceOptions(
      services,
    );
    if (loadingServices && aiIsOwn && aiService == null) {
      aiOptions.insert(
        aiOptions.length - 1,
        AuroraSegmentedOption<String>(value: aiRaw, label: '…'),
      );
    }
    if (loadingServices && voiceIsOwn && voiceService == null) {
      voiceOpts.insert(
        voiceOpts.length - 1,
        AuroraSegmentedOption<String>(value: voiceRaw, label: '…'),
      );
    }

    final bool aiHasKey = saved.containsKey(ai);
    final bool voiceHasKey = saved.containsKey(voice);
    final bool aiOwnChosen = aiIsOwn && (aiService != null || loadingServices);
    final bool voiceOwnChosen =
        voiceIsOwn && (voiceService != null || loadingServices);
    final bool hasOwn =
        aiHasKey || voiceHasKey || aiOwnChosen || voiceOwnChosen;
    final String? otherReader = ownOtherReader(
      keyFallback: v.boolOf(SettingKeys.keyFallback),
      savedKeys: saved,
    );

    // 'builtin' and 'phone' need no key; a saved key can be picked at once.
    void pick(String slot, String id) {
      if (id == '__own_add__' || isOwnServiceId(id)) {
        pickOwnService(
          context: context,
          ref: ref,
          v: v,
          slot: slot,
          id: id,
          services: services,
          otherReader: otherReader,
        );
      } else if (id == 'builtin' || id == 'phone' || saved.containsKey(id)) {
        v.setString(
          slot == 'ai' ? kPreferredAgentSetting : kVoiceProviderSetting,
          id,
        );
      } else {
        _openKey(context, ref, slot, id, saved);
      }
    }

    final List<Widget> rows = <Widget>[
      SettingsPickRow<String>(
        label: 'AI agent',
        sub: 'Understands you and reads food photos',
        wrap: true,
        options: aiOptions,
        selected: aiOptions.any((o) => o.value == ai) ? ai : 'builtin',
        onSelected: (String id) => pick('ai', id),
      ),
      if (aiHasKey && _info(store, ai) != null)
        SettingsActionRow(
          label: '${_info(store, ai)!.name} key',
          sub: 'Ends in ${saved[ai]}',
          cta: 'Change',
          onTap: () => _openKey(context, ref, 'ai', ai, saved),
        ),
      if (aiOwnChosen && aiService != null)
        SettingsActionRow(
          label: aiService.name,
          sub: ownAgentSub(aiService, otherReader),
          cta: 'Change',
          onTap: () => openOwnServiceChange(
            context: context,
            ref: ref,
            v: v,
            slot: 'ai',
            service: aiService,
            otherReader: otherReader,
          ),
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
        wrap: true,
        options: voiceOpts,
        selected: voiceOpts.any((o) => o.value == voice) ? voice : 'phone',
        onSelected: (String id) => pick('voice', id),
      ),
      if (voiceHasKey && _info(store, voice) != null)
        SettingsActionRow(
          label: '${_info(store, voice)!.name} key',
          sub:
              'Ends in ${saved[voice]}'
              '${voice == ai ? ', same as your agent' : ''}',
          cta: 'Change',
          onTap: () => _openKey(context, ref, 'voice', voice, saved),
        ),
      if (voiceOwnChosen && voiceService != null)
        SettingsActionRow(
          label: voiceService.name,
          sub: ownVoiceSub(voiceService),
          cta: 'Change',
          onTap: () => openOwnServiceChange(
            context: context,
            ref: ref,
            v: v,
            slot: 'voice',
            service: voiceService,
            otherReader: otherReader,
          ),
        ),
      if (hasOwn)
        SettingsSwitchRow(
          label: 'If a key stops working',
          sub: 'Use another saved key or built in, and tell me',
          value: v.boolOf(SettingKeys.keyFallback),
          onChanged: (bool x) => v.setBool(SettingKeys.keyFallback, x),
        ),
    ];

    return settingsPaneBody(
      rows,
      hasOwn
          ? 'Keys stay locked on this phone. The service bills you for '
                'what you use.'
          : 'Have an account with one of these, or with any '
                'OpenAI-compatible service? Pick it and paste your key.',
    );
  }
}
