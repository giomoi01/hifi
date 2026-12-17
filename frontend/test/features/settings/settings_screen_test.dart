import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/app.dart';
import 'package:hifi/app_dependencies.dart';
import 'package:hifi/app_router.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/auto_lock_guard.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/domain/models/app_settings.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/settings/view_models/settings_view_model.dart';
import 'package:hifi/ui/features/settings/views/settings_screen.dart';

class _InMemorySecureStorage implements SecureStoragePort {
  final Map<String, String> _store = {};

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }
}

class _StubFolderRepo implements FolderRepository {
  @override
  Future<List<VaultFolder>> getAllFolders() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubMediaRepo implements MediaRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubNoteRepo implements NoteRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubAuthRepo implements AuthRepository {
  _StubAuthRepo({
    this.decoyMode = false,
    this.decoyPinConfigured = false,
  });

  final bool decoyMode;
  final bool decoyPinConfigured;

  @override
  bool get isDecoyMode => decoyMode;

  @override
  Future<bool> hasDecoyPinSetup() async => decoyPinConfigured;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubBackupService implements BackupService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SettingsViewModel _createViewModel({
  bool isDecoyMode = false,
  bool hasDecoyPin = false,
}) {
  return SettingsViewModel(
    settingsRepository: SettingsRepository(
      secureStorage: _InMemorySecureStorage(),
    ),
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    authRepository: _StubAuthRepo(
      decoyMode: isDecoyMode,
      decoyPinConfigured: hasDecoyPin,
    ),
    backupService: _StubBackupService(),
  );
}

Finder _switchForTitle(String title) {
  final row = find.ancestor(
    of: find.text(title),
    matching: find.byType(Row),
  );
  return find.descendant(of: row, matching: find.byType(Switch));
}

Future<void> _pumpSettingsScreen(
  WidgetTester tester, {
  required SettingsViewModel viewModel,
  VoidCallback? onChangePinTap,
  VoidCallback? onLockTap,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: SettingsScreen(
        viewModel: viewModel,
        onChangePinTap: onChangePinTap ?? () {},
        onLockTap: onLockTap ?? () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  _renderAndFooterTests();
  _switchAndActionTests();
  _decoyModeVisibilityTests();
  _backgroundAutoLockTests();
}

void _renderAndFooterTests() {
  testWidgets('SettingsScreen renders title and offline footer',
      (tester) async {
    final vm = _createViewModel();
    await tester.runAsync(() => vm.load());
    await _pumpSettingsScreen(tester, viewModel: vm);

    expect(find.text('Cài đặt & Bảo mật'), findsOneWidget);

    final footer = find.text('Dữ liệu cục bộ AES-256 • com.vn.hifi');
    await tester.scrollUntilVisible(footer, 200);
    expect(footer, findsOneWidget);
  });
}

void _switchAndActionTests() {
  testWidgets(
      'SettingsScreen toggles security switches and triggers PIN/lock callbacks',
      (tester) async {
    final vm = _createViewModel();
    await tester.runAsync(() => vm.load());

    var changePinTapped = false;
    var lockTapped = false;
    await _pumpSettingsScreen(
      tester,
      viewModel: vm,
      onChangePinTap: () => changePinTapped = true,
      onLockTap: () => lockTapped = true,
    );

    final autoLockSwitch = _switchForTitle('Tự khóa khi thoát app');
    final darkViewerSwitch = _switchForTitle('Mặc định nền tối khi xem ảnh');
    expect(tester.widget<Switch>(autoLockSwitch).value, isTrue);
    expect(tester.widget<Switch>(darkViewerSwitch).value, isFalse);

    await tester.tap(autoLockSwitch);
    await tester.pumpAndSettle();
    expect(vm.settings.autoLockOnBackground, isFalse);

    await tester.tap(darkViewerSwitch);
    await tester.pumpAndSettle();
    expect(vm.settings.darkMediaViewer, isTrue);

    await tester.tap(find.text('Đổi mã PIN bí mật'));
    await tester.pump();
    expect(changePinTapped, isTrue);

    await tester.tap(find.text('Khóa ngay'));
    await tester.pump();
    expect(lockTapped, isTrue);
  });
}

void _decoyModeVisibilityTests() {
  testWidgets(
      'SettingsScreen shows decoy PIN and backup sections when isDecoyMode is false',
      (tester) async {
    final vm = _createViewModel(isDecoyMode: false, hasDecoyPin: true);
    await tester.runAsync(() => vm.load());
    await _pumpSettingsScreen(tester, viewModel: vm);

    expect(find.text('Kho giả (Mã PIN phụ)'), findsOneWidget);
    expect(find.text('SAO LƯU & KHÔI PHỤC (.hifi)'), findsOneWidget);
  });

  testWidgets(
      'SettingsScreen hides decoy PIN and backup sections when isDecoyMode is true',
      (tester) async {
    final vm = _createViewModel(isDecoyMode: true, hasDecoyPin: true);
    await tester.runAsync(() => vm.load());
    await _pumpSettingsScreen(tester, viewModel: vm);

    expect(find.text('Đổi mã PIN bí mật'), findsNothing);
    expect(find.text('Kho giả (Mã PIN phụ)'), findsNothing);
    expect(find.text('SAO LƯU & KHÔI PHỤC (.hifi)'), findsNothing);
  });
}

void _backgroundAutoLockTests() {
  group('HifiApp background auto-lock', () {
    testWidgets('locks vault on paused when enabled unless picker suppressed',
        (tester) async {
      final storage = _InMemorySecureStorage();
      final auth = AuthRepository(
        secureStorage: storage,
        cryptoService: CryptoService(),
      );
      await tester.runAsync(() async {
        await auth.setupPin('123456');
        await auth.verifyPin('123456');
      });
      final settingsRepo = SettingsRepository(secureStorage: storage);
      await tester.runAsync(
        () => settingsRepo.saveSettings(
          const AppSettings(autoLockOnBackground: true),
        ),
      );
      final deps = AppDependencies(
        secureStorage: storage,
        authRepository: auth,
        folderRepository: _StubFolderRepo(),
        mediaRepository: _StubMediaRepo(),
        noteRepository: _StubNoteRepo(),
        settingsRepository: settingsRepo,
        backupService: _StubBackupService(),
      );

      await tester.pumpWidget(
        HifiApp(dependencies: deps, initialLocation: AppRoutes.vault),
      );
      await tester.pumpAndSettle();
      expect(auth.activeMasterKey, isNotNull);

      await AutoLockGuard.runWithoutAutoLock(() async {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(auth.activeMasterKey, isNotNull);
      });

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(auth.activeMasterKey, isNull);
    });
  });
}
