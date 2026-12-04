import 'dart:convert';

import '../../domain/models/app_settings.dart';
import 'auth_repository.dart';

/// Repository for persisting and loading [AppSettings] via [SecureStoragePort].
class SettingsRepository {
  static const String _settingsKey = 'hifi_app_settings';

  final SecureStoragePort _secureStorage;

  SettingsRepository({SecureStoragePort? secureStorage})
      : _secureStorage = secureStorage ?? FlutterSecureStoragePort();

  /// Loads persisted settings or returns default [AppSettings] if absent.
  Future<AppSettings> loadSettings() async {
    final raw = await _secureStorage.read(key: _settingsKey);
    if (raw == null || raw.isEmpty) {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromMap(decoded);
      }
    } on FormatException {
      return const AppSettings();
    }
    return const AppSettings();
  }

  /// Persists [settings] as JSON in secure storage.
  Future<void> saveSettings(AppSettings settings) async {
    final encoded = jsonEncode(settings.toMap());
    await _secureStorage.write(key: _settingsKey, value: encoded);
  }
}
