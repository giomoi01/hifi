import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/native_media_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:hifi/ui/features/folder_detail/view_models/folder_detail_view_model.dart';
import 'package:hifi/ui/features/vault_folders/view_models/vault_folders_view_model.dart';
import 'package:path/path.dart' as p;

class _FakeAuthRepository implements AuthRepository {
  Uint8List? _key = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  @override
  Uint8List? get activeMasterKey => _key;

  @override
  String? get databasePassword => 'fake-db-password';

  @override
  void lock() {
    _key = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFolderRepository implements FolderRepository {
  final List<VaultFolder> _folders = [
    const VaultFolder(
      id: 'sys_image',
      name: 'Ảnh riêng tư',
      type: 'image',
      isSystem: true,
      createdAt: 1,
    ),
    const VaultFolder(
      id: 'sys_note',
      name: 'Ghi chú mật',
      type: 'system_note',
      isSystem: true,
      createdAt: 2,
    ),
    const VaultFolder(
      id: 'custom_target',
      name: 'Tài liệu phụ',
      type: 'custom',
      isSystem: false,
      createdAt: 3,
    ),
  ];
  int _counter = 0;

  @override
  Future<List<VaultFolder>> getAllFolders() async => List.of(_folders);

  @override
  Future<VaultFolder> createCustomFolder(String name) async {
    _counter++;
    final folder = VaultFolder(
      id: 'custom_$_counter',
      name: name.trim(),
      type: 'custom',
      isSystem: false,
      createdAt: 100 + _counter,
    );
    _folders.add(folder);
    return folder;
  }

  @override
  Future<void> renameFolder(String id, String name) async {}

  @override
  Future<void> deleteCustomFolder(String id) async {
    _folders.removeWhere((f) => f.id == id && !f.isSystem);
  }
}

class _FakeNoteRepository implements NoteRepository {
  final List<VaultNote> savedNotes = [];

  @override
  Future<List<VaultNote>> getNotesByFolder(String folderId) async =>
      savedNotes.where((n) => n.folderId == folderId).toList();

  @override
  Future<VaultNote?> getNoteById(String id) async => null;

  @override
  Future<void> saveNote(VaultNote note) async {
    savedNotes.removeWhere((n) => n.id == note.id);
    savedNotes.add(note);
  }

  @override
  Future<void> deleteNote(String id) async {
    savedNotes.removeWhere((n) => n.id == id);
  }
}

class _CryptoTempMediaRepository implements MediaRepository {
  final CryptoService _crypto;
  final StorageService _storage;
  final List<VaultItem> _items = [];
  final Map<String, Uint8List> videoThumbnails = {};
  int _counter = 0;
  int decryptCalls = 0;
  int thumbnailDecryptCalls = 0;

  _CryptoTempMediaRepository({
    required this._crypto,
    required this._storage,
  });

  @override
  Future<List<VaultItem>> getItemsByFolder(String folderId) async =>
      _items.where((item) => item.folderId == folderId).toList();

  @override
  Future<VaultItem?> getItemById(String id) async => null;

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
  }) async {
    _counter++;
    final id = 'item_$_counter';
    final encryptedName = '$id.enc';
    final plainBytes = await File(sourcePath).readAsBytes();
    final encrypted = await _crypto.encryptBytes(plainBytes, masterKey);
    await _storage.writeEncryptedBytes(encryptedName, encrypted);

    final item = VaultItem(
      id: id,
      folderId: folderId,
      type: type,
      originalName: originalName ?? p.basename(sourcePath),
      encryptedFileName: encryptedName,
      sizeBytes: plainBytes.length,
      mimeType: mimeType ?? 'application/octet-stream',
      createdAt: 1000 + _counter,
    );
    _items.add(item);
    return item;
  }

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
      importFile(
        sourcePath: sourcePath,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        originalName: originalName,
        mimeType: mimeType,
        durationMs: durationMs,
      );

  @override
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    decryptCalls++;
    final encrypted = await _storage.readEncryptedBytes(item.encryptedFileName);
    return _crypto.decryptBytes(encrypted, masterKey);
  }

  @override
  String thumbnailFileName(String itemId) => '$itemId.thumb.enc';

  @override
  Future<Uint8List?> decryptThumbnailBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    thumbnailDecryptCalls++;
    if (item.type == VaultItemType.image) {
      return decryptItemBytes(item: item, masterKey: masterKey);
    }
    if (item.type == VaultItemType.video) {
      return videoThumbnails[item.id];
    }
    return null;
  }

  @override
  Future<void> exportItemToPath({
    required VaultItem item,
    required String destPath,
    required Uint8List masterKey,
  }) async {
    final plainBytes = await decryptItemBytes(item: item, masterKey: masterKey);
    await File(destPath).writeAsBytes(plainBytes, flush: true);
  }

  @override
  Future<void> moveItems({
    required List<String> itemIds,
    required String targetFolderId,
  }) async {
    for (var i = 0; i < _items.length; i++) {
      if (itemIds.contains(_items[i].id)) {
        _items[i] = _items[i].copyWith(folderId: targetFolderId);
      }
    }
  }

  @override
  Future<void> deleteItems(List<String> itemIds) async {
    final toDelete = _items.where((i) => itemIds.contains(i.id)).toList();
    _items.removeWhere((i) => itemIds.contains(i.id));
    for (final item in toDelete) {
      await _storage.deleteEncryptedFile(item.encryptedFileName);
    }
  }

  @override
  Future<HideBatchResult> importFilesBatch({
    required List<String> paths,
    required String folderId,
    required VaultItemType type,
    required Uint8List masterKey,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    var imported = 0;
    var cancelled = false;
    for (var i = 0; i < paths.length; i++) {
      if (isCancelled?.call() == true) {
        cancelled = true;
        break;
      }
      onProgress?.call(i + 1, paths.length);
      await importFile(
        sourcePath: paths[i],
        folderId: folderId,
        type: type,
        masterKey: masterKey,
      );
      imported++;
    }
    return HideBatchResult(
      importedCount: imported,
      deleteStatus: OriginalDeleteStatus.deleted,
      cancelled: cancelled,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  _vaultFoldersViewModelTests();
  _folderDetailViewModelTests();
  _testSystemNoteFolderDetection();
  _thumbnailLoadingTests();
}

void _vaultFoldersViewModelTests() {
  group('VaultFoldersViewModel', () {
    late _FakeFolderRepository folderRepo;
    late _FakeNoteRepository noteRepo;
    late VaultFoldersViewModel vm;

    setUp(() async {
      final tempDir = await Directory.systemTemp.createTemp('hifi_vm_folders_');
      addTearDown(() => tempDir.delete(recursive: true));
      folderRepo = _FakeFolderRepository();
      noteRepo = _FakeNoteRepository();
      vm = VaultFoldersViewModel(
        folderRepository: folderRepo,
        mediaRepository: _CryptoTempMediaRepository(
          crypto: CryptoService(),
          storage: StorageService(vaultPathOverride: tempDir.path),
        ),
        noteRepository: noteRepo,
        authRepository: _FakeAuthRepository(),
      );
    });

    test('loadFolders populates folders list', () async {
      await vm.loadFolders();
      expect(vm.isLoading, isFalse);
      expect(vm.folders.length, 3);
      expect(vm.folders.first.id, 'sys_image');
    });

    test('createFolder adds new custom folder and rejects empty name', () async {
      final invalid = await vm.createFolder('   ');
      expect(invalid, isNull);
      expect(vm.errorMessage, isNotNull);

      final created = await vm.createFolder('Hồ sơ mật');
      expect(created, isNotNull);
      expect(created!.name, 'Hồ sơ mật');
      expect(vm.folders.any((f) => f.name == 'Hồ sơ mật'), isTrue);
    });

    test('createQuickNote saves note to repository', () async {
      final note = await vm.createQuickNote(
        folderId: 'sys_note',
        title: 'Mã PIN phụ',
        content: '987654',
      );
      expect(note, isNotNull);
      expect(noteRepo.savedNotes.length, 1);
      expect(noteRepo.savedNotes.first.content, '987654');
    });
  });
}

void _folderDetailViewModelTests() {
  group('FolderDetailViewModel', () {
    late Directory vaultDir;
    late Directory sourceDir;
    late Directory exportDir;
    late _CryptoTempMediaRepository mediaRepo;
    late FolderDetailViewModel vm;

    setUp(() async {
      final root = await Directory.systemTemp.createTemp('hifi_vm_detail_');
      addTearDown(() => root.delete(recursive: true));
      vaultDir = await Directory(p.join(root.path, 'vault')).create();
      sourceDir = await Directory(p.join(root.path, 'source')).create();
      exportDir = await Directory(p.join(root.path, 'export')).create();

      mediaRepo = _CryptoTempMediaRepository(
        crypto: CryptoService(),
        storage: StorageService(vaultPathOverride: vaultDir.path),
      );
      vm = FolderDetailViewModel(
        folder: const VaultFolder(
          id: 'sys_image',
          name: 'Ảnh riêng tư',
          type: 'image',
          isSystem: true,
          createdAt: 1,
        ),
        folderRepository: _FakeFolderRepository(),
        mediaRepository: mediaRepo,
        noteRepository: _FakeNoteRepository(),
        authRepository: _FakeAuthRepository(),
      );
      await vm.loadContent();
    });

    test('selection mode toggles, selects, selects all, and clears', () async {
      final src = File(p.join(sourceDir.path, 'a.jpg'));
      await src.writeAsBytes([1, 2, 3, 4]);
      await vm.importFiles([src.path], VaultItemType.image);

      expect(vm.isSelectionMode, isFalse);
      vm.toggleSelectionMode();
      expect(vm.isSelectionMode, isTrue);

      vm.toggleSelect(vm.items.first.id);
      expect(vm.selectedIds, contains(vm.items.first.id));

      vm.clearSelection();
      expect(vm.isSelectionMode, isFalse);
      expect(vm.selectedIds, isEmpty);

      vm.selectAll();
      expect(vm.isSelectionMode, isTrue);
      expect(vm.selectedIds.length, 1);
    });

    test('importFiles encrypts bytes to vault and exportSelected restores plaintext',
        () async {
      final plaintext = Uint8List.fromList(List<int>.generate(128, (i) => i));
      final src = File(p.join(sourceDir.path, 'secret.png'));
      await src.writeAsBytes(plaintext);

      final imported = await vm.importFiles([src.path], VaultItemType.image);
      expect(imported, 1);
      expect(vm.items.length, 1);

      final encFile = File(p.join(vaultDir.path, vm.items.first.encryptedFileName));
      expect(await encFile.exists(), isTrue);
      final encryptedBytes = await encFile.readAsBytes();
      expect(encryptedBytes, isNot(equals(plaintext)));

      vm.selectAll();
      final exported = await vm.exportSelected(exportDir.path);
      expect(exported, 1);
      expect(vm.isSelectionMode, isFalse);

      final outFile = File(p.join(exportDir.path, 'secret.png'));
      expect(await outFile.exists(), isTrue);
      expect(await outFile.readAsBytes(), equals(plaintext));
    });

    test('moveSelected and deleteSelected update folder items', () async {
      final src1 = File(p.join(sourceDir.path, 'one.jpg'));
      final src2 = File(p.join(sourceDir.path, 'two.jpg'));
      await src1.writeAsBytes([10, 20, 30]);
      await src2.writeAsBytes([40, 50, 60]);
      await vm.importFiles([src1.path, src2.path], VaultItemType.image);

      final firstId = vm.items.first.id;
      vm.toggleSelect(firstId);
      await vm.moveSelected('custom_target');
      expect(vm.items.length, 1);
      expect((await mediaRepo.getItemsByFolder('custom_target')).length, 1);

      vm.selectAll();
      await vm.deleteSelected();
      expect(vm.items, isEmpty);
      expect(vm.isSelectionMode, isFalse);
    });
  });
}

void _testSystemNoteFolderDetection() {
  test('FolderDetailViewModel.isNoteFolder returns true for system_note', () {
    final vm = FolderDetailViewModel(
      folder: const VaultFolder(
        id: 'sys_note',
        name: 'Ghi chú mật',
        type: 'system_note',
        isSystem: true,
        createdAt: 2,
      ),
      folderRepository: _FakeFolderRepository(),
      mediaRepository: _CryptoTempMediaRepository(
        crypto: CryptoService(),
        storage: StorageService(vaultPathOverride: Directory.systemTemp.path),
      ),
      noteRepository: _FakeNoteRepository(),
      authRepository: _FakeAuthRepository(),
    );

    expect(vm.isNoteFolder, isTrue);
  });
}

Future<({Directory sourceDir, _CryptoTempMediaRepository mediaRepo, FolderDetailViewModel vm})>
    _createThumbnailTestHarness() async {
  final root = await Directory.systemTemp.createTemp('hifi_vm_thumb_');
  addTearDown(() => root.delete(recursive: true));
  final vaultDir = await Directory(p.join(root.path, 'vault')).create();
  final sourceDir = await Directory(p.join(root.path, 'source')).create();
  final mediaRepo = _CryptoTempMediaRepository(
    crypto: CryptoService(),
    storage: StorageService(vaultPathOverride: vaultDir.path),
  );
  final vm = FolderDetailViewModel(
    folder: const VaultFolder(
      id: 'sys_image',
      name: 'Ảnh riêng tư',
      type: 'system_image',
      isSystem: true,
      createdAt: 1,
    ),
    folderRepository: _FakeFolderRepository(),
    mediaRepository: mediaRepo,
    noteRepository: _FakeNoteRepository(),
    authRepository: _FakeAuthRepository(),
  );
  return (sourceDir: sourceDir, mediaRepo: mediaRepo, vm: vm);
}

void _thumbnailLoadingTests() {
  group('FolderDetailViewModel.loadThumbnail', () {
    _testThumbnailCachingForImageAndVideo();
    _testThumbnailMissingVideoAndSkipDocument();
  });
}

void _testThumbnailCachingForImageAndVideo() {
  test('caches decrypted thumbnails for image and video items', () async {
    final harness = await _createThumbnailTestHarness();
    final imgBytes = Uint8List.fromList([11, 22, 33, 44]);
    final vidThumbBytes = Uint8List.fromList([55, 66, 77, 88]);
    final imgFile = File(p.join(harness.sourceDir.path, 'thumb.png'))
      ..writeAsBytesSync(imgBytes);
    final vidFile = File(p.join(harness.sourceDir.path, 'clip.mp4'))
      ..writeAsBytesSync([1, 2, 3]);
    await harness.vm.importFiles([imgFile.path], VaultItemType.image);
    await harness.vm.importFiles([vidFile.path], VaultItemType.video);

    final imageItem =
        harness.vm.items.firstWhere((item) => item.type == VaultItemType.image);
    final videoItem =
        harness.vm.items.firstWhere((item) => item.type == VaultItemType.video);
    harness.mediaRepo.videoThumbnails[videoItem.id] = vidThumbBytes;

    await harness.vm.loadThumbnail(imageItem);
    await harness.vm.loadThumbnail(imageItem);
    expect(harness.vm.thumbnailFor(imageItem.id), equals(imgBytes));
    expect(harness.mediaRepo.thumbnailDecryptCalls, 1);

    await harness.vm.loadThumbnail(videoItem);
    await harness.vm.loadThumbnail(videoItem);
    expect(harness.vm.thumbnailFor(videoItem.id), equals(vidThumbBytes));
    expect(harness.mediaRepo.thumbnailDecryptCalls, 2);
  });
}

void _testThumbnailMissingVideoAndSkipDocument() {
  test('does not retry missing video thumbnail and skips documents', () async {
    final harness = await _createThumbnailTestHarness();
    final legacyVid = File(p.join(harness.sourceDir.path, 'legacy.mp4'))
      ..writeAsBytesSync([4, 5, 6]);
    final docFile = File(p.join(harness.sourceDir.path, 'secret.pdf'))
      ..writeAsBytesSync([7, 8, 9]);
    await harness.vm.importFiles([legacyVid.path], VaultItemType.video);
    await harness.vm.importFiles([docFile.path], VaultItemType.document);

    final videoItem =
        harness.vm.items.firstWhere((item) => item.type == VaultItemType.video);
    final docItem = harness.vm.items
        .firstWhere((item) => item.type == VaultItemType.document);

    await harness.vm.loadThumbnail(videoItem);
    await harness.vm.loadThumbnail(videoItem);
    expect(harness.vm.thumbnailFor(videoItem.id), isNull);
    expect(harness.mediaRepo.thumbnailDecryptCalls, 1);

    await harness.vm.loadThumbnail(docItem);
    expect(harness.vm.thumbnailFor(docItem.id), isNull);
    expect(harness.mediaRepo.thumbnailDecryptCalls, 1);
  });
}
