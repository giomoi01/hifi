import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/vault_session_mode.dart';
import 'package:path/path.dart' as p;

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
  _authDecoyTests();
  _storageDecoyTests();
}

void _authDecoyTests() {
  group('AuthRepository Decoy Vault', () {
    late AuthRepository auth;

    setUp(() async {
      auth = AuthRepository(
        secureStorage: _InMemorySecureStoragePort(),
        cryptoService: CryptoService(),
      );
      await auth.setupPin('123456');
    });

    test('setupDecoyPin throws ArgumentError when matching primary PIN',
        () async {
      await expectLater(
        auth.setupDecoyPin('123456'),
        throwsArgumentError,
      );
      expect(await auth.hasDecoyPinSetup(), isFalse);
    });

    test('setupDecoyPin succeeds with a different PIN', () async {
      await auth.setupDecoyPin('654321');
      expect(await auth.hasDecoyPinSetup(), isTrue);
    });

    test('verifyPinWithMode returns main, decoy with distinct key, or null',
        () async {
      final mainKey = Uint8List.fromList(auth.activeMasterKey!);
      await auth.setupDecoyPin('654321');
      auth.lock();

      expect(await auth.verifyPinWithMode('123456'), VaultSessionMode.main);
      expect(auth.isDecoyMode, isFalse);
      expect(auth.activeMasterKey, equals(mainKey));

      expect(await auth.verifyPinWithMode('654321'), VaultSessionMode.decoy);
      expect(auth.isDecoyMode, isTrue);
      expect(auth.activeMasterKey, isNotNull);
      expect(auth.activeMasterKey, isNot(equals(mainKey)));

      expect(await auth.verifyPinWithMode('000000'), isNull);
    });
  });
}

void _storageDecoyTests() {
  group('StorageService Decoy Vault', () {
    late Directory tempRoot;
    late String vaultPath;
    late StorageService storage;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('hifi_decoy_test_');
      vaultPath = p.join(tempRoot.path, 'vault_dir');
      storage = StorageService(vaultPathOverride: vaultPath);
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('getDatabasePath returns decoy_vault.db for decoy mode', () async {
      final dbPath = await storage.getDatabasePath(
        mode: VaultSessionMode.decoy,
      );

      expect(p.basename(dbPath), StorageService.decoyDbFileName);
      expect(dbPath, p.join(vaultPath, StorageService.decoyFolderName, StorageService.decoyDbFileName));
    });

    test('ensureVaultDirectory creates isolated decoy directory', () async {
      final mainDir = await storage.ensureVaultDirectory(
        mode: VaultSessionMode.main,
      );
      final decoyDir = await storage.ensureVaultDirectory(
        mode: VaultSessionMode.decoy,
      );

      expect(decoyDir.path, p.join(vaultPath, StorageService.decoyFolderName));
      expect(decoyDir.path, isNot(equals(mainDir.path)));
      expect(await decoyDir.exists(), isTrue);
    });
  });
}
