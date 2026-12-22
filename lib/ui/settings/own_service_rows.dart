/// Own-service rows and actions for the "Your own keys" pane.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'keys_pane.dart';
import 'own_service_sheet.dart';
import 'own_services.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// Saved own services, seeded from [OwnServicesPort.list] then [watch].
final ownServicesListProvider = StreamProvider<List<OwnServiceView>>((
  Ref ref,
) async* {
  final OwnServicesPort port = ref.watch(ownServicesPortProvider);
  yield await port.list();
  yield* port.watch();
});

const List<(String, String)> _keyedAgents = <(String, String)>[
  ('claude', 'Claude'),
  ('openai', 'OpenAI'),
  ('gemini', 'Gemini'),
];

const List<(String, String)> _keyedVoices = <(String, String)>[
  ('openai', 'OpenAI'),
  ('eleven', 'ElevenLabs'),
  ('deepgram', 'Deepgram'),
];

const Map<String, String> _keyedNames = <String, String>{
  'claude': 'Claude',
  'openai': 'OpenAI',
  'gemini': 'Gemini',
  'eleven': 'ElevenLabs',
  'deepgram': 'Deepgram',
};

/// The first saved Claude/OpenAI/Gemini key name when fallback is on.
String? ownOtherReader({
  required bool keyFallback,
  required Map<String, String> savedKeys,
}) {
  if (!keyFallback) return null;
  for (final String id in const <String>['claude', 'openai', 'gemini']) {
    if (savedKeys.containsKey(id)) return _keyedNames[id];
  }
  return null;
}

OwnServiceView? ownServiceById(List<OwnServiceView> services, String id) {
  for (final OwnServiceView s in services) {
    if (s.id == id) return s;
  }
  return null;
}

bool isKnownAgentId(String id) =>
    id == 'builtin' ||
    _keyedNames.containsKey(id) && id != 'eleven' && id != 'deepgram';
bool isKnownVoiceId(String id) =>
    id == 'phone' || id == 'openai' || id == 'eleven' || id == 'deepgram';

String ownPhotoText(OwnServiceView s, String? otherReader) {
  if (s.see == null || s.see!.isEmpty) {
    return otherReader ?? 'off';
  }
  if (s.see == s.ai) return s.ai!;
  return s.see!;
}

String ownAgentSub(OwnServiceView s, String? otherReader) {
  final String ai = s.ai ?? '';
  if (ai.isEmpty) return '';
  if (s.see != null && s.see == s.ai) return '$ai, also for photos';
  final String photo = ownPhotoText(s, otherReader);
  return '$ai, photos: $photo';
}

String ownVoicePart(String? model) {
  if (model == null || model.isEmpty || model == 'phone') return "phone's own";
  return model;
}

String ownVoiceSub(OwnServiceView s) {
  return 'Hears: ${ownVoicePart(s.hear)}, speaks: ${ownVoicePart(s.say)}';
}

List<AuroraSegmentedOption<String>> agentOptions(
  List<OwnServiceView> services,
) {
  return <AuroraSegmentedOption<String>>[
    const AuroraSegmentedOption<String>(value: 'builtin', label: 'Built in'),
    for (final (String id, String name) in _keyedAgents)
      AuroraSegmentedOption<String>(value: id, label: name),
    for (final OwnServiceView s in services)
      AuroraSegmentedOption<String>(value: s.id, label: s.name),
    const AuroraSegmentedOption<String>(
      value: '__own_add__',
      label: '+ OpenAI-compatible',
    ),
  ];
}

List<AuroraSegmentedOption<String>> voiceOptions(
  List<OwnServiceView> services,
) {
  return <AuroraSegmentedOption<String>>[
    const AuroraSegmentedOption<String>(value: 'phone', label: "Phone's own"),
    for (final (String id, String name) in _keyedVoices)
      AuroraSegmentedOption<String>(value: id, label: name),
    for (final OwnServiceView s in services)
      AuroraSegmentedOption<String>(value: s.id, label: s.name),
    const AuroraSegmentedOption<String>(
      value: '__own_add__',
      label: '+ OpenAI-compatible',
    ),
  ];
}

/// True when [id] is a saved own-service id (not builtin/phone/keyed).
bool isOwnServiceId(String id) {
  if (id == 'builtin' || id == 'phone' || id == '__own_add__') return false;
  return !isKnownAgentId(id) && !isKnownVoiceId(id);
}

Future<void> pickOwnService({
  required BuildContext context,
  required WidgetRef ref,
  required SettingsValues v,
  required String slot,
  required String id,
  required List<OwnServiceView> services,
  required String? otherReader,
}) async {
  final String slotKey = slot == 'ai'
      ? kPreferredAgentSetting
      : kVoiceProviderSetting;
  if (id == '__own_add__') {
    final OwnServiceView? created = await showOwnServiceSheet(
      context,
      forVoice: slot == 'voice',
      otherReader: otherReader,
    );
    if (created != null) {
      await v.setString(slotKey, created.id);
      ref.invalidate(ownServicesListProvider);
    }
    return;
  }
  final OwnServiceView? service = ownServiceById(services, id);
  if (service == null) return;
  final bool ready = slot == 'ai'
      ? (service.ai != null && service.ai!.isNotEmpty)
      : ((service.hear != null && service.hear!.isNotEmpty) ||
            (service.say != null && service.say!.isNotEmpty));
  if (!ready) {
    final OwnServiceView? saved = await showOwnServiceSheet(
      context,
      existing: service,
      forVoice: slot == 'voice',
      otherReader: otherReader,
      onRemove: () => removeOwnServiceWithUndo(
        ref: ref,
        v: v,
        service: service,
        messenger: ScaffoldMessenger.of(context),
      ),
    );
    if (saved != null) {
      await v.setString(slotKey, saved.id);
      ref.invalidate(ownServicesListProvider);
    }
    return;
  }
  await v.setString(slotKey, id);
}

Future<void> openOwnServiceChange({
  required BuildContext context,
  required WidgetRef ref,
  required SettingsValues v,
  required String slot,
  required OwnServiceView service,
  required String? otherReader,
}) async {
  final String slotKey = slot == 'ai'
      ? kPreferredAgentSetting
      : kVoiceProviderSetting;
  final OwnServiceView? saved = await showOwnServiceSheet(
    context,
    existing: service,
    forVoice: slot == 'voice',
    otherReader: otherReader,
    onRemove: () => removeOwnServiceWithUndo(
      ref: ref,
      v: v,
      service: service,
      messenger: ScaffoldMessenger.of(context),
    ),
  );
  if (saved != null) {
    await v.setString(slotKey, saved.id);
    ref.invalidate(ownServicesListProvider);
  }
}

Future<void> removeOwnServiceWithUndo({
  required WidgetRef ref,
  required SettingsValues v,
  required OwnServiceView service,
  required ScaffoldMessengerState messenger,
}) async {
  final OwnServicesPort port = ref.read(ownServicesPortProvider);
  final SettingsRepository settings = ref.read(settingsRepositoryProvider);
  final String ai = v.stringOf(kPreferredAgentSetting, fallback: 'builtin');
  final String voice = v.stringOf(kVoiceProviderSetting, fallback: 'phone');
  final bool aiChosen = ai == service.id;
  final bool voiceChosen = voice == service.id;
  final OwnServiceRemoval? removal;
  try {
    removal = await port.remove(service.id);
  } catch (_) {
    showSettingsToast(messenger, "Couldn't remove that service. Try again.");
    return;
  }
  if (removal == null || !removal.removed) {
    showSettingsToast(messenger, "Couldn't remove that service. Try again.");
    return;
  }

  // Reset choices that pointed at this service.
  if (aiChosen) {
    await settings.setString(kPreferredAgentSetting, 'builtin');
  }
  if (voiceChosen) {
    await settings.setString(kVoiceProviderSetting, 'phone');
  }
  ref.invalidate(ownServicesListProvider);

  void undo() {
    () async {
      try {
        final bool restored = await removal!.restore();
        if (!restored) {
          showSettingsToast(messenger, "Couldn't undo that. Try again.");
          return;
        }
        // Settings may be closed by now, so ask the database, not the page.
        final String aiNow =
            await settings.getString(kPreferredAgentSetting) ?? 'builtin';
        final String voiceNow =
            await settings.getString(kVoiceProviderSetting) ?? 'phone';
        // Restore choices only when they were not changed in the meantime.
        if (aiChosen && aiNow == 'builtin') {
          await settings.setString(kPreferredAgentSetting, service.id);
        }
        if (voiceChosen && voiceNow == 'phone') {
          await settings.setString(kVoiceProviderSetting, service.id);
        }
      } catch (_) {
        showSettingsToast(messenger, "Couldn't undo that. Try again.");
      }
    }();
  }

  showSettingsToast(
    messenger,
    '${service.name} removed',
    actionLabel: 'Undo',
    onAction: undo,
  );
}
