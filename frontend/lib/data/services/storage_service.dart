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
    final nomedia = File(p.join(dir.path, '.nomedia'));
    if (!await nomedia.exists()) {
      try {
        await nomedia.writeAsString('', flush: true);
      } on Object {
        // Ignore .nomedia write errors on read-only or virtual test paths.
      }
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

  /// Resolves [encryptedFileName] across primary and legacy fallback vault directories.
  Future<String> findExistingEncryptedFilePath(
    String encryptedFileName, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final primaryPath = await getEncryptedFilePath(encryptedFileName, mode: mode);
    if (await File(primaryPath).exists()) return primaryPath;
    if (_overridePath != null && _overridePath!.isNotEmpty) return primaryPath;

    final candidates = <String>[];
    if (Platform.isAndroid) {
      candidates.add(_joinVaultFile(androidDefaultVaultPath, encryptedFileName, mode));
    }
    try {
      final appDocs = await getApplicationDocumentsDirectory();
      candidates.add(
        _joinVaultFile(p.join(appDocs.path, vaultFolderName), encryptedFileName, mode),
      );
    } on Object {
      // Ignore path_provider lookup failures in constrained test environments.
    }
    try {
      final appSupport = await getApplicationSupportDirectory();
      candidates.add(
        _joinVaultFile(p.join(appSupport.path, vaultFolderName), encryptedFileName, mode),
      );
    } on Object {
      // Ignore path_provider lookup failures in constrained test environments.
    }

    for (final candidate in candidates) {
      if (candidate != primaryPath && await File(candidate).exists()) {
        return candidate;
      }
    }
    return primaryPath;
  }

  String _joinVaultFile(
    String basePath,
    String encryptedFileName,
    VaultSessionMode mode,
  ) {
    final dirPath =
        mode == VaultSessionMode.decoy ? p.join(basePath, decoyFolderName) : basePath;
    return p.join(dirPath, encryptedFileName);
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
    final path = await findExistingEncryptedFilePath(encryptedFileName, mode: mode);
    return File(path).readAsBytes();
  }

  /// Deletes [encryptedFileName] from the [mode] vault directory if it exists.
  Future<void> deleteEncryptedFile(
    String encryptedFileName, {
    VaultSessionMode mode = VaultSessionMode.main,
  }) async {
    final path = await findExistingEncryptedFilePath(encryptedFileName, mode: mode);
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

  /// Removes transient plaintext temp files left over from import, unhide, or backup flows.
  Future<void> clearTransientVaultTempFiles() async {
    try {
      final dirs = <String>{Directory.systemTemp.path};
      final tempPath = await _resolveAppTempPath();
      if (tempPath != null && tempPath.isNotEmpty) {
        dirs.add(tempPath);
      }
      for (final dirPath in dirs) {
        final tempDir = Directory(dirPath);
        if (!await tempDir.exists()) continue;
        await for (final entity in tempDir.list()) {
          if (entity is! File) continue;
          final name = p.basename(entity.path);
          if (name.startsWith('vault_import_') ||
              name.startsWith('unhide_') ||
              name.startsWith('hifi_exp_') ||
              name.startsWith('hifi_res_')) {
            try {
              await entity.delete();
            } on Object {
              // Ignore individual temp cleanup failures.
            }
          }
        }
      }
      await FilePicker.clearTemporaryFiles();
    } on Object {
      // Ignore cleanup errors on unsupported platforms or tests.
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
    try {
      final appSupport = await getApplicationSupportDirectory();
      _resolvedVaultPath = p.join(appSupport.path, 'vault_data');
      return _resolvedVaultPath!;
    } on Object {
      final appDocs = await getApplicationDocumentsDirectory();
      _resolvedVaultPath = p.join(appDocs.path, vaultFolderName);
      return _resolvedVaultPath!;
    }
  }
}
