import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/app_dependencies.dart';
import 'package:hifi/app_router.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:provider/provider.dart';

class _MemStorage implements SecureStoragePort {
  final Map<String, String> _data = {};

  @override
  Future<void> delete({required String key}) async => _data.remove(key);

  @override
  Future<String?> read({required String key}) async => _data[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _data[key] = value;
  }
}

class _StubAuth implements AuthRepository {
  @override
  Uint8List? get activeMasterKey => Uint8List(32);

  @override
  bool get isDecoyMode => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutableFolderRepo implements FolderRepository {
  int imageCount = 1;
  int loadCalls = 0;

  @override
  Future<List<VaultFolder>> getAllFolders() async {
    loadCalls++;
    return [
      VaultFolder(
        id: 'sys_image',
        name: 'Ảnh riêng tư',
        type: 'image',
        isSystem: true,
        createdAt: 1,
        itemCount: imageCount,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubMedia implements MediaRepository {
  @override
  Future<List<VaultItem>> getItemsByFolder(String folderId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubNotes implements NoteRepository {
  @override
  Future<List<VaultNote>> getNotesByFolder(String folderId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'VaultFoldersScreen auto-reloads folder counts after popping from FolderDetailScreen',
      (tester) async {
    final folderRepo = _MutableFolderRepo();
    final deps = AppDependencies(
      secureStorage: _MemStorage(),
      authRepository: _StubAuth(),
      folderRepository: folderRepo,
      mediaRepository: _StubMedia(),
      noteRepository: _StubNotes(),
    );
    final router = createAppRouter(initialLocation: AppRoutes.vault);

    await tester.pumpWidget(
      Provider<AppDependencies>.value(
        value: deps,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 mục'), findsOneWidget);

    await tester.tap(find.text('Ảnh riêng tư'));
    await tester.pumpAndSettle();

    // Simulate adding 2 new items while inside FolderDetailScreen.
    folderRepo.imageCount = 3;

    router.pop();
    await tester.pumpAndSettle();

    expect(find.text('3 mục'), findsOneWidget);
    expect(find.textContaining('3 mục được bảo vệ'), findsOneWidget);
    router.dispose();
  });
}
