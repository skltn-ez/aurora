/// Picks the recognizer locale closest to the phone's language: exact
/// language and region first, then a sensible same-language region, then
/// English.
library;

/// Returns the supported locale id to use for device locale tag [device]
/// (like `fr-FR` or `en`), or null when [supported] is empty.
///
/// Matching ignores case and treats `_` and `-` as the same separator.
String? pickLocaleId(List<String> supported, String device) {
  if (supported.isEmpty) return null;
  final String normalized = device.trim().toLowerCase().replaceAll('-', '_');
  final int sep = normalized.indexOf('_');
  final String lang = sep < 0 ? normalized : normalized.substring(0, sep);
  final String country = sep < 0 ? '' : normalized.substring(sep + 1);

  final List<(String raw, String lang, String country)> entries =
      <(String raw, String lang, String country)>[];
  for (final String raw in supported) {
    final String id = raw.trim().toLowerCase().replaceAll('-', '_');
    if (id.isEmpty) continue;
    final int i = id.indexOf('_');
    final String idLang = i < 0 ? id : id.substring(0, i);
    final String idCountry = i < 0 ? '' : id.substring(i + 1);
    entries.add((raw, idLang, idCountry));
    if (id == normalized && (lang != 'en' || country.isNotEmpty)) return raw;
  }

  if (lang == 'en') {
    final bool southAsia = const <String>{
      'NP',
      'BD',
      'LK',
      'PK',
      'BT',
      'IN',
    }.contains(country.toUpperCase());
    final List<String> preferred = southAsia
        ? const <String>['en_in', 'en_gb', 'en_us']
        : const <String>['en_us', 'en_gb'];
    for (final String want in preferred) {
      for (final (String raw, String idLang, String idCountry) in entries) {
        if (idLang == 'en' && idCountry.isNotEmpty) {
          if ('${idLang}_$idCountry' == want) return raw;
        }
      }
    }
    for (final (String raw, String idLang, String idCountry) in entries) {
      if (idLang == 'en' && idCountry.isEmpty) return raw;
    }
    for (final (String raw, String idLang, _) in entries) {
      if (idLang == 'en') return raw;
    }
  } else {
    for (final (String raw, String idLang, _) in entries) {
      if (idLang == lang) return raw;
    }
  }

  // Unknown language: keep the old English fallback, plain `en` first.
  for (final (String raw, String idLang, String idCountry) in entries) {
    if (idLang == 'en' && idCountry.isEmpty) return raw;
  }
  for (final String want in const <String>['en_us', 'en_gb']) {
    for (final (String raw, String idLang, String idCountry) in entries) {
      if (idLang == 'en' && '${idLang}_$idCountry' == want) return raw;
    }
  }
  for (final (String raw, String idLang, _) in entries) {
    if (idLang == 'en') return raw;
  }
  return supported.first;
}
