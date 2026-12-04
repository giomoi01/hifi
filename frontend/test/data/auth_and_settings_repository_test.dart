import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/domain/models/app_settings.dart';

class _InMemorySecureStoragePort implements SecureStoragePort {
  final Map<String, String> _store = {};

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }
}

void main() {
  _authRepositoryTests();
  _settingsRepositoryTests();
}

void _authRepositoryTests() {
  group('AuthRepository', () {
    late _InMemorySecureStoragePort storage;
    late AuthRepository auth;

    setUp(() {
      storage = _InMemorySecureStoragePort();
      auth = AuthRepository(
        secureStorage: storage,
        cryptoService: CryptoService(),
      );
    });

    test('setupPin configures credentials, recovery key, and active key',
        () async {
      expect(await auth.hasPinSetup(), isFalse);

      final recoveryKey = await auth.setupPin('123456');

      expect(await auth.hasPinSetup(), isTrue);
      expect(
        RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')
            .hasMatch(recoveryKey),
        isTrue,
      );
      expect(auth.activeMasterKey, isNotNull);
      expect(auth.databasePassword, isNotNull);
    });

    test('verifyPin unlocks with correct PIN and rejects wrong PIN', () async {
      await auth.setupPin('246810');
      final originalKey = List<int>.from(auth.activeMasterKey!);

      auth.lock();
      expect(auth.activeMasterKey, isNull);
      expect(await auth.verifyPin('000000'), isFalse);
      expect(auth.activeMasterKey, isNull);

      expect(await auth.verifyPin('246810'), isTrue);
      expect(auth.activeMasterKey, equals(originalKey));
    });

    test('verifyRecoveryKey unlocks master key regardless of case/dashes',
        () async {
      final recoveryKey = await auth.setupPin('112233');
      final originalKey = List<int>.from(auth.activeMasterKey!);

      auth.lock();
      expect(await auth.verifyRecoveryKey('INVALID-KEY-0000-0000'), isFalse);

      final formatted = recoveryKey.replaceAll('-', ' ').toLowerCase();
      expect(await auth.verifyRecoveryKey(formatted), isTrue);
      expect(auth.activeMasterKey, equals(originalKey));
    });

    test('changePin updates PIN while preserving master key', () async {
      await auth.setupPin('111111');
      final originalKey = List<int>.from(auth.activeMasterKey!);

      expect(await auth.changePin('999999', '222222'), isFalse);
      expect(await auth.changePin('111111', '222222'), isTrue);

      auth.lock();
      expect(await auth.verifyPin('111111'), isFalse);
      expect(await auth.verifyPin('222222'), isTrue);
      expect(auth.activeMasterKey, equals(originalKey));
    });
  });
}

void _settingsRepositoryTests() {
  group('SettingsRepository', () {
    late _InMemorySecureStoragePort storage;
    late SettingsRepository repo;

    setUp(() {
      storage = _InMemorySecureStoragePort();
      repo = SettingsRepository(secureStorage: storage);
    });

    test('loadSettings returns defaults when empty or malformed', () async {
      expect(await repo.loadSettings(), const AppSettings());

      await storage.write(key: 'hifi_app_settings', value: '{bad-json');
      expect(await repo.loadSettings(), const AppSettings());
    });

    test('saveSettings and loadSettings round-trip settings', () async {
      const custom = AppSettings(
        darkMediaViewer: true,
        autoLockOnBackground: false,
        externalStoragePath: '/storage/vault',
      );

      await repo.saveSettings(custom);
      final loaded = await repo.loadSettings();
      expect(loaded, custom);
    });
  });
}
