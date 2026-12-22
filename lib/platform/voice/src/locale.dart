/// Picks the recognizer locale closest to the phone's language: exact
/// language and region first, then the same language, then English.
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

  String? exact;
  String? sameLang;
  String? english;
  for (final String raw in supported) {
    final String id = raw.trim().toLowerCase().replaceAll('-', '_');
    if (id.isEmpty) continue;
    final int i = id.indexOf('_');
    final String idLang = i < 0 ? id : id.substring(0, i);
    final String idCountry = i < 0 ? '' : id.substring(i + 1);
    if (country.isNotEmpty && idLang == lang && idCountry == country) {
      exact = raw;
      break;
    }
    if (idLang == lang && sameLang == null) sameLang = raw;
    if (idLang == 'en' && english == null) english = raw;
  }
  if (exact != null) return exact;
  if (sameLang != null) return sameLang;
  // English fallback: prefer a plain `en`, then any English locale.
  for (final String raw in supported) {
    if (raw.trim().toLowerCase().replaceAll('-', '_') == 'en') return raw;
  }
  return english ?? supported.first;
}
