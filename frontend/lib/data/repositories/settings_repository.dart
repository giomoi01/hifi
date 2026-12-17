import 'dart:convert';

import '../../domain/models/app_settings.dart';
import 'auth_repository.dart';

/// Repository for persisting and loading [AppSettings] via [SecureStoragePort].
class SettingsRepository {
  static const String _settingsKey = 'hifi_app_settings';

  final SecureStoragePort _secureStorage;
  AppSettings? _cachedSettings;

  SettingsRepository({SecureStoragePort? secureStorage})
      : _secureStorage = secureStorage ?? FlutterSecureStoragePort();

  /// Latest cached settings loaded or saved during this app session.
  AppSettings get cachedSettings => _cachedSettings ?? const AppSettings();

  /// Loads persisted settings or returns default [AppSettings] if absent.
  Future<AppSettings> loadSettings() async {
    final raw = await _secureStorage.read(key: _settingsKey);
    if (raw == null || raw.isEmpty) {
      _cachedSettings = const AppSettings();
      return _cachedSettings!;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cachedSettings = AppSettings.fromMap(decoded);
        return _cachedSettings!;
      }
    } on FormatException {
      _cachedSettings = const AppSettings();
      return _cachedSettings!;
    }
    _cachedSettings = const AppSettings();
    return _cachedSettings!;
  }

  /// Persists [settings] as JSON in secure storage.
  Future<void> saveSettings(AppSettings settings) async {
    _cachedSettings = settings;
    final encoded = jsonEncode(settings.toMap());
    await _secureStorage.write(key: _settingsKey, value: encoded);
  }
}
