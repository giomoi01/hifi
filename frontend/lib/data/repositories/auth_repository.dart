import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/models/vault_session_mode.dart';
import '../services/crypto_service.dart';

/// Abstraction over secure key-value storage to allow faking in unit tests.
abstract interface class SecureStoragePort {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

/// Default [SecureStoragePort] backed by [FlutterSecureStorage].
class FlutterSecureStoragePort implements SecureStoragePort {
  final FlutterSecureStorage _storage;

  FlutterSecureStoragePort({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

/// Manages PIN authentication, Decoy PIN, PBKDF2 hashing, Recovery Key, and master key.
class AuthRepository {
  static const String _pinHashKey = 'hifi_pin_hash';
  static const String _pinSaltKey = 'hifi_pin_salt';
  static const String _pinWrapSaltKey = 'hifi_pin_wrap_salt';
  static const String _wrappedKeyPinKey = 'hifi_wrapped_master_pin';
  static const String _decoyPinHashKey = 'hifi_decoy_pin_hash';
  static const String _decoyPinSaltKey = 'hifi_decoy_pin_salt';
  static const String _decoyPinWrapSaltKey = 'hifi_decoy_pin_wrap_salt';
  static const String _wrappedKeyDecoyPinKey = 'hifi_wrapped_master_decoy_pin';
  static const String _recoveryHashKey = 'hifi_recovery_hash';
  static const String _recoverySaltKey = 'hifi_recovery_salt';
  static const String _recoveryWrapSaltKey = 'hifi_recovery_wrap_salt';
  static const String _wrappedKeyRecoveryKey = 'hifi_wrapped_master_recovery';
  static const String _recoveryAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final SecureStoragePort _secureStorage;
  final CryptoService _cryptoService;
  Uint8List? _activeMasterKey;
  VaultSessionMode _activeMode = VaultSessionMode.main;

  AuthRepository({
    SecureStoragePort? secureStorage,
    CryptoService? cryptoService,
  })  : _secureStorage = secureStorage ?? FlutterSecureStoragePort(),
        _cryptoService = cryptoService ?? CryptoService();

  /// Active 256-bit master key in memory while the vault is unlocked.
  Uint8List? get activeMasterKey => _activeMasterKey;

  /// Active vault session mode (main or decoy).
  VaultSessionMode get activeMode => _activeMode;

  /// Whether the current unlocked session is the decoy vault.
  bool get isDecoyMode => _activeMode == VaultSessionMode.decoy;

  /// SQLCipher password derived from [activeMasterKey].
  String? get databasePassword =>
      _activeMasterKey == null ? null : base64Encode(_activeMasterKey!);

  /// Returns whether a primary PIN has already been configured.
  Future<bool> hasPinSetup() async {
    final hash = await _secureStorage.read(key: _pinHashKey);
    return hash != null && hash.isNotEmpty;
  }

  /// Returns whether a decoy PIN has already been configured.
  Future<bool> hasDecoyPinSetup() async {
    final hash = await _secureStorage.read(key: _decoyPinHashKey);
    return hash != null && hash.isNotEmpty;
  }

  /// Clears the in-memory master key and resets session mode when locking.
  void lock() {
    _activeMasterKey = null;
    _activeMode = VaultSessionMode.main;
  }

  /// Initializes a new vault PIN and returns a newly generated 4x4 Recovery Key.
  Future<String> setupPin(String pin) async {
    final masterKey = _cryptoService.generateSalt(CryptoService.keyLengthBytes);
    final recoveryKey = _generateRecoveryKey();
    await _persistPinCredentials(pin, masterKey);
    await _persistRecoveryCredentials(recoveryKey, masterKey);
    _activeMasterKey = masterKey;
    _activeMode = VaultSessionMode.main;
    return recoveryKey;
  }

  /// Configures an independent decoy vault PIN and 256-bit decoy master key.
  ///
  /// Throws [ArgumentError] if [decoyPin] matches the primary PIN.
  Future<void> setupDecoyPin(String decoyPin) async {
    final matchesMain = await _matchesStoredSecret(
      decoyPin,
      hashKey: _pinHashKey,
      saltKey: _pinSaltKey,
    );
    if (matchesMain) {
      throw ArgumentError('Decoy PIN must not match primary PIN.');
    }

    final decoyMasterKey =
        _cryptoService.generateSalt(CryptoService.keyLengthBytes);
    await _persistCredentialsForKeys(
      decoyPin,
      decoyMasterKey,
      hashKey: _decoyPinHashKey,
      saltKey: _decoyPinSaltKey,
      wrapSaltKey: _decoyPinWrapSaltKey,
      wrappedKeyKey: _wrappedKeyDecoyPinKey,
    );
  }

  /// Verifies [pin] against primary and decoy PINs, returning the matched mode.
  Future<VaultSessionMode?> verifyPinWithMode(String pin) async {
    final mainKey = await _verifyAndUnwrapKey(
      pin,
      hashKey: _pinHashKey,
      saltKey: _pinSaltKey,
      wrapSaltKey: _pinWrapSaltKey,
      wrappedKeyKey: _wrappedKeyPinKey,
    );
    if (mainKey != null) {
      _activeMasterKey = mainKey;
      _activeMode = VaultSessionMode.main;
      return VaultSessionMode.main;
    }

    final decoyKey = await _verifyAndUnwrapKey(
      pin,
      hashKey: _decoyPinHashKey,
      saltKey: _decoyPinSaltKey,
      wrapSaltKey: _decoyPinWrapSaltKey,
      wrappedKeyKey: _wrappedKeyDecoyPinKey,
    );
    if (decoyKey != null) {
      _activeMasterKey = decoyKey;
      _activeMode = VaultSessionMode.decoy;
      return VaultSessionMode.decoy;
    }
    return null;
  }

  /// Verifies [pin] against the stored primary PBKDF2 hash and unlocks main key.
  Future<bool> verifyPin(String pin) async {
    final mainKey = await _verifyAndUnwrapKey(
      pin,
      hashKey: _pinHashKey,
      saltKey: _pinSaltKey,
      wrapSaltKey: _pinWrapSaltKey,
      wrappedKeyKey: _wrappedKeyPinKey,
    );
    if (mainKey == null) return false;
    _activeMasterKey = mainKey;
    _activeMode = VaultSessionMode.main;
    return true;
  }

  /// Verifies [recoveryKey] and unlocks the main master key on success.
  Future<bool> verifyRecoveryKey(String recoveryKey) async {
    final normalized = _normalizeRecoveryKey(recoveryKey);
    final mainKey = await _verifyAndUnwrapKey(
      normalized,
      hashKey: _recoveryHashKey,
      saltKey: _recoverySaltKey,
      wrapSaltKey: _recoveryWrapSaltKey,
      wrappedKeyKey: _wrappedKeyRecoveryKey,
    );
    if (mainKey == null) return false;
    _activeMasterKey = mainKey;
    _activeMode = VaultSessionMode.main;
    return true;
  }

  /// Changes the primary PIN after verifying [oldPin], keeping the master key.
  Future<bool> changePin(String oldPin, String newPin) async {
    final valid = await verifyPin(oldPin);
    if (!valid || _activeMasterKey == null) return false;
    await _persistPinCredentials(newPin, _activeMasterKey!);
    return true;
  }

  /// Resets the primary PIN using a valid [recoveryKey].
  Future<bool> resetPinWithRecoveryKey(String recoveryKey, String newPin) async {
    final valid = await verifyRecoveryKey(recoveryKey);
    if (!valid || _activeMasterKey == null) return false;
    await _persistPinCredentials(newPin, _activeMasterKey!);
    return true;
  }

  Future<void> _persistPinCredentials(String pin, Uint8List masterKey) =>
      _persistCredentialsForKeys(
        pin,
        masterKey,
        hashKey: _pinHashKey,
        saltKey: _pinSaltKey,
        wrapSaltKey: _pinWrapSaltKey,
        wrappedKeyKey: _wrappedKeyPinKey,
      );

  Future<void> _persistRecoveryCredentials(
    String recoveryKey,
    Uint8List masterKey,
  ) =>
      _persistCredentialsForKeys(
        _normalizeRecoveryKey(recoveryKey),
        masterKey,
        hashKey: _recoveryHashKey,
        saltKey: _recoverySaltKey,
        wrapSaltKey: _recoveryWrapSaltKey,
        wrappedKeyKey: _wrappedKeyRecoveryKey,
      );

  Future<void> _persistCredentialsForKeys(
    String secret,
    Uint8List masterKey, {
    required String hashKey,
    required String saltKey,
    required String wrapSaltKey,
    required String wrappedKeyKey,
  }) async {
    final authSalt = _cryptoService.generateSalt();
    final wrapSalt = _cryptoService.generateSalt();
    final hash = await _cryptoService.deriveKey(secret, authSalt);
    final wrapKey = await _cryptoService.deriveKey(secret, wrapSalt);
    final wrappedMaster = await _cryptoService.encryptBytes(masterKey, wrapKey);

    await _secureStorage.write(key: hashKey, value: base64Encode(hash));
    await _secureStorage.write(key: saltKey, value: base64Encode(authSalt));
    await _secureStorage.write(key: wrapSaltKey, value: base64Encode(wrapSalt));
    await _secureStorage.write(
      key: wrappedKeyKey,
      value: base64Encode(wrappedMaster),
    );
  }

  Future<bool> _matchesStoredSecret(
    String secret, {
    required String hashKey,
    required String saltKey,
  }) async {
    final hashB64 = await _secureStorage.read(key: hashKey);
    final saltB64 = await _secureStorage.read(key: saltKey);
    if (hashB64 == null || saltB64 == null) return false;
    final derived = await _cryptoService.deriveKey(secret, base64Decode(saltB64));
    return _constantTimeEquals(derived, base64Decode(hashB64));
  }

  Future<Uint8List?> _verifyAndUnwrapKey(
    String secret, {
    required String hashKey,
    required String saltKey,
    required String wrapSaltKey,
    required String wrappedKeyKey,
  }) async {
    final values = await Future.wait([
      _secureStorage.read(key: hashKey),
      _secureStorage.read(key: saltKey),
      _secureStorage.read(key: wrapSaltKey),
      _secureStorage.read(key: wrappedKeyKey),
    ]);
    final hashB64 = values[0];
    final saltB64 = values[1];
    final wrapSaltB64 = values[2];
    final wrappedB64 = values[3];
    if (hashB64 == null ||
        saltB64 == null ||
        wrapSaltB64 == null ||
        wrappedB64 == null) {
      return null;
    }

    final expectedHash = base64Decode(hashB64);
    final authSalt = base64Decode(saltB64);
    final wrapSalt = base64Decode(wrapSaltB64);
    final derivedKeys = await Future.wait([
      _cryptoService.deriveKey(secret, authSalt),
      _cryptoService.deriveKey(secret, wrapSalt),
    ]);
    if (!_constantTimeEquals(derivedKeys[0], expectedHash)) return null;

    return _cryptoService.decryptBytes(
      base64Decode(wrappedB64),
      derivedKeys[1],
    );
  }

  String _generateRecoveryKey() {
    final random = Random.secure();
    final groups = List<String>.generate(4, (_) {
      final chars = List<String>.generate(
        4,
        (_) => _recoveryAlphabet[random.nextInt(_recoveryAlphabet.length)],
      );
      return chars.join();
    });
    return groups.join('-');
  }

  String _normalizeRecoveryKey(String input) =>
      input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
