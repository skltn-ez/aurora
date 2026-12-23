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
import 'service_picker_sheet.dart';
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

  /// Picks [id] the way its pill did: a ready service at once, a saved own
  /// service through its sheet, a keyed service without a key through the
  /// key sheet.
  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    SettingsValues v,
    String slot,
    String id,
  ) async {
    final Map<String, String> saved =
        ref.read(savedKeysProvider).value ?? const <String, String>{};
    final List<OwnServiceView> services =
        ref.read(ownServicesListProvider).value ?? const <OwnServiceView>[];
    if (id == '__own_add__' || isOwnServiceId(id)) {
      await pickOwnService(
        context: context,
        ref: ref,
        v: v,
        slot: slot,
        id: id,
        services: services,
        otherReader: ownOtherReader(
          keyFallback: v.boolOf(SettingKeys.keyFallback),
          savedKeys: saved,
        ),
      );
    } else if (id == 'builtin' || id == 'phone' || saved.containsKey(id)) {
      await v.setString(
        slot == 'ai' ? kPreferredAgentSetting : kVoiceProviderSetting,
        id,
      );
    } else {
      await _openKey(context, ref, slot, id, saved);
    }
  }

  /// Opens the picker, waits for it to close, then acts with this pane's
  /// own context. A sheet's context is gone once it has closed.
  Future<void> _openPicker(
    BuildContext context,
    WidgetRef ref,
    SettingsValues v,
    String slot,
    List<ServiceChoice> choices,
    String selected,
  ) async {
    final ServicePickerResult? result = await showServicePickerSheet(
      context,
      title: slot == 'ai' ? 'AI agent' : 'Voice',
      explanation: slot == 'ai'
          ? 'Understands you and reads food photos'
          : 'Hears you and reads answers aloud',
      choices: choices,
      selectedId: selected,
    );
    if (result == null || !context.mounted) return;
    if (result.action == ServicePickerAction.choose) {
      await _pick(context, ref, v, slot, result.id);
      return;
    }
    final Map<String, String> saved =
        ref.read(savedKeysProvider).value ?? const <String, String>{};
    if (isOwnServiceId(result.id)) {
      final List<OwnServiceView> services =
          ref.read(ownServicesListProvider).value ?? const <OwnServiceView>[];
      final OwnServiceView? service = ownServiceById(services, result.id);
      if (service == null || !context.mounted) return;
      await openOwnServiceChange(
        context: context,
        ref: ref,
        v: v,
        slot: slot,
        service: service,
        otherReader: ownOtherReader(
          keyFallback: v.boolOf(SettingKeys.keyFallback),
          savedKeys: saved,
        ),
      );
    } else {
      await _openKey(context, ref, slot, result.id, saved);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, String> saved =
        ref.watch(savedKeysProvider).value ?? const <String, String>{};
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

    // The services in the design's pill order, with the same texts the
    // picker shows under each name.
    final List<ServiceChoice> aiChoices = agentChoices(
      savedKeys: saved,
      services: services,
    );
    final List<ServiceChoice> voiceChoicesList = voiceChoices(
      savedKeys: saved,
      services: services,
    );
    // While loading, keep an unknown selected own id selectable (no overwrite).
    if (loadingServices && aiIsOwn && aiService == null) {
      aiChoices.insert(
        aiChoices.length - 1,
        ServiceChoice(id: aiRaw, name: '…', detail: ''),
      );
    }
    if (loadingServices && voiceIsOwn && voiceService == null) {
      voiceChoicesList.insert(
        voiceChoicesList.length - 1,
        ServiceChoice(id: voiceRaw, name: '…', detail: ''),
      );
    }

    final bool aiHasKey = saved.containsKey(ai);
    final bool voiceHasKey = saved.containsKey(voice);
    final bool aiOwnChosen = aiIsOwn && (aiService != null || loadingServices);
    final bool voiceOwnChosen =
        voiceIsOwn && (voiceService != null || loadingServices);
    final bool hasOwn =
        aiHasKey || voiceHasKey || aiOwnChosen || voiceOwnChosen;

    final List<Widget> rows = <Widget>[
      _ServiceRow(
        label: 'AI agent',
        line: serviceChoiceLine(aiChoices, ai),
        onTap: () => _openPicker(context, ref, v, 'ai', aiChoices, ai),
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
      _ServiceRow(
        label: 'Voice',
        line: serviceChoiceLine(voiceChoicesList, voice),
        onTap: () =>
            _openPicker(context, ref, v, 'voice', voiceChoicesList, voice),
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

/// One "what is in use" row: the label, the quiet line, a chevron on the
/// right, and the whole row as one button at least 56 high.
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.label,
    required this.line,
    required this.onTap,
  });

  final String label;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$label, $line',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: theme.text.button17.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.text.body15.copyWith(color: c.mute2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.chevron_right, size: 18, color: c.mute2),
            ],
          ),
        ),
      ),
    );
  }
}
