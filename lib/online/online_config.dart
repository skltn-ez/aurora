/// Where Aurora online lives, baked in at build time.
///
/// All three values are empty in a build without the online service.
library;

/// The Supabase project URL, such as `https://abcdef.supabase.co`.
const String onlineUrl = String.fromEnvironment('AURORA_ONLINE_URL');

/// The public key of that project. Safe to ship; it is not a secret.
const String onlineKey = String.fromEnvironment('AURORA_ONLINE_KEY');

/// The web address of Aurora online, without `https://`.
const String onlineAddress = String.fromEnvironment('AURORA_ONLINE_ADDRESS');

/// True only when this build was given the online service.
bool get onlineConfigured =>
    onlineUrl.isNotEmpty && onlineKey.isNotEmpty && onlineAddress.isNotEmpty;
