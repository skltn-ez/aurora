import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../shared/shared.dart';

Widget ownFieldLabel(AuroraTheme theme, AuroraColors c, String label) =>
    Text(label, style: theme.text.body15.copyWith(color: c.mute));

Widget ownErrorText(AuroraTheme theme, AuroraColors c, String message) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Semantics(
        liveRegion: true,
        child: Text(message, style: theme.text.body15.copyWith(color: c.red)),
      ),
    );

/// Whether [url] is an address that would be used without a locked
/// connection.
bool ownAddressIsOpen(String url) {
  final OwnAddressResult parsed = parseOwnAddress(url);
  return parsed is OwnAddressValid && !keyMayTravel(parsed.uri);
}

Widget ownPlainInput(
  AuroraTheme theme,
  AuroraColors c, {
  TextEditingController? controller,
  required String hint,
  required String semanticLabel,
  String? initialValue,
  required ValueChanged<String> onChanged,
}) {
  return Semantics(
    label: semanticLabel,
    textField: true,
    child: Container(
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      constraints: const BoxConstraints(minHeight: 52),
      alignment: Alignment.centerLeft,
      child: TextFormField(
        controller: controller,
        initialValue: controller == null ? initialValue : null,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.none,
        onChanged: onChanged,
        style: theme.text.input17.copyWith(color: c.ink),
        cursorColor: c.accent,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: theme.text.input17.copyWith(color: c.mute),
        ),
      ),
    ),
  );
}

Widget ownInputBox({
  required AuroraTheme theme,
  required AuroraColors c,
  required TextEditingController controller,
  required String hint,
  required String semanticLabel,
  required String? error,
  required VoidCallback onPaste,
  required bool showPaste,
  required ValueChanged<String> onChanged,
  bool obscure = false,
  TextInputType? keyboardType,
}) {
  final bool hasError = error != null;
  return Container(
    decoration: BoxDecoration(
      color: c.soft,
      borderRadius: BorderRadius.circular(theme.radii.r20),
      border: Border.all(
        color: hasError ? c.red : Colors.transparent,
        width: 2,
      ),
    ),
    padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            label: semanticLabel,
            textField: true,
            child: TextField(
              controller: controller,
              obscureText: obscure,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType:
                  keyboardType ??
                  (obscure
                      ? TextInputType.visiblePassword
                      : TextInputType.text),
              autofillHints: const <String>[],
              enableIMEPersonalizedLearning: false,
              textCapitalization: TextCapitalization.none,
              onChanged: onChanged,
              style: theme.text.input17.copyWith(color: c.ink),
              cursorColor: c.accent,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: theme.text.input17.copyWith(color: c.mute),
              ),
            ),
          ),
        ),
        if (showPaste)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: TextButton(
              onPressed: onPaste,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                backgroundColor: c.card,
                foregroundColor: c.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(theme.radii.r16),
                ),
              ),
              child: Text(
                'Paste',
                style: theme.text.body15.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    ),
  );
}

Widget ownOptionPill(
  AuroraTheme theme,
  AuroraColors c, {
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) {
  return AuroraPressable(
    onTap: onTap,
    semanticLabel: label,
    toggled: selected,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? c.pill : c.soft,
        borderRadius: BorderRadius.circular(theme.radii.r22),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            style: theme.text.button15.copyWith(
              color: selected ? c.onpill : c.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

String ownStatusMessage(
  OwnTestStatus status, {
  String? host,
  String? name,
  String? model,
}) {
  final String who = (name == null || name.isEmpty) ? 'This service' : name;
  final String where = (host == null || host.isEmpty) ? 'that address' : host;
  return switch (status) {
    OwnTestStatus.works => '',
    OwnTestStatus.badAddress =>
      "That address doesn't look right. Your service calls it the base URL.",
    OwnTestStatus.notHttps => "Use https:// so nobody can read your key on the way. Plain http is only for a server on your home network.",
    OwnTestStatus.needsKey => 'This service needs a key.',
    OwnTestStatus.badKey =>
      '$who answered, but did not accept this key. Copy the whole key and try again.',
    OwnTestStatus.noSuchModel =>
      (model == null || model.isEmpty)
          ? "$who doesn't have that model. Check the name or pick another."
          : '$who does not have a model called $model. Check the name or pick another.',
    OwnTestStatus.offline =>
      'Nothing answered at $where. Check your internet and the address. It often ends in /v1.',
    OwnTestStatus.limitReached =>
      "This service says you've reached its limit. Try again later.",
    OwnTestStatus.notSupported =>
      "This model can't do that on this service. Pick another one.",
    OwnTestStatus.failed =>
      "Couldn't connect. Check the address and try again.",
  };
}

bool ownIsHomeHost(String host) {
  final String h = host.toLowerCase();
  if (h == 'localhost' || h == '::1' || h == '[::1]') return true;
  final Match? m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(h);
  if (m == null) return false;
  int p(int i) => int.parse(m.group(i)!);
  final int a = p(1);
  final int b = p(2);
  if (a == 10 || a == 127) return true;
  if (a == 192 && b == 168) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 169 && b == 254) return true;
  return false;
}

String ownHostOf(String url) => Uri.tryParse(url.trim())?.host ?? '';

List<Widget> ownPickField(
  AuroraTheme theme,
  AuroraColors c, {
  required String fieldName,
  required String label,
  required String hint,
  required List<String> candidates,
  required String value,
  required TextEditingController typedCtrl,
  required TextEditingController searchCtrl,
  required String? error,
  List<(String, String)> last = const <(String, String)>[],
  String note = '',
  required ValueChanged<String> onPick,
  required ValueChanged<String> onSearch,
  required ValueChanged<String> onTyped,
}) {
  final String q = searchCtrl.text.trim().toLowerCase();
  List<String> shown = candidates;
  final bool many = candidates.length > 8;
  if (many) {
    shown = candidates
        .where((String id) => id.toLowerCase().contains(q))
        .toList();
    if (shown.length > 8) shown = shown.take(8).toList();
    if (value.isNotEmpty &&
        value != 'typed' &&
        value != 'off' &&
        value != 'phone' &&
        candidates.contains(value) &&
        !shown.contains(value)) {
      shown = <String>[...shown.take(7), value];
    }
  }
  if (value.isNotEmpty &&
      value != 'typed' &&
      value != 'off' &&
      value != 'phone' &&
      !shown.contains(value)) {
    shown = <String>[...shown, value];
  }
  final List<(String, String)> options = <(String, String)>[
    for (final String id in shown) (id, id),
    ...last,
    ('typed', 'Type a name'),
  ];
  final List<Widget> out = <Widget>[
    ownFieldLabel(theme, c, label),
    const SizedBox(height: 8),
  ];
  if (many) {
    out.add(
      ownPlainInput(
        theme,
        c,
        controller: searchCtrl,
        hint: 'Search models',
        semanticLabel: 'Search models',
        onChanged: onSearch,
      ),
    );
    out.add(const SizedBox(height: 8));
  }
  out.add(
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final (String id, String text) in options)
          ownOptionPill(
            theme,
            c,
            label: text,
            selected: value == id,
            onTap: () => onPick(id),
          ),
      ],
    ),
  );
  if (value == 'typed') {
    out.add(const SizedBox(height: 10));
    out.add(
      ownPlainInput(
        theme,
        c,
        controller: typedCtrl,
        hint: hint,
        semanticLabel: hint,
        onChanged: onTyped,
      ),
    );
  }
  if (error != null) out.add(ownErrorText(theme, c, error));
  if (note.isNotEmpty) {
    out.add(const SizedBox(height: 8));
    out.add(Text(note, style: theme.text.body15.copyWith(color: c.mute)));
  }
  return out;
}
