import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/vault_item.dart';
import '../../domain/models/vault_session_mode.dart';
import '../services/auto_lock_guard.dart';
import '../services/crypto_service.dart';
import '../services/database_service.dart';
import '../services/native_media_service.dart';
import '../services/storage_service.dart';
import '../services/video_thumbnail_service.dart';

Uint8List? _encodeImageThumbnail(Uint8List plainBytes, int maxDimension) {
  final decoded = img.decodeImage(plainBytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  final resized =
      (oriented.width > maxDimension || oriented.height > maxDimension)
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? maxDimension : null,
          height: oriented.height > oriented.width ? maxDimension : null,
        )
      : oriented;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
}

/// Summary of hiding items and deleting their original copies.
class HideBatchResult {
  final int importedCount;
  final int skippedDuplicateCount;
  final OriginalDeleteStatus deleteStatus;
  final bool cancelled;

  const HideBatchResult({
    required this.importedCount,
    this.skippedDuplicateCount = 0,
    required this.deleteStatus,
    this.cancelled = false,
  });
}

/// Repository for importing, decrypting, moving, and deleting encrypted media.
class MediaRepository {
  static final RegExp _safeIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
  static const int streamingThresholdBytes = 10 * 1024 * 1024; // 10MB
  static const int _imageThumbMaxDim = 400;
  static const int _maxImageThumbSourceBytes = 40 * 1024 * 1024;

  final DatabaseService _databaseService;
  final CryptoService _cryptoService;
  final StorageService _storageService;
  final VideoThumbnailPort? _thumbnailService;
  final NativeMediaPort? _nativeMediaService;
  final VaultSessionMode Function() _sessionModeProvider;
  final Uuid _uuid;

  MediaRepository({
    required this._databaseService,
    required this._cryptoService,
    required this._storageService,
    this._thumbnailService,
    this._nativeMediaService,
    VaultSessionMode Function()? sessionModeProvider,
    Uuid? uuid,
  })  : _sessionModeProvider =
            sessionModeProvider ?? _defaultSessionMode,
        _uuid = uuid ?? const Uuid();

  static VaultSessionMode _defaultSessionMode() => VaultSessionMode.main;

  VaultSessionMode get _activeMode => _sessionModeProvider();

  /// Decrypts an image or document [item] into memory.
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    if (item.usesCtrStream) {
      final encPath = await _storageService.findExistingEncryptedFilePath(
        item.encryptedFileName,
        mode: _activeMode,
      );
      final tempDir = await getTemporaryDirectory();
      final tempPath = p.join(tempDir.path, 'unhide_mem_${_uuid.v4()}');
      try {
        await _cryptoService.decryptFile(encPath, tempPath, masterKey);
        return await File(tempPath).readAsBytes();
      } finally {
        await _safeDeleteFile(tempPath);
      }
    }
    final encrypted = await _storageService.readEncryptedBytes(
      item.encryptedFileName,
      mode: _activeMode,
    );
    return _cryptoService.decryptBytes(encrypted, masterKey);
  }

  /// Decrypts thumbnail bytes for an image or video [item], or `null` if unavailable.
  Future<Uint8List?> decryptThumbnailBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    if (item.type == VaultItemType.document) return null;
    final thumbName = thumbnailFileName(item.id);
    final thumbPath = await _storageService.findExistingEncryptedFilePath(
      thumbName,
      mode: _activeMode,
    );
    if (await File(thumbPath).exists()) {
      final encrypted = await _storageService.readEncryptedBytes(
        thumbName,
        mode: _activeMode,
      );
      return _cryptoService.decryptBytes(encrypted, masterKey);
    }
    if (item.type == VaultItemType.image &&
        item.sizeBytes <= 20 * 1024 * 1024) {
      return decryptItemBytes(item: item, masterKey: masterKey);
    }
    return null;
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
      await _storageService.deleteEncryptedFile(
        row['encrypted_file_name'] as String,
        mode: _activeMode,
      );
      await _storageService.deleteEncryptedFile(
        thumbnailFileName(row['id'] as String),
        mode: _activeMode,
      );
    }
  }

  /// Decrypts [item] to [destPath] (e.g., when unhiding a file).
  Future<void> exportItemToPath({
    required VaultItem item,
    required String destPath,
    required Uint8List masterKey,
  }) async {
    if (item.usesCtrStream) {
      final encPath = await _storageService.findExistingEncryptedFilePath(
        item.encryptedFileName,
        mode: _activeMode,
      );
      await _cryptoService.decryptFile(encPath, destPath, masterKey);
      return;
    }
    final plainBytes = await decryptItemBytes(item: item, masterKey: masterKey);
    await File(destPath).writeAsBytes(plainBytes, flush: true);
  }

  /// Re-encrypts edited text [plainBytes] for [item] and updates DB metadata.
  Future<VaultItem> updateDocumentTextBytes({
    required VaultItem item,
    required Uint8List plainBytes,
    required Uint8List masterKey,
  }) async {
    final sizeBytes = plainBytes.length;
    final hash = await Isolate.run(() async {
      final digest = await Sha256().hash(plainBytes);
      return digest.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
    });
    final useCtr = sizeBytes > streamingThresholdBytes;
    if (useCtr) {
      final tempDir = await getTemporaryDirectory();
      final tempPath = p.join(tempDir.path, 'unhide_edit_${_uuid.v4()}');
      try {
        await File(tempPath).writeAsBytes(plainBytes, flush: true);
        final destPath = await _storageService.getEncryptedFilePath(
          item.encryptedFileName,
          mode: _activeMode,
        );
        await _cryptoService.encryptFile(tempPath, destPath, masterKey);
      } finally {
        await _safeDeleteFile(tempPath);
      }
    } else {
      final encrypted = await _cryptoService.encryptBytes(plainBytes, masterKey);
      await _storageService.writeEncryptedBytes(
        item.encryptedFileName,
        encrypted,
        mode: _activeMode,
      );
    }
    await _verifyEncryptedFile(item.encryptedFileName, useCtr, sizeBytes);
    final cipherMode = useCtr ? 'ctr' : 'gcm';
    await _databaseService.database.update(
      'items',
      {
        'size_bytes': sizeBytes,
        'content_hash': hash,
        'cipher_mode': cipherMode,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
    return item.copyWith(
      sizeBytes: sizeBytes,
      contentHash: hash,
      cipherMode: cipherMode,
    );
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

  /// Returns `true` if a file with identical SHA-256 [hash] already exists in [folderId].
  Future<bool> hasDuplicateHash(String hash, {String? folderId}) async {
    final rows = await _databaseService.database.query(
      'items',
      columns: ['id'],
      where: folderId != null
          ? 'content_hash = ? AND folder_id = ?'
          : 'content_hash = ?',
      whereArgs: folderId != null ? [hash, folderId] : [hash],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Hides [entries] from the native gallery, verifying encryption before deleting originals.
  Future<HideBatchResult> hideGalleryEntries({
    required List<GalleryMediaEntry> entries,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    bool deleteOriginals = true,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final native = _nativeMediaService;
    if (native == null) {
      throw StateError('NativeMediaPort is not configured.');
    }
    final urisToDelete = <String>[];
    var imported = 0;
    var skippedDuplicates = 0;
    var cancelled = false;

    for (var i = 0; i < entries.length; i++) {
      if (isCancelled?.call() == true) {
        cancelled = true;
        break;
      }
      onProgress?.call(i + 1, entries.length);
      final entry = entries[i];
      final tempPath = await native.copyUriToTemp(
        entry.uri,
        fileName: entry.displayName,
      );
      try {
        final hash = await _computeFileSha256(tempPath);
        if (hash != null && await hasDuplicateHash(hash, folderId: folderId)) {
          skippedDuplicates++;
          continue;
        }
        await importFile(
          sourcePath: tempPath,
          folderId: folderId,
          type: type,
          masterKey: masterKey,
          originalName: entry.displayName,
          mimeType: entry.mimeType,
          durationMs: entry.durationMs,
          sourceUri: entry.uri,
          sourceRelativePath: entry.relativePath,
          sourceAlbum: entry.albumName,
          originalCreatedAt: entry.dateTaken,
          precomputedHash: hash,
        );
        imported++;
        if (entry.uri.isNotEmpty) {
          urisToDelete.add(entry.uri);
        }
      } finally {
        await _safeDeleteFile(tempPath);
      }
    }

    var deleteStatus = OriginalDeleteStatus.deleted;
    if (deleteOriginals && urisToDelete.isNotEmpty) {
      deleteStatus = await AutoLockGuard.runWithoutAutoLock(
        () => native.deleteOriginalByUris(urisToDelete, isDocument: false),
      );
    }
    return HideBatchResult(
      importedCount: imported,
      skippedDuplicateCount: skippedDuplicates,
      deleteStatus: deleteStatus,
      cancelled: cancelled,
    );
  }

  /// Hides [entries] picked via Android SAF, deleting originals if supported and requested.
  Future<HideBatchResult> hideSafDocuments({
    required List<SafDocumentEntry> entries,
    required String folderId,
    required Uint8List masterKey,
    bool deleteOriginals = true,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final urisToDelete = <String>[];
    var imported = 0;
    var skippedDuplicates = 0;
    var cancelled = false;

    for (var i = 0; i < entries.length; i++) {
      if (isCancelled?.call() == true) {
        cancelled = true;
        for (var j = i; j < entries.length; j++) {
          await _safeDeleteFile(entries[j].tempPath);
        }
        break;
      }
      onProgress?.call(i + 1, entries.length);
      final entry = entries[i];
      final inferredType = _inferItemType(entry.mimeType, entry.displayName);
      try {
        final hash = await _computeFileSha256(entry.tempPath);
        if (hash != null && await hasDuplicateHash(hash, folderId: folderId)) {
          skippedDuplicates++;
          continue;
        }
        await importFile(
          sourcePath: entry.tempPath,
          folderId: folderId,
          type: inferredType,
          masterKey: masterKey,
          originalName: entry.displayName,
          mimeType: entry.mimeType,
          sourceUri: entry.uri,
          sourceRelativePath: entry.relativePath,
          precomputedHash: hash,
        );
        imported++;
        if (entry.canDelete && entry.uri.isNotEmpty) {
          urisToDelete.add(entry.uri);
        }
      } finally {
        await _safeDeleteFile(entry.tempPath);
      }
    }

    var deleteStatus = OriginalDeleteStatus.deleted;
    final native = _nativeMediaService;
    if (deleteOriginals && native != null && urisToDelete.isNotEmpty) {
      deleteStatus = await AutoLockGuard.runWithoutAutoLock(
        () => native.deleteOriginalByUris(urisToDelete, isDocument: true),
      );
    } else if (deleteOriginals && urisToDelete.isEmpty && imported > 0) {
      deleteStatus = OriginalDeleteStatus.userCancelled;
    }
    return HideBatchResult(
      importedCount: imported,
      skippedDuplicateCount: skippedDuplicates,
      deleteStatus: deleteStatus,
      cancelled: cancelled,
    );
  }

  /// Imports local [paths] with SHA-256 deduplication and optional cancellation.
  Future<HideBatchResult> importFilesBatch({
    required List<String> paths,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    var imported = 0;
    var skippedDuplicates = 0;
    var cancelled = false;
    for (var i = 0; i < paths.length; i++) {
      if (isCancelled?.call() == true) {
        cancelled = true;
        break;
      }
      onProgress?.call(i + 1, paths.length);
      final path = paths[i];
      final hash = await _computeFileSha256(path);
      if (hash != null && await hasDuplicateHash(hash, folderId: folderId)) {
        skippedDuplicates++;
        continue;
      }
      await importFile(
        sourcePath: path,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        precomputedHash: hash,
      );
      imported++;
    }
    return HideBatchResult(
      importedCount: imported,
      skippedDuplicateCount: skippedDuplicates,
      deleteStatus: OriginalDeleteStatus.userCancelled,
      cancelled: cancelled,
    );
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
    String? sourceUri,
    String? sourceRelativePath,
    String? sourceAlbum,
    int? originalCreatedAt,
    String? precomputedHash,
  }) => _importWithId(
    id: _uuid.v4(),
    sourcePath: sourcePath,
    folderId: folderId,
    type: type,
    masterKey: masterKey,
    createdAt: DateTime.now().millisecondsSinceEpoch,
    originalName: originalName,
    mimeType: mimeType,
    durationMs: durationMs,
    sourceUri: sourceUri,
    sourceRelativePath: sourceRelativePath,
    sourceAlbum: sourceAlbum,
    originalCreatedAt: originalCreatedAt,
    precomputedHash: precomputedHash,
  );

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

  /// Repairs legacy images in [folderId] that were misclassified as [VaultItemType.document].
  ///
  /// Both image and document use AES-256-GCM, so updating DB `type` is safe without re-encrypting.
  Future<void> repairMisclassifiedImagesInFolder(String folderId) async {
    final rows = await _databaseService.database.query(
      'items',
      where: 'folder_id = ? AND type = ?',
      whereArgs: [folderId, VaultItemType.document.name],
    );
    for (final row in rows) {
      final mime = (row['mime_type'] as String?) ?? '';
      final name = (row['original_name'] as String?) ?? '';
      if (_inferItemType(mime, name) == VaultItemType.image) {
        await _databaseService.database.update(
          'items',
          {'type': VaultItemType.image.name},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
  }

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

  /// Returns the encrypted thumbnail file name for [itemId].
  String thumbnailFileName(String itemId) => '$itemId.thumb.enc';

  /// Restores [items] to their original album/folder (or [customDir] if provided) and deletes from vault.
  Future<UnhideBatchResult> unhideItems({
    required List<VaultItem> items,
    required Uint8List masterKey,
    String? customDir,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final destinations = <String>[];
    var restored = 0;
    var cancelled = false;

    for (var i = 0; i < items.length; i++) {
      if (isCancelled?.call() == true) {
        cancelled = true;
        break;
      }
      onProgress?.call(i + 1, items.length);
      final item = items[i];
      if (customDir != null) {
        final destPath = await _resolveUniqueDestPath(
          customDir,
          item.originalName,
        );
        await exportItemToPath(
          item: item,
          destPath: destPath,
          masterKey: masterKey,
        );
        final exported = File(destPath);
        if (!await exported.exists() ||
            await exported.length() != item.sizeBytes) {
          throw FileSystemException(
            'Restored file verification failed.',
            destPath,
          );
        }
        await deleteItems([item.id]);
        destinations.add(destPath);
        restored++;
        continue;
      }

      final native = _nativeMediaService;
      if (native == null) {
        throw StateError(
          'NativeMediaPort is not configured for gallery restore.',
        );
      }
      final tempDir = await getTemporaryDirectory();
      final safeName = item.originalName.replaceAll(
        RegExp(r'[/\\:*?"<>|]'),
        '_',
      );
      final tempPlainPath = p.join(
        tempDir.path,
        'unhide_${_uuid.v4()}_$safeName',
      );
      try {
        await exportItemToPath(
          item: item,
          destPath: tempPlainPath,
          masterKey: masterKey,
        );
        final dest = await AutoLockGuard.runWithoutAutoLock(
          () => native.restoreMediaToGallery(
            tempPlainPath: tempPlainPath,
            displayName: item.originalName,
            mimeType: item.mimeType,
            type: item.type.name,
            relativePath: item.sourceRelativePath,
            albumTitle: item.sourceAlbum,
            originalCreatedAt: item.originalCreatedAt,
          ),
        );
        await deleteItems([item.id]);
        destinations.add(dest);
        restored++;
      } finally {
        await _safeDeleteFile(tempPlainPath);
      }
    }

    return UnhideBatchResult(
      restoredCount: restored,
      destinations: destinations,
      cancelled: cancelled,
    );
  }

  Future<String?> _computeFileSha256(String path) async {
    try {
      final digest = await Isolate.run(() async {
        final sink = Sha256().newHashSink();
        await for (final chunk in File(path).openRead()) {
          sink.add(chunk);
        }
        sink.close();
        return await sink.hash();
      });
      return digest.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
    } on Object {
      return null;
    }
  }

  String _defaultMimeType(VaultItemType type) => switch (type) {
    VaultItemType.image => 'image/jpeg',
    VaultItemType.video => 'video/mp4',
    VaultItemType.document => 'application/octet-stream',
  };

  Future<void> _encryptSourceToVault(
    File sourceFile,
    String encryptedFileName,
    bool useCtrStream,
    Uint8List masterKey,
  ) async {
    if (useCtrStream) {
      final destPath = await _storageService.getEncryptedFilePath(
        encryptedFileName,
        mode: _activeMode,
      );
      await _cryptoService.encryptFile(sourceFile.path, destPath, masterKey);
      return;
    }
    final plainBytes = await sourceFile.readAsBytes();
    final encryptedBytes = await _cryptoService.encryptBytes(
      plainBytes,
      masterKey,
    );
    await _storageService.writeEncryptedBytes(
      encryptedFileName,
      encryptedBytes,
      mode: _activeMode,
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
    String? sourceUri,
    String? sourceRelativePath,
    String? sourceAlbum,
    int? originalCreatedAt,
    String? precomputedHash,
  }) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Source file not found.', sourcePath);
    }

    final encryptedFileName = '$id.enc';
    final sizeBytes = await sourceFile.length();
    final contentHash = precomputedHash ?? await _computeFileSha256(sourcePath);
    final useCtrStream =
        type == VaultItemType.video || sizeBytes > streamingThresholdBytes;
    await _encryptSourceToVault(
      sourceFile,
      encryptedFileName,
      useCtrStream,
      masterKey,
    );
    await _verifyEncryptedFile(encryptedFileName, useCtrStream, sizeBytes);
    if (type == VaultItemType.video) {
      await _saveEncryptedVideoThumbnail(id, sourcePath, masterKey);
    } else if (type == VaultItemType.image) {
      await _saveEncryptedImageThumbnail(id, sourceFile, sizeBytes, masterKey);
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
      sourceUri: sourceUri,
      sourceRelativePath: sourceRelativePath,
      sourceAlbum: sourceAlbum,
      originalCreatedAt: originalCreatedAt,
      cipherMode: useCtrStream ? 'ctr' : 'gcm',
      contentHash: contentHash,
    );
    await _databaseService.database.insert('items', item.toMap());
    return item;
  }

  VaultItemType _inferItemType(String mimeType, String fileName) {
    final mime = mimeType.toLowerCase();
    final ext = p.extension(fileName).toLowerCase();
    if (mime.startsWith('image/') ||
        const {
          '.jpg',
          '.jpeg',
          '.png',
          '.webp',
          '.gif',
          '.heic',
          '.heif',
          '.bmp',
        }.contains(ext)) {
      return VaultItemType.image;
    }
    if (mime.startsWith('video/') ||
        const {
          '.mp4',
          '.mov',
          '.mkv',
          '.avi',
          '.webm',
          '.3gp',
          '.m4v',
        }.contains(ext)) {
      return VaultItemType.video;
    }
    return VaultItemType.document;
  }

  Future<String> _resolveUniqueDestPath(String dir, String fileName) async {
    var candidate = p.join(dir, fileName);
    if (!await File(candidate).exists()) return candidate;
    final baseName = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir, '$baseName ($counter)$ext');
      counter++;
    }
    return candidate;
  }

  Future<void> _safeDeleteFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _saveEncryptedImageThumbnail(
    String itemId,
    File sourceFile,
    int sizeBytes,
    Uint8List masterKey,
  ) async {
    if (sizeBytes > _maxImageThumbSourceBytes) return;
    try {
      final plainBytes = await sourceFile.readAsBytes();
      final thumbBytes = await Isolate.run(
        () => _encodeImageThumbnail(plainBytes, _imageThumbMaxDim),
      );
      if (thumbBytes == null || thumbBytes.isEmpty) return;
      final encryptedThumb = await _cryptoService.encryptBytes(
        thumbBytes,
        masterKey,
      );
      await _storageService.writeEncryptedBytes(
        thumbnailFileName(itemId),
        encryptedThumb,
        mode: _activeMode,
      );
    } on Object {
      // Best-effort thumbnail generation; fallback decodes full image if needed.
    }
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
      final encryptedThumb = await _cryptoService.encryptBytes(
        thumbBytes,
        masterKey,
      );
      await _storageService.writeEncryptedBytes(
        thumbnailFileName(itemId),
        encryptedThumb,
        mode: _activeMode,
      );
    } on Object {
      // Video thumbnail generation is best-effort and must not block import.
    }
  }

  Future<void> _verifyEncryptedFile(
    String encryptedFileName,
    bool useCtrStream,
    int plainSizeBytes,
  ) async {
    final path = await _storageService.getEncryptedFilePath(
      encryptedFileName,
      mode: _activeMode,
    );
    final encFile = File(path);
    if (!await encFile.exists()) {
      throw FileSystemException('Encrypted output file missing.', path);
    }
    final expectedSize = useCtrStream
        ? plainSizeBytes + CryptoService.ctrIvLength
        : plainSizeBytes +
              CryptoService.gcmNonceLength +
              CryptoService.gcmMacLength;
    final actualSize = await encFile.length();
    if (actualSize != expectedSize) {
      await encFile.delete();
      throw FileSystemException(
        'Encrypted output size mismatch ($actualSize != $expectedSize).',
        path,
      );
    }
  }
}

/// Summary of unhiding (restoring) items out of the vault.
class UnhideBatchResult {
  final int restoredCount;
  final List<String> destinations;
  final bool cancelled;

  const UnhideBatchResult({
    required this.restoredCount,
    required this.destinations,
    this.cancelled = false,
  });
}
