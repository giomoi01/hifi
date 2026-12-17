import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../domain/models/vault_folder.dart';
import '../../domain/models/vault_item.dart';
import '../../domain/models/vault_note.dart';
import '../repositories/folder_repository.dart';
import '../repositories/media_repository.dart';
import '../repositories/note_repository.dart';
import 'crypto_service.dart';
import 'storage_service.dart';

/// Summary of entities restored from a `.hifi` backup archive.
class RestoreSummary {
  final int foldersRestored;
  final int itemsRestored;
  final int notesRestored;

  const RestoreSummary({
    required this.foldersRestored,
    required this.itemsRestored,
    required this.notesRestored,
  });
}

/// Exports and restores encrypted `.hifi` vault backup archives.
///
/// File layout: `[4-byte 'HIFI' | 16-byte salt | AES-256-GCM encrypted zip]`.
class BackupService {
  static const List<int> magicHeader = [0x48, 0x49, 0x46, 0x49]; // 'HIFI'
  static const int saltLength = 16;
  static final RegExp _safeIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
  static const String _manifestFileName = 'manifest.json';
  static const String _invalidBackupMessage =
      'Mật khẩu sao lưu không đúng hoặc tệp bị hỏng';

  final CryptoService _cryptoService;
  final StorageService _storageService;

  BackupService({
    required this._cryptoService,
    required this._storageService,
  });

  /// Exports vault metadata and decrypted item payloads into an encrypted `.hifi` file.
  Future<String> exportBackup({
    required String destDirPath,
    required String password,
    required List<VaultFolder> folders,
    required List<VaultItem> items,
    required List<VaultNote> notes,
    required Uint8List masterKey,
  }) async {
    if (password.isEmpty) {
      throw ArgumentError('Backup password cannot be empty.');
    }

    final archive = await _buildArchive(
      folders: folders,
      items: items,
      notes: notes,
      masterKey: masterKey,
    );
    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final salt = _cryptoService.generateSalt(saltLength);
    final backupKey = await _cryptoService.deriveKey(password, salt);
    final encryptedZipBytes =
        await _cryptoService.encryptBytes(zipBytes, backupKey);

    final destDir = Directory(destDirPath);
    if (!await destDir.exists()) {
      await destDir.create(recursive: true);
    }
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final outPath = p.join(destDirPath, 'hifi_backup_$timestamp.hifi');
    await File(outPath).writeAsBytes(
      _packBackupPayload(salt, encryptedZipBytes),
      flush: true,
    );
    return outPath;
  }

  /// Restores folders, notes, and media items from a `.hifi` backup file.
  Future<RestoreSummary> restoreBackup({
    required String sourceFilePath,
    required String password,
    required Uint8List targetMasterKey,
    required FolderRepository folderRepository,
    required MediaRepository mediaRepository,
    required NoteRepository noteRepository,
  }) async {
    final rawBytes = await File(sourceFilePath).readAsBytes();
    final zipBytes = await _decryptBackupPayload(rawBytes, password);
    final archive = _decodeZipArchive(zipBytes);
    final manifest = _parseManifest(archive);

    final folderResult = await _restoreFolders(
      manifest['folders'],
      folderRepository,
    );
    final notesRestored = await _restoreNotes(
      manifest['notes'],
      folderResult.folderIdMap,
      noteRepository,
    );
    final itemsRestored = await _restoreItems(
      manifest['items'],
      archive,
      folderResult.folderIdMap,
      targetMasterKey,
      mediaRepository,
    );

    return RestoreSummary(
      foldersRestored: folderResult.restored,
      itemsRestored: itemsRestored,
      notesRestored: notesRestored,
    );
  }

  Future<Archive> _buildArchive({
    required List<VaultFolder> folders,
    required List<VaultItem> items,
    required List<VaultNote> notes,
    required Uint8List masterKey,
  }) async {
    final archive = Archive();
    final manifest = <String, dynamic>{
      'version': 1,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'folders': folders.map((f) => f.toMap()).toList(),
      'items': items.map((i) => i.toMap()).toList(),
      'notes': notes.map((n) => n.toMap()).toList(),
    };
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    archive.addFile(
      ArchiveFile(_manifestFileName, manifestBytes.length, manifestBytes),
    );

    for (final item in items) {
      final plainBytes = await _readPlainItemBytes(item, masterKey);
      archive.addFile(
        ArchiveFile('items/${item.id}', plainBytes.length, plainBytes),
      );
    }
    return archive;
  }

  Future<Uint8List> _readPlainItemBytes(
    VaultItem item,
    Uint8List masterKey,
  ) async {
    if (item.type == VaultItemType.video) {
      final encPath =
          await _storageService.getEncryptedFilePath(item.encryptedFileName);
      final tempFile = File(
        p.join(
          Directory.systemTemp.path,
          'hifi_exp_${item.id}_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      try {
        await _cryptoService.decryptFile(encPath, tempFile.path, masterKey);
        return await tempFile.readAsBytes();
      } finally {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      }
    }

    final encrypted =
        await _storageService.readEncryptedBytes(item.encryptedFileName);
    return _cryptoService.decryptBytes(encrypted, masterKey);
  }

  Uint8List _packBackupPayload(Uint8List salt, Uint8List encryptedZipBytes) {
    final output = Uint8List(
      magicHeader.length + salt.length + encryptedZipBytes.length,
    );
    output.setAll(0, magicHeader);
    output.setAll(magicHeader.length, salt);
    output.setAll(magicHeader.length + salt.length, encryptedZipBytes);
    return output;
  }

  Future<Uint8List> _decryptBackupPayload(
    Uint8List rawBytes,
    String password,
  ) async {
    const minLength = 4 +
        saltLength +
        CryptoService.gcmNonceLength +
        CryptoService.gcmMacLength;
    if (rawBytes.length < minLength || !_hasValidMagic(rawBytes)) {
      throw const FormatException(_invalidBackupMessage);
    }

    final salt = Uint8List.sublistView(rawBytes, 4, 4 + saltLength);
    final encryptedZip = Uint8List.sublistView(rawBytes, 4 + saltLength);
    final backupKey = await _cryptoService.deriveKey(password, salt);
    try {
      return await _cryptoService.decryptBytes(encryptedZip, backupKey);
    } catch (_) {
      throw const FormatException(_invalidBackupMessage);
    }
  }

  bool _hasValidMagic(Uint8List bytes) {
    for (var i = 0; i < magicHeader.length; i++) {
      if (bytes[i] != magicHeader[i]) return false;
    }
    return true;
  }

  Archive _decodeZipArchive(Uint8List zipBytes) {
    try {
      return ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw const FormatException(_invalidBackupMessage);
    }
  }

  Map<String, dynamic> _parseManifest(Archive archive) {
    final file = archive.findFile(_manifestFileName);
    if (file == null) {
      throw const FormatException(_invalidBackupMessage);
    }
    try {
      final rawJson = utf8.decode(file.content as List<int>);
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(_invalidBackupMessage);
      }
      return decoded;
    } catch (_) {
      throw const FormatException(_invalidBackupMessage);
    }
  }

  Future<({int restored, Map<String, String> folderIdMap})> _restoreFolders(
    Object? rawFolders,
    FolderRepository folderRepository,
  ) async {
    final existing = await folderRepository.getAllFolders();
    final existingIds = existing.map((f) => f.id).toSet();
    final existingByName = <String, String>{
      for (final f in existing)
        if (!f.isSystem) f.name.trim().toLowerCase(): f.id,
    };
    final folderIdMap = <String, String>{};
    var restored = 0;

    if (rawFolders is! List) {
      return (restored: 0, folderIdMap: folderIdMap);
    }

    for (final entry in rawFolders) {
      if (entry is! Map) continue;
      final folder = VaultFolder.fromMap(Map<String, dynamic>.from(entry));
      if (folder.isSystem || existingIds.contains(folder.id)) {
        folderIdMap[folder.id] = folder.id;
        continue;
      }
      final normalizedName = folder.name.trim().toLowerCase();
      final existingNameId = existingByName[normalizedName];
      if (existingNameId != null) {
        folderIdMap[folder.id] = existingNameId;
        continue;
      }
      final created = await folderRepository.createCustomFolder(folder.name);
      folderIdMap[folder.id] = created.id;
      existingByName[normalizedName] = created.id;
      restored++;
    }
    return (restored: restored, folderIdMap: folderIdMap);
  }

  Future<int> _restoreNotes(
    Object? rawNotes,
    Map<String, String> folderIdMap,
    NoteRepository noteRepository,
  ) async {
    if (rawNotes is! List) return 0;
    var restored = 0;
    for (final entry in rawNotes) {
      if (entry is! Map) continue;
      final note = VaultNote.fromMap(Map<String, dynamic>.from(entry));
      if (await noteRepository.getNoteById(note.id) != null) continue;
      final targetFolderId = folderIdMap[note.folderId] ?? note.folderId;
      await noteRepository.saveNote(note.copyWith(folderId: targetFolderId));
      restored++;
    }
    return restored;
  }

  Future<int> _restoreItems(
    Object? rawItems,
    Archive archive,
    Map<String, String> folderIdMap,
    Uint8List targetMasterKey,
    MediaRepository mediaRepository,
  ) async {
    if (rawItems is! List) return 0;
    var restored = 0;
    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final item = VaultItem.fromMap(Map<String, dynamic>.from(entry));
      if (!_safeIdPattern.hasMatch(item.id)) continue;
      if (await mediaRepository.getItemById(item.id) != null) continue;

      final archiveFile = archive.findFile('items/${item.id}');
      if (archiveFile == null) continue;

      await _importRestoredItem(
        item: item,
        plainBytes: archiveFile.content as List<int>,
        targetFolderId: folderIdMap[item.folderId] ?? item.folderId,
        targetMasterKey: targetMasterKey,
        mediaRepository: mediaRepository,
      );
      restored++;
    }
    return restored;
  }

  Future<void> _importRestoredItem({
    required VaultItem item,
    required List<int> plainBytes,
    required String targetFolderId,
    required Uint8List targetMasterKey,
    required MediaRepository mediaRepository,
  }) async {
    final tempFile = File(
      p.join(
        Directory.systemTemp.path,
        'hifi_res_${item.id}_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    try {
      await tempFile.writeAsBytes(plainBytes, flush: true);
      await mediaRepository.restoreFileWithId(
        itemId: item.id,
        sourcePath: tempFile.path,
        folderId: targetFolderId,
        type: item.type,
        masterKey: targetMasterKey,
        createdAt: item.createdAt,
        originalName: item.originalName,
        mimeType: item.mimeType,
        durationMs: item.durationMs,
      );
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }
}
