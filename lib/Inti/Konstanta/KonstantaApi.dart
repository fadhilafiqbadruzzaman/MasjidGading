// Konstanta base URL dan daftar endpoint REST API backend.
class ApiConstants {
  // Gunakan String.fromEnvironment agar fleksibel, default ke IP LAN Windows host melalui reverse proxy
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.100.10:8000/api',
  );
  static const String storageUrl = String.fromEnvironment(
    'STORAGE_BASE_URL',
    defaultValue: 'http://192.168.100.10:8000/storage',
  );

  static const String keyToken = 'auth_token_key';
  static const String keyUser = 'auth_user_key';

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '66065694409-fr67h2ks34maamjvdcbs9tqhf1iabr5f.apps.googleusercontent.com',
  );

  static String resolveStorageUrl(String? path) {
    final p = (path ?? '').trim();
    if (p.isEmpty) return '';
    if (p.startsWith('http://') || p.startsWith('https://')) return p;
    final origin = baseUrl.endsWith('/api')
        ? baseUrl.substring(0, baseUrl.length - 4)
        : (storageUrl.endsWith('/storage')
            ? storageUrl.substring(0, storageUrl.length - 8)
            : storageUrl);
    return p.startsWith('/') ? '$origin$p' : '$origin/$p';
  }
}
