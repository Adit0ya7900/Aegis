import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class AppConfig {
  static const double defaultRadiusKm = 5.0;

  /// Optional build-time override: flutter build web --dart-define=API_BASE_URL=https://example.com
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get defaultBaseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl.replaceAll(RegExp(r'/+$'), '');
    // On web the backend serves the app, so API and page share one origin.
    if (kIsWeb && !Uri.base.host.contains('localhost') && Uri.base.host != '127.0.0.1') {
      return Uri.base.origin;
    }
    if (kIsWeb) return 'http://localhost:4000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:4000';
    }
    return 'http://localhost:4000';
  }
}
