import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/services/native_media_service.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:hifi/ui/core/theme/app_colors.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/folder_detail/view_models/folder_detail_view_model.dart';
import 'package:hifi/ui/features/folder_detail/views/folder_detail_screen.dart';
import 'package:hifi/ui/features/vault_folders/view_models/vault_folders_view_model.dart';
import 'package:hifi/ui/features/vault_folders/views/vault_folders_screen.dart';

class _StubAuthRepository implements AuthRepository {
  @override
  Uint8List? get activeMasterKey => Uint8List(32);

  @override
  String? get databasePassword => 'stub';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubFolderRepository implements FolderRepository {
  _StubFolderRepository({this.foldersOverride});

  final List<VaultFolder>? foldersOverride;
  final List<String> createdNames = [];

  @override
  Future<List<VaultFolder>> getAllFolders() async => [
        ...(foldersOverride ??
            const [
              VaultFolder(
                id: 'sys_image',
                name: 'Ảnh riêng tư',
                type: 'image',
                isSystem: true,
                createdAt: 1,
                itemCount: 2,
              ),
              VaultFolder(
                id: 'sys_doc',
                name: 'Tài liệu mật',
                type: 'document',
                isSystem: true,
                createdAt: 2,
                itemCount: 1,
              ),
            ]),
        for (var i = 0; i < createdNames.length; i++)
          VaultFolder(
            id: 'custom_$i',
            name: createdNames[i],
            type: 'custom',
            isSystem: false,
            createdAt: 3 + i,
            itemCount: 0,
          ),
      ];

  @override
  Future<VaultFolder> createCustomFolder(String name) async {
    createdNames.add(name);
    return VaultFolder(
      id: 'custom_${createdNames.length - 1}',
      name: name,
      type: 'custom',
      isSystem: false,
      createdAt: 3 + createdNames.length,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubMediaRepository implements MediaRepository {
  _StubMediaRepository({this.itemsOverride, this.decryptedBytes});

  final List<VaultItem>? itemsOverride;
  final Uint8List? decryptedBytes;
  final List<String> importedPaths = [];
  final List<String> importedFolderIds = [];

  @override
  Future<List<VaultItem>> getItemsByFolder(String folderId) async =>
      itemsOverride ??
      const [
        VaultItem(
          id: 'item_1',
          folderId: 'sys_image',
          type: VaultItemType.image,
          originalName: 'anh_bi_mat.jpg',
          encryptedFileName: 'item_1.enc',
          sizeBytes: 2048,
          mimeType: 'image/jpeg',
          createdAt: 10,
        ),
      ];

  @override
  String thumbnailFileName(String itemId) => '$itemId.thumb.enc';

  @override
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async =>
      decryptedBytes ?? Uint8List(0);

  @override
  Future<Uint8List?> decryptThumbnailBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    if (item.type == VaultItemType.image || item.type == VaultItemType.video) {
      return decryptedBytes;
    }
    return null;
  }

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
    importedPaths.add(sourcePath);
    importedFolderIds.add(folderId);
    return VaultItem(
      id: 'imported_${importedPaths.length}',
      folderId: folderId,
      type: type,
      originalName: originalName ?? 'imported.jpg',
      encryptedFileName: 'imported_${importedPaths.length}.enc',
      sizeBytes: 1024,
      mimeType: mimeType ?? 'image/jpeg',
      createdAt: 20,
    );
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

class _StubNoteRepository implements NoteRepository {
  final List<VaultNote> savedNotes = [];

  @override
  Future<List<VaultNote>> getNotesByFolder(String folderId) async => const [];

  @override
  Future<void> saveNote(VaultNote note) async {
    savedNotes.add(note);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  _vaultFoldersScreenTests();
  _vaultFoldersDialogRegressionTests();
  _testSystemFolderRoutingOnImportAndNote();
  _folderDetailScreenTests();
  _testFolderDetailThumbnailAndVideoBadge();
  _testFolderDetailNoteFolderFab();
}

void _vaultFoldersScreenTests() {
  testWidgets(
      'VaultFoldersScreen renders Crisp Light Mode, 2-column grid, FAB bottom sheet, and no BottomNavigationBar',
      (tester) async {
    final vm = VaultFoldersViewModel(
      folderRepository: _StubFolderRepository(),
      mediaRepository: _StubMediaRepository(),
      noteRepository: _StubNoteRepository(),
      authRepository: _StubAuthRepository(),
    );
    await tester.runAsync(() => vm.loadFolders());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: VaultFoldersScreen(
          viewModel: vm,
          onFolderTap: (_) {},
          onLockTap: () {},
          onSettingsTap: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.surface);
    expect(scaffold.bottomNavigationBar, null);
    expect(find.byType(BottomNavigationBar), findsNothing);

    expect(find.text('100% Offline'), findsOneWidget);
    expect(find.text('Ảnh riêng tư'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Nhập Ảnh / Video'), findsOneWidget);
    expect(find.text('Nhập Tài liệu'), findsOneWidget);
    expect(find.text('Tạo Ghi chú mới'), findsOneWidget);
    expect(find.text('Tạo Thư mục mới'), findsOneWidget);
  });
}

Future<VaultFoldersViewModel> _pumpVaultFoldersScreen(
  WidgetTester tester, {
  EdgeInsets viewInsets = EdgeInsets.zero,
  _StubFolderRepository? folderRepository,
  _StubMediaRepository? mediaRepository,
  _StubNoteRepository? noteRepository,
  VaultFilesPicker? onPickFiles,
}) async {
  final vm = VaultFoldersViewModel(
    folderRepository: folderRepository ?? _StubFolderRepository(),
    mediaRepository: mediaRepository ?? _StubMediaRepository(),
    noteRepository: noteRepository ?? _StubNoteRepository(),
    authRepository: _StubAuthRepository(),
  );
  await tester.runAsync(() => vm.loadFolders());

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(viewInsets: viewInsets),
        child: child!,
      ),
      home: VaultFoldersScreen(
        viewModel: vm,
        onFolderTap: (_) {},
        onLockTap: () {},
        onSettingsTap: () {},
        onPickFiles: onPickFiles,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return vm;
}

Future<void> _openFabOption(WidgetTester tester, String optionText) async {
  await tester.tap(find.byType(FloatingActionButton));
  await tester.pumpAndSettle();
  await tester.tap(find.text(optionText));
  await tester.pumpAndSettle();
}

void _vaultFoldersDialogRegressionTests() {
  _testCreateNoteSaveWithKeyboard();
  _testCreateNoteCancel();
  _testCreateFolderSubmit();
  _testVaultFoldersImportReminderDialog();
}

void _testCreateNoteSaveWithKeyboard() {
  testWidgets(
      'Create note dialog saves without controller or overflow errors under keyboard insets',
      (tester) async {
    final noteRepo = _StubNoteRepository();
    final vm = await _pumpVaultFoldersScreen(
      tester,
      viewInsets: const EdgeInsets.only(bottom: 280),
      noteRepository: noteRepo,
    );

    await _openFabOption(tester, 'Tạo Ghi chú mới');
    expect(find.text('Tạo ghi chú mới'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Ghi chú mật');
    await tester.enterText(
      find.byType(TextField).at(1),
      'Nội dung kiểm tra hồi quy',
    );
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tạo ghi chú mới'), findsNothing);
    expect(vm.errorMessage, isNull);
    expect(noteRepo.savedNotes.length, 1);
    expect(noteRepo.savedNotes.first.title, 'Ghi chú mật');
  });
}

void _testCreateNoteCancel() {
  testWidgets(
      'Create note dialog closes cleanly on cancel without throwing during animation',
      (tester) async {
    final noteRepo = _StubNoteRepository();
    await _pumpVaultFoldersScreen(tester, noteRepository: noteRepo);

    await _openFabOption(tester, 'Tạo Ghi chú mới');
    expect(find.text('Tạo ghi chú mới'), findsOneWidget);

    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tạo ghi chú mới'), findsNothing);
    expect(noteRepo.savedNotes, isEmpty);
  });
}

void _testCreateFolderSubmit() {
  testWidgets(
      'Create folder dialog submits folder name without controller or route exceptions',
      (tester) async {
    final folderRepo = _StubFolderRepository();
    final vm = await _pumpVaultFoldersScreen(
      tester,
      folderRepository: folderRepo,
    );

    await _openFabOption(tester, 'Tạo Thư mục mới');
    expect(find.text('Tạo thư mục mới'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Tài liệu học tập');
    await tester.tap(find.text('Tạo'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tạo thư mục mới'), findsNothing);
    expect(vm.errorMessage, isNull);
    expect(folderRepo.createdNames, ['Tài liệu học tập']);
  });
}

void _testVaultFoldersImportReminderDialog() {
  testWidgets(
      'VaultFoldersScreen shows original-deletion reminder dialog after importing media',
      (tester) async {
    final mediaRepo = _StubMediaRepository();
    await _pumpVaultFoldersScreen(
      tester,
      mediaRepository: mediaRepo,
      onPickFiles: (_) async => ['/tmp/picked_photo.jpg'],
    );

    await _openFabOption(tester, 'Nhập Ảnh / Video');
    await tester.tap(find.text('Nhập Ảnh'));
    await tester.pumpAndSettle();

    expect(mediaRepo.importedPaths, ['/tmp/picked_photo.jpg']);
    expect(find.text('Đã mã hóa vào két an toàn'), findsOneWidget);
    expect(find.textContaining('Thư viện ảnh'), findsOneWidget);
    expect(find.textContaining('Thùng rác'), findsOneWidget);

    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Đã mã hóa vào két an toàn'), findsNothing);
  });
}

void _folderDetailScreenTests() {
  testWidgets(
      'FolderDetailScreen displays items and shows selection action bar when enabled',
      (tester) async {
    final vm = FolderDetailViewModel(
      folder: const VaultFolder(
        id: 'sys_image',
        name: 'Ảnh riêng tư',
        type: 'image',
        isSystem: true,
        createdAt: 1,
      ),
      folderRepository: _StubFolderRepository(),
      mediaRepository: _StubMediaRepository(),
      noteRepository: _StubNoteRepository(),
      authRepository: _StubAuthRepository(),
    );
    await tester.runAsync(() => vm.loadContent());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: FolderDetailScreen(
          viewModel: vm,
          onItemTap: (_) {},
          onNoteTap: (_) {},
          onLockTap: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('anh_bi_mat.jpg'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('Bỏ ẩn'), findsNothing);
    expect(find.text('Xuất'), findsNothing);

    await tester.tap(find.text('Chọn'));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Bỏ ẩn'), findsOneWidget);
    expect(find.text('Xuất'), findsOneWidget);
    expect(find.text('Di chuyển'), findsOneWidget);
    expect(find.text('Xóa'), findsOneWidget);
  });

  _testFolderDetailImportReminderDialog();
}

void _testFolderDetailImportReminderDialog() {
  testWidgets(
      'FolderDetailScreen shows original-deletion reminder dialog after importing via FAB',
      (tester) async {
    final mediaRepo = _StubMediaRepository();
    final vm = FolderDetailViewModel(
      folder: const VaultFolder(
        id: 'sys_image',
        name: 'Ảnh riêng tư',
        type: 'image',
        isSystem: true,
        createdAt: 1,
      ),
      folderRepository: _StubFolderRepository(),
      mediaRepository: mediaRepo,
      noteRepository: _StubNoteRepository(),
      authRepository: _StubAuthRepository(),
    );
    await tester.runAsync(() => vm.loadContent());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: FolderDetailScreen(
          viewModel: vm,
          onItemTap: (_) {},
          onNoteTap: (_) {},
          onLockTap: () {},
          onPickFiles: (_) async => ['/tmp/detail_photo.jpg'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(mediaRepo.importedPaths, ['/tmp/detail_photo.jpg']);
    expect(find.text('Đã mã hóa vào két an toàn'), findsOneWidget);
    expect(find.textContaining('Thư viện ảnh'), findsOneWidget);
    expect(find.textContaining('Thùng rác'), findsOneWidget);

    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Đã mã hóa vào két an toàn'), findsNothing);
  });
}


List<VaultFolder> _fourSystemFolders() => const [
      VaultFolder(
        id: 'sys_image',
        name: 'Ảnh riêng tư',
        type: 'system_image',
        isSystem: true,
        createdAt: 1,
      ),
      VaultFolder(
        id: 'sys_video',
        name: 'Video riêng tư',
        type: 'system_video',
        isSystem: true,
        createdAt: 2,
      ),
      VaultFolder(
        id: 'sys_doc',
        name: 'Tài liệu mật',
        type: 'system_document',
        isSystem: true,
        createdAt: 3,
      ),
      VaultFolder(
        id: 'sys_note',
        name: 'Ghi chú mật',
        type: 'system_note',
        isSystem: true,
        createdAt: 4,
      ),
    ];

void _testSystemFolderRoutingOnImportAndNote() {
  testWidgets(
      'VaultFoldersScreen routes video import to sys_video and quick note to sys_note',
      (tester) async {
    final mediaRepo = _StubMediaRepository();
    final noteRepo = _StubNoteRepository();
    await _pumpVaultFoldersScreen(
      tester,
      folderRepository: _StubFolderRepository(foldersOverride: _fourSystemFolders()),
      mediaRepository: mediaRepo,
      noteRepository: noteRepo,
      onPickFiles: (_) async => ['/tmp/sample_video.mp4'],
    );

    await _openFabOption(tester, 'Nhập Ảnh / Video');
    await tester.tap(find.text('Nhập Video'));
    await tester.pumpAndSettle();
    expect(mediaRepo.importedFolderIds, ['sys_video']);

    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();

    await _openFabOption(tester, 'Tạo Ghi chú mới');
    await tester.enterText(find.byType(TextField).at(0), 'Ghi chú hệ thống');
    await tester.enterText(find.byType(TextField).at(1), 'Nội dung bí mật');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();

    expect(noteRepo.savedNotes.single.folderId, 'sys_note');
  });
}

final _valid1x1Png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

List<VaultItem> _buildImageAndVideoItems() => const [
      VaultItem(
        id: 'img_1',
        folderId: 'sys_image',
        type: VaultItemType.image,
        originalName: 'anh_that.png',
        encryptedFileName: 'img_1.enc',
        sizeBytes: 67,
        mimeType: 'image/png',
        createdAt: 10,
      ),
      VaultItem(
        id: 'vid_1',
        folderId: 'sys_image',
        type: VaultItemType.video,
        originalName: 'clip.mp4',
        encryptedFileName: 'vid_1.enc',
        sizeBytes: 2048,
        mimeType: 'video/mp4',
        createdAt: 11,
      ),
    ];

void _testFolderDetailThumbnailAndVideoBadge() {
  testWidgets(
      'FolderDetailScreen renders MemoryImage thumbnails for image and video with VIDEO badge',
      (tester) async {
    final vm = FolderDetailViewModel(
      folder: const VaultFolder(
        id: 'sys_image',
        name: 'Ảnh riêng tư',
        type: 'system_image',
        isSystem: true,
        createdAt: 1,
      ),
      folderRepository: _StubFolderRepository(),
      mediaRepository: _StubMediaRepository(
        decryptedBytes: _valid1x1Png,
        itemsOverride: _buildImageAndVideoItems(),
      ),
      noteRepository: _StubNoteRepository(),
      authRepository: _StubAuthRepository(),
    );
    await tester.runAsync(() => vm.loadContent());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: FolderDetailScreen(
          viewModel: vm,
          onItemTap: (_) {},
          onNoteTap: (_) {},
          onLockTap: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final imageWidgets = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(imageWidgets.length, 2);
    for (final imageWidget in imageWidgets) {
      final provider = imageWidget.image;
      final baseProvider =
          provider is ResizeImage ? provider.imageProvider : provider;
      expect(baseProvider, isA<MemoryImage>());
    }
    expect(find.text('VIDEO'), findsOneWidget);
  });
}

void _testFolderDetailNoteFolderFab() {
  testWidgets(
      'FolderDetailScreen in system_note folder shows note_add_outlined FAB and calls onCreateNoteTap',
      (tester) async {
    var createNoteTapped = false;
    final vm = FolderDetailViewModel(
      folder: const VaultFolder(
        id: 'sys_note',
        name: 'Ghi chú mật',
        type: 'system_note',
        isSystem: true,
        createdAt: 4,
      ),
      folderRepository: _StubFolderRepository(),
      mediaRepository: _StubMediaRepository(),
      noteRepository: _StubNoteRepository(),
      authRepository: _StubAuthRepository(),
    );
    await tester.runAsync(() => vm.loadContent());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: FolderDetailScreen(
          viewModel: vm,
          onItemTap: (_) {},
          onNoteTap: (_) {},
          onLockTap: () {},
          onCreateNoteTap: () => createNoteTapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fabFinder = find.byType(FloatingActionButton);
    expect(fabFinder, findsOneWidget);
    expect(
      find.descendant(
        of: fabFinder,
        matching: find.byIcon(Icons.note_add_outlined),
      ),
      findsOneWidget,
    );

    await tester.tap(fabFinder);
    await tester.pump();
    expect(createNoteTapped, isTrue);
  });
}
