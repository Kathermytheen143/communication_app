import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const String _serverUrlKey = 'private_connect_server_url';
  static const String _themeModeKey = 'private_connect_dark_mode';

  final String apiBaseUrl;
  final bool isDarkMode;

  const AppConfig({
    required this.apiBaseUrl,
    required this.isDarkMode,
  });

  String get wsBaseUrl {
    if (apiBaseUrl.startsWith('https://')) {
      return apiBaseUrl.replaceFirst('https://', 'wss://');
    }
    if (apiBaseUrl.startsWith('http://')) {
      return apiBaseUrl.replaceFirst('http://', 'ws://');
    }
    return 'ws://$apiBaseUrl';
  }

  AppConfig copyWith({String? apiBaseUrl, bool? isDarkMode}) {
    return AppConfig(
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      isDarkMode: isDarkMode ?? this.isDarkMode,
    );
  }

  static Future<AppConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_serverUrlKey);
    final dark = prefs.getBool(_themeModeKey) ?? true;
    return AppConfig(
      apiBaseUrl: (savedUrl != null && savedUrl.trim().isNotEmpty)
          ? savedUrl.trim()
          : defaultApiBaseUrl,
      isDarkMode: dark,
    );
  }

  static Future<void> saveServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverUrlKey, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  static Future<void> saveDarkMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themeModeKey, isDark);
  }
}

class AppConfigNotifier extends StateNotifier<AppConfig> {
  AppConfigNotifier(super.initial);

  Future<void> setServerUrl(String url) async {
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    await AppConfig.saveServerUrl(normalized);
    state = state.copyWith(apiBaseUrl: normalized);
  }

  Future<void> setDarkMode(bool isDark) async {
    await AppConfig.saveDarkMode(isDark);
    state = state.copyWith(isDarkMode: isDark);
  }
}

final appConfigProvider = StateNotifierProvider<AppConfigNotifier, AppConfig>((ref) {
  throw UnimplementedError('appConfigProvider must be overridden in main.dart');
});
