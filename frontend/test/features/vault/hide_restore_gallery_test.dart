import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/database_service.dart';
import 'package:hifi/data/services/native_media_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/ui/features/gallery_picker/view_models/gallery_picker_view_model.dart';
import 'package:hifi/ui/features/gallery_picker/views/gallery_picker_screen.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

class _InMemoryItemsDatabase implements Database {
  final List<Map<String, Object?>> rows = [];

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    rows.add(Map<String, Object?>.from(values));
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    Iterable<Map<String, Object?>> matches = rows;
    if (where != null && whereArgs != null) {
      if (where == 'folder_id = ?') {
        matches = matches.where((r) => r['folder_id'] == whereArgs[0]);
      } else if (where == 'content_hash = ? AND folder_id = ?') {
        matches = matches.where(
          (r) => r['content_hash'] == whereArgs[0] && r['folder_id'] == whereArgs[1],
        );
      } else if (where.startsWith('id IN (')) {
        final ids = whereArgs.toSet();
        matches = matches.where((r) => ids.contains(r['id']));
      }
    }
    return matches.map((r) => Map<String, Object?>.from(r)).toList();
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    if (where != null && where.startsWith('id IN (') && whereArgs != null) {
      final ids = whereArgs.toSet();
      final before = rows.length;
      rows.removeWhere((r) => ids.contains(r['id']));
      return before - rows.length;
    }
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDatabaseService extends DatabaseService {
  final _InMemoryItemsDatabase _db = _InMemoryItemsDatabase();

  @override
  bool get isOpen => true;

  @override
  Database get database => _db;
}

class _FakeNativeMediaPort implements NativeMediaPort {
  _FakeNativeMediaPort({
    required this.tempSourcePath,
    this.deleteStatus = OriginalDeleteStatus.deleted,
  })  : permissionGranted = true,
        failRestore = false;

  final String tempSourcePath;
  final bool permissionGranted;
  final OriginalDeleteStatus deleteStatus;
  final bool failRestore;

  final List<List<String>> deletedUriBatches = [];
  final List<String> restoredNames = [];

  @override
  Future<bool> requestMediaPermission(String type) async => permissionGranted;

  @override
  Future<List<GalleryAlbum>> listGalleryAlbums(String type) async => const [
        GalleryAlbum(id: 'cam', name: 'Camera', count: 1),
      ];

  @override
  Future<List<GalleryMediaEntry>> listGalleryMedia({
    required String type,
    String? albumId,
    int limit = 60,
    int offset = 0,
  }) async =>
      const [
        GalleryMediaEntry(
          uri: 'content://media/external/images/media/42',
          displayName: 'photo.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 12,
          relativePath: 'DCIM/Camera/',
          albumName: 'Camera',
          dateTaken: 1700000000000,
        ),
      ];

  @override
  Future<Uint8List?> loadGalleryThumbnail(String uri, {int size = 256}) async =>
      null;

  @override
  Future<String> copyUriToTemp(String uri, {String? fileName}) async {
    final copyPath = '$tempSourcePath.copy';
    await File(tempSourcePath).copy(copyPath);
    return copyPath;
  }

  @override
  Future<List<SafDocumentEntry>> pickDocumentsWithSaf({
    bool allowMultiple = true,
  }) async =>
      const [];

  @override
  Future<OriginalDeleteStatus> deleteOriginalByUris(
    List<String> uris, {
    bool isDocument = false,
  }) async {
    deletedUriBatches.add(uris);
    return deleteStatus;
  }

  @override
  Future<String> restoreMediaToGallery({
    required String tempPlainPath,
    required String displayName,
    required String mimeType,
    required String type,
    String? relativePath,
    String? albumTitle,
    int? originalCreatedAt,
  }) async {
    if (failRestore) {
      throw StateError('Simulated restore failure');
    }
    restoredNames.add('${relativePath ?? ''}$displayName');
    return '${relativePath ?? 'Pictures/Restored/'}$displayName';
  }

  @override
  Future<int> renderPdfPageCount(String path) async => 0;

  @override
  Future<Uint8List?> renderPdfPage(
    String path, {
    required int pageIndex,
    int targetWidth = 1080,
  }) async =>
      null;

  @override
  Future<List<SafDocumentEntry>> consumePendingSharedFiles() async => const [];
}

void main() {
  test('VaultItem preserves v1 nulls and round-trips v2/v4 metadata', () {
    final v1 = VaultItem.fromMap(const {
      'id': 'item-1',
      'folder_id': 'sys_image',
      'type': 'image',
      'original_name': 'old.jpg',
      'encrypted_file_name': 'item-1.enc',
      'size_bytes': 123,
      'mime_type': 'image/jpeg',
      'duration_ms': null,
      'created_at': 1000,
    });
    expect(v1.sourceUri, isNull);
    expect(v1.sourceRelativePath, isNull);
    expect(v1.sourceAlbum, isNull);
    expect(v1.originalCreatedAt, isNull);
    expect(v1.cipherMode, isNull);
    expect(v1.contentHash, isNull);

    final v2 = v1.copyWith(
      sourceUri: 'content://media/1',
      sourceRelativePath: 'DCIM/Camera/',
      sourceAlbum: 'Camera',
      originalCreatedAt: 999,
      cipherMode: 'gcm',
      contentHash: 'abc123',
    );
    final roundTrip = VaultItem.fromMap(v2.toMap());
    expect(roundTrip, equals(v2));
  });

  test('MediaRepository hideGalleryEntries & unhideItems atomic flow', () async {
    final tempDir = await Directory.systemTemp.createTemp('hifi_hide_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final sampleFile = File(p.join(tempDir.path, 'sample.jpg'));
    await sampleFile.writeAsBytes(Uint8List.fromList(List.generate(64, (i) => i)));

    final dbService = _FakeDatabaseService();
    final storage = StorageService(vaultPathOverride: p.join(tempDir.path, 'vault'));
    final crypto = CryptoService();
    final masterKey = Uint8List.fromList(List.generate(32, (i) => i + 1));
    final fakeNative = _FakeNativeMediaPort(tempSourcePath: sampleFile.path);
    final repo = MediaRepository(
      databaseService: dbService,
      cryptoService: crypto,
      storageService: storage,
      thumbnailService: null,
      nativeMediaService: fakeNative,
    );

    final hideResult = await repo.hideGalleryEntries(
      entries: const [
        GalleryMediaEntry(
          uri: 'content://media/external/images/media/42',
          displayName: 'sample.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 64,
          relativePath: 'DCIM/Camera/',
          albumName: 'Camera',
          dateTaken: 1700000000000,
        ),
      ],
      folderId: 'sys_image',
      type: VaultItemType.image,
      masterKey: masterKey,
    );

    expect(hideResult.importedCount, 1);
    expect(hideResult.deleteStatus, OriginalDeleteStatus.deleted);
    expect(fakeNative.deletedUriBatches.single, ['content://media/external/images/media/42']);

    final stored = await repo.getItemsByFolder('sys_image');
    expect(stored, hasLength(1));
    expect(stored.first.sourceRelativePath, 'DCIM/Camera/');
    expect(stored.first.sourceAlbum, 'Camera');
    expect(stored.first.contentHash, isNotNull);

    final customOutDir = Directory(p.join(tempDir.path, 'restored'));
    await customOutDir.create();
    final unhideResult = await repo.unhideItems(
      items: stored,
      masterKey: masterKey,
      customDir: customOutDir.path,
    );
    expect(unhideResult.restoredCount, 1);
    expect(File(p.join(customOutDir.path, 'sample.jpg')).existsSync(), isTrue);
    expect(await repo.getItemsByFolder('sys_image'), isEmpty);
  });

  test('MediaRepository keeps vault item when OS delete is cancelled', () async {
    final tempDir = await Directory.systemTemp.createTemp('hifi_cancel_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final sampleFile = File(p.join(tempDir.path, 'sample.jpg'));
    await sampleFile.writeAsBytes(Uint8List.fromList([1, 2, 3, 4]));

    final dbService = _FakeDatabaseService();
    final storage = StorageService(vaultPathOverride: p.join(tempDir.path, 'vault'));
    final fakeNative = _FakeNativeMediaPort(
      tempSourcePath: sampleFile.path,
      deleteStatus: OriginalDeleteStatus.userCancelled,
    );
    final repo = MediaRepository(
      databaseService: dbService,
      cryptoService: CryptoService(),
      storageService: storage,
      thumbnailService: null,
      nativeMediaService: fakeNative,
    );

    final hideResult = await repo.hideGalleryEntries(
      entries: const [
        GalleryMediaEntry(
          uri: 'content://media/external/images/media/99',
          displayName: 'sample.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 4,
        ),
      ],
      folderId: 'sys_image',
      type: VaultItemType.image,
      masterKey: Uint8List.fromList(List.filled(32, 7)),
    );

    expect(hideResult.importedCount, 1);
    expect(hideResult.deleteStatus, OriginalDeleteStatus.userCancelled);
    expect(await repo.getItemsByFolder('sys_image'), hasLength(1));
  });

  testWidgets('GalleryPickerScreen toggles selection and deleteOriginals switch',
      (tester) async {
    final fakeNative = _FakeNativeMediaPort(tempSourcePath: 'unused');
    final vm = GalleryPickerViewModel(
      nativeMediaService: fakeNative,
      mediaType: VaultItemType.image,
    );
    await vm.initialize();

    await tester.pumpWidget(
      MaterialApp(home: GalleryPickerScreen(viewModel: vm)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Camera (1)'), findsOneWidget);
    expect(vm.deleteOriginals, isTrue);

    await tester.tap(find.text('Xóa bản gốc sau khi ẩn'));
    await tester.pumpAndSettle();
    expect(vm.deleteOriginals, isFalse);

    await tester.tap(find.byIcon(Icons.radio_button_unchecked).first);
    await tester.pumpAndSettle();
    expect(vm.selectedCount, 1);
    expect(find.text('Ẩn 1 mục vào két'), findsOneWidget);
  });
}
