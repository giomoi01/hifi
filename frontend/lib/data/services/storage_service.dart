import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/vault_session_mode.dart';

/// Manages encrypted file and database paths in the external or fallback vault directory.
class StorageService {
  static const String androidDefaultVaultPath =
      '/storage/emulated/0/Documents/HiFiVault';
  static const String vaultFolderName = 'HiFiVault';
  static const String decoyFolderName = 'decoy';
  static const String defaultDbFileName = 'hifi_vault.db';
  static const String decoyDbFileName = 'decoy_vault.db';

  String? _overridePath;
  String? _resolvedVaultPath;

  StorageService({String? vaultPathOverride})
      : _overridePath = vaultPathOverride;

  /// Overrides the vault directory path and resets any cached resolution.
  void setVaultPathOverride(String? path) {
    _overridePath = path;
    _resolvedVaultPath = null;
  }

  /// Ensures the vault directory for [mode] exists and is writable.
  Future<Directory> ensureVaultDirectory({
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final basePath = await _resolveVaultPath();
    final targetPath = mode == VaultSessionMode.decoy
        ? p.join(basePath, decoyFolderName)
        : basePath;
    final dir = Directory(targetPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Returns the full path for an encrypted file inside the [mode] vault directory.
  Future<String> getEncryptedFilePath(
    String encryptedFileName, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final dir = await ensureVaultDirectory(mode: mode);
    return p.join(dir.path, encryptedFileName);
  }

  /// Returns the SQLCipher database file path for [mode] in a private directory.
  Future<String> getDatabasePath({
    VaultSessionMode mode = VaultSessionMode.main,
    String? fileName,
  }) async {
    final resolvedName = fileName ??
        (mode == VaultSessionMode.decoy ? decoyDbFileName : defaultDbFileName);
    if (_overridePath != null && _overridePath!.isNotEmpty) {
      final dir = await ensureVaultDirectory(mode: mode);
      return p.join(dir.path, resolvedName);
    }
    final appSupport = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(appSupport.path, vaultFolderName));
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }
    return p.join(dbDir.path, resolvedName);
  }

  /// Writes [bytes] to [encryptedFileName] inside the [mode] vault directory.
  Future<File> writeEncryptedBytes(
    String encryptedFileName,
    Uint8List bytes, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final path = await getEncryptedFilePath(encryptedFileName, mode: mode);
    return File(path).writeAsBytes(bytes, flush: true);
  }

  /// Reads encrypted bytes from [encryptedFileName] inside the [mode] vault directory.
  Future<Uint8List> readEncryptedBytes(
    String encryptedFileName, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final path = await getEncryptedFilePath(encryptedFileName, mode: mode);
    return File(path).readAsBytes();
  }

  /// Deletes [encryptedFileName] from the [mode] vault directory if it exists.
  Future<void> deleteEncryptedFile(
    String encryptedFileName, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final path = await getEncryptedFilePath(encryptedFileName, mode: mode);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Clears temporary copies created by the file picker for [pickedPaths].
  Future<void> clearPickerTempCache(List<String> pickedPaths) async {
    if (pickedPaths.isEmpty) return;

    final appTempPath = await _resolveAppTempPath();
    for (final rawPath in pickedPaths) {
      if (rawPath.isEmpty || !_isTempCachePath(rawPath, appTempPath)) {
        continue;
      }
      try {
        final file = File(rawPath);
        if (await file.exists()) {
          await file.delete();
        }
      } on Object {
        // Ignore cleanup errors for transient picker cache files.
      }
    }

    try {
      await FilePicker.clearTemporaryFiles();
    } on Object {
      // Ignore plugin errors on unsupported platforms or test environments.
    }
  }

  Future<String?> _resolveAppTempPath() async {
    try {
      final tempDir = await getTemporaryDirectory();
      return tempDir.path;
    } on Object {
      return null;
    }
  }

  bool _isTempCachePath(String filePath, String? appTempPath) {
    final normalized = p.normalize(filePath).toLowerCase();
    if (appTempPath != null && p.isWithin(appTempPath, filePath)) {
      return true;
    }
    if (p.isWithin(Directory.systemTemp.path, filePath)) {
      return true;
    }
    final unixStyle = normalized.replaceAll('\\', '/');
    return unixStyle.contains('/file_picker/') ||
        unixStyle.contains('/cache/') ||
        unixStyle.contains('/tmp/');
  }

  Future<String> _resolveVaultPath() async {
    if (_overridePath != null && _overridePath!.isNotEmpty) {
      return _overridePath!;
    }
    if (_resolvedVaultPath != null) {
      return _resolvedVaultPath!;
    }
    if (Platform.isAndroid && await _isWritable(androidDefaultVaultPath)) {
      _resolvedVaultPath = androidDefaultVaultPath;
      return _resolvedVaultPath!;
    }
    final appDocs = await getApplicationDocumentsDirectory();
    _resolvedVaultPath = p.join(appDocs.path, vaultFolderName);
    return _resolvedVaultPath!;
  }

  Future<bool> _isWritable(String dirPath) async {
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File(p.join(dir.path, '.hifi_probe'));
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } on Object {
      return false;
    }
  }
}
