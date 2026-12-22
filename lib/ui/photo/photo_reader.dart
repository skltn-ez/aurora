/// Who reads a photo right now, as the name to show on screen. Pure Dart:
/// no widgets.
///
/// This is a synchronous copy of the choice [RemoteAgent.order] makes with
/// `photo: true`, so a screen can name the service without asking the
/// network. When it returns null, no saved key can read a photo and the
/// "I can't read photos yet" sheet is the right answer.
library;

import 'package:aurora/agent/remote/remote_agent.dart';

/// The fixed order for the services that take a key.
const List<AiService> _defaultOrder = <AiService>[
  AiService.claude,
  AiService.openai,
  AiService.gemini,
];

/// The keyed service whose name is [agent], or null when [agent] is not one
/// of them.
AiService? _keyedService(String agent) {
  for (final AiService service in _defaultOrder) {
    if (service.name == agent) return service;
  }
  return null;
}

/// The saved keyed services, in the fixed order. Voice ids such as 'eleven'
/// are in [savedKeys] too, so every entry is checked against the services.
List<AiService> _savedKeyed(Set<String> savedKeys) {
  final List<AiService> out = <AiService>[];
  for (final AiService service in _defaultOrder) {
    if (savedKeys.contains(service.name)) out.add(service);
  }
  return out;
}

/// The display name of the service that would read a photo now, or null when
/// nobody can.
///
/// [agent] is the `preferredAgent` setting: 'builtin', a keyed service name,
/// or the id of a saved own service. [savedKeys] holds the provider ids with
/// a saved key. [keyFallback] is the "If a key stops working" switch. [own]
/// is the list of saved own services, as screens see them.
///
/// Mirrors [RemoteAgent.order] with `photo: true`:
/// - "Built in" calls nobody, even when keys are saved.
/// - A keyed choice goes first when its key is saved; then the other saved
///   keys in the fixed order. [keyFallback] does not change that: it only
///   matters after a call has failed.
/// - A chosen own service comes first when it has a photo model. Without one
///   it is skipped: the saved keys are tried when [keyFallback] is on, and
///   nobody reads photos when it is off.
/// - An unknown or removed id gives null, with the switch on or off.
String? photoReaderName({
  required String agent,
  required Set<String> savedKeys,
  required bool keyFallback,
  List<OwnServiceView> own = const <OwnServiceView>[],
}) {
  // "Built in" means the on-device parser: no service is called.
  if (agent == 'builtin' || agent.isEmpty) return null;

  final List<AiService> saved = _savedKeyed(savedKeys);
  final AiService? keyed = _keyedService(agent);

  // RemoteAgent.order reads AiService.own as "use ownServiceId"; without an
  // id it has no services at all.
  if (agent == AiService.own.name) return null;

  if (keyed != null) {
    if (saved.contains(keyed)) return keyed.displayName;
    if (saved.isNotEmpty) return saved.first.displayName;
    return null;
  }

  // Any other value is the id of a saved own service.
  OwnServiceView? chosen;
  for (final OwnServiceView view in own) {
    if (view.id == agent) {
      chosen = view;
      break;
    }
  }
  // Unknown or removed id: order() returns an empty list.
  if (chosen == null) return null;

  final String? see = chosen.see;
  if (see != null && see.isNotEmpty) {
    // Own services use their own name.
    final String name = chosen.name.trim();
    return name.isEmpty ? AiService.own.displayName : name;
  }

  // No photo model, so the own service is skipped.
  if (!keyFallback) return null;
  if (saved.isEmpty) return null;
  return saved.first.displayName;
}
