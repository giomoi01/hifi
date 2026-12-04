import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/models/intruder_log.dart';
import '../services/crypto_service.dart';
import '../services/storage_service.dart';
import 'auth_repository.dart';

/// Manages encrypted intruder selfie photos and metadata independently of vault lock state.
class IntruderRepository {
  static const String _intruderKeyStorageKey = 'hifi_intruder_key';
  static const String _intruderLogsStorageKey = 'hifi_intruder_logs';
  static const String _intruderFolderName = 'intruders';

  final CryptoService _cryptoService;
  final StorageService _storageService;
  final SecureStoragePort _secureStorage;
  final Uuid _uuid;

  IntruderRepository({
    CryptoService? cryptoService,
    StorageService? storageService,
    SecureStoragePort? secureStorage,
    Uuid? uuid,
  })  : _cryptoService = cryptoService ?? CryptoService(),
        _storageService = storageService ?? StorageService(),
        _secureStorage = secureStorage ?? FlutterSecureStoragePort(),
        _uuid = uuid ?? const Uuid();

  /// Encrypts [imageBytes] with the dedicated intruder key and records a new log.
  Future<IntruderLog> recordIntruder({
    required Uint8List imageBytes,
    required String attemptedPin,
  }) async {
    final id = _uuid.v4();
    final encryptedFileName = 'intruder_$id.enc';
    final key = await _getOrCreateKey();
    final encryptedBytes = await _cryptoService.encryptBytes(imageBytes, key);

    final dir = await _ensureIntruderDir();
    await File(p.join(dir.path, encryptedFileName))
        .writeAsBytes(encryptedBytes, flush: true);

    final log = IntruderLog(
      id: id,
      encryptedFileName: encryptedFileName,
      attemptedPin: attemptedPin,
      capturedAt: DateTime.now(),
    );
    final logs = await getLogs();
    logs.insert(0, log);
    await _saveLogs(logs);
    return log;
  }

  /// Returns all recorded intruder logs sorted newest-first.
  Future<List<IntruderLog>> getLogs() async {
    final raw = await _secureStorage.read(key: _intruderLogsStorageKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final logs = decoded
          .whereType<Map<String, dynamic>>()
          .map(IntruderLog.fromMap)
          .toList();
      logs.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      return logs;
    } on FormatException {
      return [];
    }
  }

  /// Decrypts the captured image for [log], or returns `null` if unavailable.
  Future<Uint8List?> decryptLogImage(IntruderLog log) async {
    try {
      final key = await _readExistingKey();
      if (key == null) return null;

      final dir = await _ensureIntruderDir();
      final file = File(p.join(dir.path, log.encryptedFileName));
      if (!await file.exists()) return null;

      final encryptedBytes = await file.readAsBytes();
      return await _cryptoService.decryptBytes(encryptedBytes, key);
    } on Object {
      return null;
    }
  }

  /// Deletes the log entry with [id] and removes its encrypted image file.
  Future<void> deleteLog(String id) async {
    final logs = await getLogs();
    final remaining = <IntruderLog>[];
    for (final log in logs) {
      if (log.id == id) {
        await _deleteImageFile(log.encryptedFileName);
      } else {
        remaining.add(log);
      }
    }
    await _saveLogs(remaining);
  }

  /// Removes all intruder logs and deletes all encrypted intruder photos.
  Future<void> clearAll() async {
    final logs = await getLogs();
    for (final log in logs) {
      await _deleteImageFile(log.encryptedFileName);
    }
    await _secureStorage.delete(key: _intruderLogsStorageKey);
  }

  Future<Uint8List?> _readExistingKey() async {
    final encoded = await _secureStorage.read(key: _intruderKeyStorageKey);
    if (encoded == null || encoded.isEmpty) return null;
    return Uint8List.fromList(base64Decode(encoded));
  }

  Future<Uint8List> _getOrCreateKey() async {
    final existing = await _readExistingKey();
    if (existing != null) return existing;

    final freshKey = _cryptoService.generateSalt(CryptoService.keyLengthBytes);
    await _secureStorage.write(
      key: _intruderKeyStorageKey,
      value: base64Encode(freshKey),
    );
    return freshKey;
  }

  Future<Directory> _ensureIntruderDir() async {
    final baseDir = await _storageService.ensureVaultDirectory();
    final dir = Directory(p.join(baseDir.path, _intruderFolderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _deleteImageFile(String encryptedFileName) async {
    final dir = await _ensureIntruderDir();
    final file = File(p.join(dir.path, encryptedFileName));
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _saveLogs(List<IntruderLog> logs) async {
    final encoded = jsonEncode(logs.map((log) => log.toMap()).toList());
    await _secureStorage.write(key: _intruderLogsStorageKey, value: encoded);
  }
}
