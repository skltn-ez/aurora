const String onlineUrl = String.fromEnvironment('AURORA_ONLINE_URL');
const String onlineKey = String.fromEnvironment('AURORA_ONLINE_KEY');
const String onlineAddress = String.fromEnvironment('AURORA_ONLINE_ADDRESS');
bool get onlineConfigured =>
    onlineUrl.isNotEmpty && onlineKey.isNotEmpty && onlineAddress.isNotEmpty;
