import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/models/vault_item.dart';
import '../services/crypto_service.dart';
import '../services/database_service.dart';
import '../services/storage_service.dart';
import '../services/video_thumbnail_service.dart';

/// Repository for importing, decrypting, moving, and deleting encrypted media.
class MediaRepository {
  static final RegExp _safeIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');

  final DatabaseService _databaseService;
  final CryptoService _cryptoService;
  final StorageService _storageService;
  final VideoThumbnailPort? _thumbnailService;
  final Uuid _uuid;

  MediaRepository({
    required this._databaseService,
    required this._cryptoService,
    required this._storageService,
    this._thumbnailService,
    Uuid? uuid,
  })  : _uuid = uuid ?? const Uuid();

  /// Returns the encrypted thumbnail file name for [itemId].
  String thumbnailFileName(String itemId) => '$itemId.thumb.enc';

  /// Returns all encrypted media items belonging to [folderId].
  Future<List<VaultItem>> getItemsByFolder(String folderId) async {
    final rows = await _databaseService.database.query(
      'items',
      where: 'folder_id = ?',
      whereArgs: [folderId],
      orderBy: 'created_at DESC',
    );
    return rows.map(VaultItem.fromMap).toList();
  }

  /// Returns a single [VaultItem] by [id], or `null` if not found.
  Future<VaultItem?> getItemById(String id) async {
    final rows = await _databaseService.database.query(
      'items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return VaultItem.fromMap(rows.first);
  }

  /// Encrypts [sourcePath] with [masterKey], writes to vault storage, and saves metadata.
  Future<VaultItem> importFile({
    required String sourcePath,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    String? originalName,
    String? mimeType,
    int? durationMs,
  }) =>
      _importWithId(
        id: _uuid.v4(),
        sourcePath: sourcePath,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        originalName: originalName,
        mimeType: mimeType,
        durationMs: durationMs,
      );

  /// Restores [sourcePath] into the vault preserving an explicit [itemId] and [createdAt].
  Future<VaultItem> restoreFileWithId({
    required String itemId,
    required String sourcePath,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    required int createdAt,
    String? originalName,
    String? mimeType,
    int? durationMs,
  }) {
    if (!_safeIdPattern.hasMatch(itemId)) {
      throw ArgumentError.value(itemId, 'itemId', 'Invalid vault item ID.');
    }
    return _importWithId(
      id: itemId,
      sourcePath: sourcePath,
      folderId: folderId,
      type: type,
      masterKey: masterKey,
      createdAt: createdAt,
      originalName: originalName,
      mimeType: mimeType,
      durationMs: durationMs,
    );
  }

  Future<VaultItem> _importWithId({
    required String id,
    required String sourcePath,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    required int createdAt,
    String? originalName,
    String? mimeType,
    int? durationMs,
  }) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Source file not found.', sourcePath);
    }

    final encryptedFileName = '$id.enc';
    final sizeBytes = await sourceFile.length();
    await _encryptSourceToVault(sourceFile, encryptedFileName, type, masterKey);
    if (type == VaultItemType.video) {
      await _saveEncryptedVideoThumbnail(id, sourcePath, masterKey);
    }

    final item = VaultItem(
      id: id,
      folderId: folderId,
      type: type,
      originalName: originalName ?? p.basename(sourcePath),
      encryptedFileName: encryptedFileName,
      sizeBytes: sizeBytes,
      mimeType: mimeType ?? _defaultMimeType(type),
      durationMs: durationMs,
      createdAt: createdAt,
    );
    await _databaseService.database.insert('items', item.toMap());
    return item;
  }

  /// Decrypts [item] to [destPath] (e.g., when unhiding a file).
  Future<void> exportItemToPath({
    required VaultItem item,
    required String destPath,
    required Uint8List masterKey,
  }) async {
    if (item.type == VaultItemType.video) {
      final encPath =
          await _storageService.getEncryptedFilePath(item.encryptedFileName);
      await _cryptoService.decryptFile(encPath, destPath, masterKey);
      return;
    }
    final plainBytes = await decryptItemBytes(item: item, masterKey: masterKey);
    await File(destPath).writeAsBytes(plainBytes, flush: true);
  }

  /// Decrypts an image or document [item] into memory.
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    final encrypted =
        await _storageService.readEncryptedBytes(item.encryptedFileName);
    return _cryptoService.decryptBytes(encrypted, masterKey);
  }

  /// Decrypts thumbnail bytes for an image or video [item], or `null` if unavailable.
  Future<Uint8List?> decryptThumbnailBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    if (item.type == VaultItemType.image) {
      return decryptItemBytes(item: item, masterKey: masterKey);
    }
    if (item.type != VaultItemType.video) return null;
    final thumbName = thumbnailFileName(item.id);
    final thumbPath = await _storageService.getEncryptedFilePath(thumbName);
    if (!await File(thumbPath).exists()) return null;
    final encrypted = await _storageService.readEncryptedBytes(thumbName);
    return _cryptoService.decryptBytes(encrypted, masterKey);
  }

  /// Moves [itemIds] to [targetFolderId].
  Future<void> moveItems({
    required List<String> itemIds,
    required String targetFolderId,
  }) async {
    if (itemIds.isEmpty) return;
    await _databaseService.database.transaction((txn) async {
      for (final id in itemIds) {
        await txn.update(
          'items',
          {'folder_id': targetFolderId},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  /// Deletes database records and encrypted vault files for [itemIds].
  Future<void> deleteItems(List<String> itemIds) async {
    if (itemIds.isEmpty) return;
    final placeholders = List.filled(itemIds.length, '?').join(',');
    final rows = await _databaseService.database.query(
      'items',
      columns: ['id', 'encrypted_file_name'],
      where: 'id IN ($placeholders)',
      whereArgs: itemIds,
    );
    await _databaseService.database.delete(
      'items',
      where: 'id IN ($placeholders)',
      whereArgs: itemIds,
    );
    for (final row in rows) {
      await _storageService
          .deleteEncryptedFile(row['encrypted_file_name'] as String);
      await _storageService
          .deleteEncryptedFile(thumbnailFileName(row['id'] as String));
    }
  }

  Future<void> _encryptSourceToVault(
    File sourceFile,
    String encryptedFileName,
    VaultItemType type,
    Uint8List masterKey,
  ) async {
    if (type == VaultItemType.video) {
      final destPath =
          await _storageService.getEncryptedFilePath(encryptedFileName);
      await _cryptoService.encryptFile(sourceFile.path, destPath, masterKey);
      return;
    }
    final plainBytes = await sourceFile.readAsBytes();
    final encryptedBytes =
        await _cryptoService.encryptBytes(plainBytes, masterKey);
    await _storageService.writeEncryptedBytes(encryptedFileName, encryptedBytes);
  }

  Future<void> _saveEncryptedVideoThumbnail(
    String itemId,
    String sourcePath,
    Uint8List masterKey,
  ) async {
    final service = _thumbnailService;
    if (service == null) return;
    try {
      final thumbBytes = await service.extractThumbnail(sourcePath);
      if (thumbBytes == null || thumbBytes.isEmpty) return;
      final encryptedThumb =
          await _cryptoService.encryptBytes(thumbBytes, masterKey);
      await _storageService.writeEncryptedBytes(
        thumbnailFileName(itemId),
        encryptedThumb,
      );
    } on Object {
      // Video thumbnail generation is best-effort and must not block import.
    }
  }

  String _defaultMimeType(VaultItemType type) => switch (type) {
        VaultItemType.image => 'image/jpeg',
        VaultItemType.video => 'video/mp4',
        VaultItemType.document => 'application/octet-stream',
      };
}
