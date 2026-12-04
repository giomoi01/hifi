import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/domain/models/app_settings.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_view_model.dart';
import 'package:hifi/ui/features/calculator/views/calculator_screen.dart';
import 'package:hifi/ui/features/settings/view_models/settings_view_model.dart';
import 'package:hifi/ui/features/settings/views/settings_screen.dart';
import 'package:hifi/ui/features/vault_folders/view_models/vault_folders_view_model.dart';
import 'package:hifi/ui/features/vault_folders/views/vault_folders_screen.dart';

class _MemStorage implements SecureStoragePort {
  final Map<String, String> _map = {};

  @override
  Future<String?> read({required String key}) async => _map[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _map[key] = value;
  }

  @override
  Future<void> delete({required String key}) async => _map.remove(key);
}

class _FakeAuthRepo implements AuthRepository {
  @override
  bool get isDecoyMode => false;

  @override
  Future<bool> hasDecoyPinSetup() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFolderRepo implements FolderRepository {
  @override
  Future<List<VaultFolder>> getAllFolders() async => const [
        VaultFolder(
          id: 'sys_image',
          name: 'Ảnh',
          type: 'system_image',
          isSystem: true,
          createdAt: 1,
        ),
        VaultFolder(
          id: 'sys_video',
          name: 'Video',
          type: 'system_video',
          isSystem: true,
          createdAt: 2,
        ),
        VaultFolder(
          id: 'sys_doc',
          name: 'Tài liệu',
          type: 'system_document',
          isSystem: true,
          createdAt: 3,
        ),
        VaultFolder(
          id: 'sys_note',
          name: 'Ghi chú bí mật',
          type: 'system_note',
          isSystem: true,
          createdAt: 4,
        ),
        VaultFolder(
          id: 'custom_1',
          name: 'Hồ sơ cá nhân',
          type: 'custom',
          isSystem: false,
          createdAt: 5,
        ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMediaRepo implements MediaRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNoteRepo implements NoteRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSettingsRepo implements SettingsRepository {
  @override
  Future<AppSettings> loadSettings() async => const AppSettings(
        autoLockOnBackground: true,
        intruderSelfieEnabled: true,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBackupService implements BackupService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _capturePng(
  WidgetTester tester, {
  required Widget child,
  required Size logicalSize,
  required double pixelRatio,
  required String outPath,
}) async {
  tester.view.physicalSize = logicalSize * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();

  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: pixelRatio),
  );
  final byteData = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  final file = File(outPath);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(byteData!.buffer.asUint8List());

  expect(image!.width, (logicalSize.width * pixelRatio).round());
  expect(image.height, (logicalSize.height * pixelRatio).round());
  expect(file.lengthSync(), lessThan(8 * 1024 * 1024));
}

void main() {
  const dir = 'assets/store_screenshots/foldable';

  testWidgets('10:16 folded outer screen (1000x1600)', (tester) async {
    final auth = AuthRepository(
      secureStorage: _MemStorage(),
      cryptoService: CryptoService(),
    );
    await tester.runAsync(() => auth.setupPin('999999'));
    final vm = CalculatorViewModel(authRepository: auth);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: CalculatorScreen(viewModel: vm, onUnlocked: () {}),
      ),
    );
    for (final key in ['1', '2', '5', '×', '8', '=']) {
      await tester.tap(find.text(key).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await _capturePng(
      tester,
      child: CalculatorScreen(viewModel: vm, onUnlocked: () {}),
      logicalSize: const Size(500, 800),
      pixelRatio: 2.0,
      outPath: '$dir/01_folded_outer_10x16.png',
    );
  });

  testWidgets('1:1 unfolded vault screen (1920x1920)', (tester) async {
    final vm = VaultFoldersViewModel(
      folderRepository: _FakeFolderRepo(),
      mediaRepository: _FakeMediaRepo(),
      noteRepository: _FakeNoteRepo(),
      authRepository: _FakeAuthRepo(),
    );
    await tester.runAsync(() => vm.loadFolders());

    await _capturePng(
      tester,
      child: VaultFoldersScreen(
        viewModel: vm,
        onFolderTap: (_) {},
        onSettingsTap: () {},
        onLockTap: () {},
      ),
      logicalSize: const Size(960, 960),
      pixelRatio: 2.0,
      outPath: '$dir/02_unfolded_vault_1x1.png',
    );
  });

  testWidgets('4:3 unfolded settings screen (1600x1200)', (tester) async {
    final vm = SettingsViewModel(
      settingsRepository: _FakeSettingsRepo(),
      folderRepository: _FakeFolderRepo(),
      mediaRepository: _FakeMediaRepo(),
      noteRepository: _FakeNoteRepo(),
      authRepository: _FakeAuthRepo(),
      backupService: _FakeBackupService(),
    );
    await tester.runAsync(() => vm.load());

    await _capturePng(
      tester,
      child: SettingsScreen(
        viewModel: vm,
        onChangePinTap: () {},
        onLockTap: () {},
        onSetupDecoyPinTap: () {},
        onIntruderLogsTap: () {},
      ),
      logicalSize: const Size(800, 600),
      pixelRatio: 2.0,
      outPath: '$dir/03_unfolded_settings_4x3.png',
    );
  });
}
