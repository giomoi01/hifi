import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:path/path.dart' as p;

class _InMemoryFolderRepository implements FolderRepository {
  final List<VaultFolder> folders = [];
  int _seq = 0;

  @override
  Future<List<VaultFolder>> getAllFolders() async => List.of(folders);

  @override
  Future<VaultFolder> createCustomFolder(String name) async {
    final folder = VaultFolder(
      id: 'custom_${++_seq}',
      name: name,
      type: 'custom',
      isSystem: false,
      createdAt: 1000 + _seq,
    );
    folders.add(folder);
    return folder;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryNoteRepository implements NoteRepository {
  final Map<String, VaultNote> notes = {};

  @override
  Future<VaultNote?> getNoteById(String id) async => notes[id];

  @override
  Future<void> saveNote(VaultNote note) async {
    notes[note.id] = note;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryMediaRepository implements MediaRepository {
  final CryptoService cryptoService;
  final StorageService storageService;
  final Map<String, VaultItem> items = {};
  int _seq = 0;

  _InMemoryMediaRepository({
    required this.cryptoService,
    required this.storageService,
  });

  @override
  Future<VaultItem?> getItemById(String id) async => items[id];

  @override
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
  }) =>
      _storeFile(
        id: 'item_${++_seq}',
        sourcePath: sourcePath,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        createdAt: 2000 + _seq,
        originalName: originalName,
        mimeType: mimeType,
        durationMs: durationMs,
      );

  @override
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
  }) =>
      _storeFile(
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

  Future<VaultItem> _storeFile({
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
    final encName = '$id.enc';
    final plainBytes = await File(sourcePath).readAsBytes();
    final encrypted = await cryptoService.encryptBytes(plainBytes, masterKey);
    await storageService.writeEncryptedBytes(encName, encrypted);

    final item = VaultItem(
      id: id,
      folderId: folderId,
      type: type,
      originalName: originalName ?? p.basename(sourcePath),
      encryptedFileName: encName,
      sizeBytes: plainBytes.length,
      mimeType: mimeType ?? 'image/png',
      durationMs: durationMs,
      createdAt: createdAt,
    );
    items[id] = item;
    return item;
  }

  @override
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    final encrypted =
        await storageService.readEncryptedBytes(item.encryptedFileName);
    return cryptoService.decryptBytes(encrypted, masterKey);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BackupTestHarness {
  final Directory rootDir;
  final Directory vaultDir;
  final Directory backupDir;
  final CryptoService cryptoService;
  final StorageService storageService;
  final BackupService backupService;
  final _InMemoryFolderRepository folderRepo;
  final _InMemoryNoteRepository noteRepo;
  final _InMemoryMediaRepository mediaRepo;

  _BackupTestHarness._({
    required this.rootDir,
    required this.vaultDir,
    required this.backupDir,
    required this.cryptoService,
    required this.storageService,
    required this.backupService,
    required this.folderRepo,
    required this.noteRepo,
    required this.mediaRepo,
  });

  static Future<_BackupTestHarness> create() async {
    final rootDir =
        await Directory.systemTemp.createTemp('hifi_backup_test_');
    final vaultDir = await Directory(p.join(rootDir.path, 'vault')).create();
    final backupDir = await Directory(p.join(rootDir.path, 'backup')).create();
    final crypto = CryptoService();
    final storage = StorageService(vaultPathOverride: vaultDir.path);
    return _BackupTestHarness._(
      rootDir: rootDir,
      vaultDir: vaultDir,
      backupDir: backupDir,
      cryptoService: crypto,
      storageService: storage,
      backupService: BackupService(
        cryptoService: crypto,
        storageService: storage,
      ),
      folderRepo: _InMemoryFolderRepository(),
      noteRepo: _InMemoryNoteRepository(),
      mediaRepo: _InMemoryMediaRepository(
        cryptoService: crypto,
        storageService: storage,
      ),
    );
  }

  Future<void> wipeVault() async {
    folderRepo.folders.clear();
    noteRepo.notes.clear();
    mediaRepo.items.clear();
    if (await vaultDir.exists()) {
      await vaultDir.delete(recursive: true);
    }
    await vaultDir.create(recursive: true);
  }

  Future<void> dispose() async {
    if (await rootDir.exists()) {
      await rootDir.delete(recursive: true);
    }
  }
}

void main() {
  late _BackupTestHarness harness;

  setUp(() async {
    harness = await _BackupTestHarness.create();
  });

  tearDown(() async {
    await harness.dispose();
  });

  _backupExportAndRestoreTests(() => harness);
}

Future<({Uint8List masterKey, Uint8List plainBytes, String hifiPath})>
    _seedAndExport(_BackupTestHarness harness, String password) async {
  final masterKey = Uint8List.fromList(List.generate(32, (i) => i + 7));
  final customFolder = await harness.folderRepo.createCustomFolder('Cá nhân');
  final plainBytes = Uint8List.fromList(
    utf8.encode('HiFi-Secret-Image-Payload-0123456789'),
  );
  final srcFile = File(p.join(harness.rootDir.path, 'secret.png'));
  await srcFile.writeAsBytes(plainBytes, flush: true);

  final item = await harness.mediaRepo.importFile(
    sourcePath: srcFile.path,
    folderId: customFolder.id,
    type: VaultItemType.image,
    masterKey: masterKey,
    originalName: 'secret.png',
  );
  final note = VaultNote(
    id: 'note_1',
    folderId: customFolder.id,
    title: 'Ghi chú mật',
    content: 'Nội dung bí mật',
    updatedAt: 5000,
    createdAt: 4000,
  );
  await harness.noteRepo.saveNote(note);

  final hifiPath = await harness.backupService.exportBackup(
    destDirPath: harness.backupDir.path,
    password: password,
    folders: await harness.folderRepo.getAllFolders(),
    items: [item],
    notes: [note],
    masterKey: masterKey,
  );
  return (masterKey: masterKey, plainBytes: plainBytes, hifiPath: hifiPath);
}

void _backupExportAndRestoreTests(_BackupTestHarness Function() getHarness) {
  group('BackupService (.hifi)', () {
    test('exportBackup throws ArgumentError when password is empty', () async {
      final h = getHarness();
      expect(
        () => h.backupService.exportBackup(
          destDirPath: h.backupDir.path,
          password: '',
          folders: const [],
          items: const [],
          notes: const [],
          masterKey: Uint8List(32),
        ),
        throwsArgumentError,
      );
    });

    test('restoreBackup throws FormatException when password is wrong', () async {
      final h = getHarness();
      final seeded = await _seedAndExport(h, 'CorrectPass#2026');
      await h.wipeVault();
      await expectLater(
        h.backupService.restoreBackup(
          sourceFilePath: seeded.hifiPath,
          password: 'WrongPassword',
          targetMasterKey: seeded.masterKey,
          folderRepository: h.folderRepo,
          mediaRepository: h.mediaRepo,
          noteRepository: h.noteRepo,
        ),
        throwsFormatException,
      );
    });

    test('restoreBackup restores entities and exact plaintext bytes', () async {
      final h = getHarness();
      final seeded = await _seedAndExport(h, 'StrongPass#2026');
      await h.wipeVault();
      final newKey = Uint8List.fromList(List.generate(32, (i) => 255 - i));
      final summary = await h.backupService.restoreBackup(
        sourceFilePath: seeded.hifiPath,
        password: 'StrongPass#2026',
        targetMasterKey: newKey,
        folderRepository: h.folderRepo,
        mediaRepository: h.mediaRepo,
        noteRepository: h.noteRepo,
      );
      expect(summary.foldersRestored, 1);
      expect(summary.notesRestored, 1);
      expect(summary.itemsRestored, 1);
      final restoredItem = h.mediaRepo.items.values.single;
      final decrypted = await h.mediaRepo
          .decryptItemBytes(item: restoredItem, masterKey: newKey);
      expect(decrypted, equals(seeded.plainBytes));

      final secondSummary = await h.backupService.restoreBackup(
        sourceFilePath: seeded.hifiPath,
        password: 'StrongPass#2026',
        targetMasterKey: newKey,
        folderRepository: h.folderRepo,
        mediaRepository: h.mediaRepo,
        noteRepository: h.noteRepo,
      );
      expect(secondSummary.foldersRestored, 0);
      expect(secondSummary.notesRestored, 0);
      expect(secondSummary.itemsRestored, 0);
      expect(h.mediaRepo.items.length, 1);
    });
  });
}
