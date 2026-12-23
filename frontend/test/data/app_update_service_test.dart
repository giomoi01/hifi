import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/app_dependencies.dart';
import 'package:hifi/app_router.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/app_update_service.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/settings/view_models/settings_view_model.dart';
import 'package:hifi/ui/features/settings/views/settings_screen.dart';
import 'package:hifi/ui/features/vault_folders/view_models/vault_folders_view_model.dart';
import 'package:hifi/ui/features/vault_folders/views/vault_folders_screen.dart';
import 'package:provider/provider.dart';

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
  _StubAuthRepo({this.decoyMode = false});

  final bool decoyMode;

  @override
  Uint8List? get activeMasterKey => Uint8List(32);

  @override
  bool get isDecoyMode => decoyMode;

  @override
  Future<bool> hasDecoyPinSetup() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubBackupService implements BackupService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAppUpdateService implements AppUpdatePort {
  _FakeAppUpdateService({
    this.updateInfo = const AppUpdateInfoModel.unavailable(),
    this.versionLabel = '1.2.3 (45)',
  })  : flexibleResult = true,
        immediateResult = true,
        completeResult = true;

  final StreamController<void> _downloadedController =
      StreamController<void>.broadcast();

  AppUpdateInfoModel updateInfo;
  String versionLabel;
  bool flexibleResult;
  bool immediateResult;
  bool completeResult;

  int checkCount = 0;
  int flexibleCount = 0;
  int immediateCount = 0;
  int completeCount = 0;

  @override
  Stream<void> get onUpdateDownloaded => _downloadedController.stream;

  @override
  Future<AppUpdateInfoModel> checkForUpdate() async {
    checkCount++;
    return updateInfo;
  }

  @override
  Future<bool> startFlexibleUpdate() async {
    flexibleCount++;
    return flexibleResult;
  }

  @override
  Future<bool> startImmediateUpdate() async {
    immediateCount++;
    return immediateResult;
  }

  @override
  Future<bool> completeUpdate() async {
    completeCount++;
    return completeResult;
  }

  @override
  Future<String> getAppVersionLabel() async => versionLabel;

  void emitDownloaded() {
    if (!_downloadedController.isClosed) {
      _downloadedController.add(null);
    }
  }

  @override
  void dispose() {
    _downloadedController.close();
  }
}

SettingsViewModel _createSettingsViewModel({
  bool isDecoyMode = false,
  AppUpdatePort? appUpdateService,
}) {
  return SettingsViewModel(
    settingsRepository: SettingsRepository(
      secureStorage: _InMemorySecureStorage(),
    ),
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    authRepository: _StubAuthRepo(decoyMode: isDecoyMode),
    backupService: _StubBackupService(),
    appUpdateService: appUpdateService,
  );
}

VaultFoldersViewModel _createFoldersViewModel({
  bool isDecoyMode = false,
  AppUpdatePort? appUpdateService,
}) {
  return VaultFoldersViewModel(
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    authRepository: _StubAuthRepo(decoyMode: isDecoyMode),
    appUpdateService: appUpdateService,
  );
}

Future<void> _pumpSettingsScreen(
  WidgetTester tester,
  SettingsViewModel viewModel,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: SettingsScreen(
        viewModel: viewModel,
        onChangePinTap: () {},
        onLockTap: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _methodChannelTests();
  _settingsViewModelTests();
  _vaultFoldersViewModelTests();
  _settingsScreenWidgetTests();
  _vaultAutoUpdateAndBannerTests();
}

void _methodChannelTests() {
  const channel = MethodChannel('com.vn.hifi/app_update');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('MethodChannelAppUpdateService', () {
    late MethodChannelAppUpdateService service;

    setUp(() {
      service = MethodChannelAppUpdateService(channel);
    });

    tearDown(() {
      service.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });

    _registerChannelParseAndActionTests(channel, messenger, () => service);
    _registerChannelErrorAndStreamTests(channel, messenger, () => service);
  });
}

void _registerChannelParseAndActionTests(
  MethodChannel channel,
  TestDefaultBinaryMessenger messenger,
  MethodChannelAppUpdateService Function() getService,
) {
  test('checkForUpdate parses native map including installStatus 11', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'checkForUpdate');
      return <Object?, Object?>{
        'available': true,
        'immediateAllowed': true,
        'flexibleAllowed': false,
        'updatePriority': 5,
        'stalenessDays': 10,
        'installStatus': 11,
        'availableVersionCode': 42,
      };
    });

    final info = await getService().checkForUpdate();

    expect(info.available, isTrue);
    expect(info.immediateAllowed, isTrue);
    expect(info.flexibleAllowed, isFalse);
    expect(info.updatePriority, 5);
    expect(info.stalenessDays, 10);
    expect(info.isDownloaded, isTrue);
    expect(info.availableVersionCode, 42);
  });

  test('startFlexibleUpdate and startImmediateUpdate pass immediate flag',
      () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    expect(await getService().startFlexibleUpdate(), isTrue);
    expect(await getService().startImmediateUpdate(), isTrue);

    expect(calls, hasLength(2));
    expect(calls[0].method, 'startUpdate');
    expect(calls[0].arguments, <String, dynamic>{'immediate': false});
    expect(calls[1].method, 'startUpdate');
    expect(calls[1].arguments, <String, dynamic>{'immediate': true});
  });

  test('completeUpdate and getAppVersionLabel return expected native values',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'completeUpdate') return true;
      if (call.method == 'getAppVersion') {
        return <Object?, Object?>{'versionName': '2.1.0', 'versionCode': 12};
      }
      return null;
    });

    expect(await getService().completeUpdate(), isTrue);
    expect(await getService().getAppVersionLabel(), '2.1.0 (12)');
  });
}

void _registerChannelErrorAndStreamTests(
  MethodChannel channel,
  TestDefaultBinaryMessenger messenger,
  MethodChannelAppUpdateService Function() getService,
) {
  test('handles PlatformException safely without crashing', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'UPDATE_ERR', message: 'Play error');
    });

    final info = await getService().checkForUpdate();
    expect(info.available, isFalse);
    expect(await getService().startFlexibleUpdate(), isFalse);
    expect(await getService().startImmediateUpdate(), isFalse);
    expect(await getService().completeUpdate(), isFalse);
    expect(await getService().getAppVersionLabel(), '1.0.0');
  });

  test('handles MissingPluginException safely without crashing', () async {
    messenger.setMockMethodCallHandler(channel, null);

    final info = await getService().checkForUpdate();
    expect(info.available, isFalse);
    expect(await getService().startFlexibleUpdate(), isFalse);
    expect(await getService().completeUpdate(), isFalse);
    expect(await getService().getAppVersionLabel(), '1.0.0');
  });

  test('emits onUpdateDownloaded when native sends callback', () async {
    var emitted = false;
    final sub = getService().onUpdateDownloaded.listen((_) => emitted = true);

    final encoded = const StandardMethodCodec()
        .encodeMethodCall(const MethodCall('onUpdateDownloaded'));
    await messenger.handlePlatformMessage(
      channel.name,
      encoded,
      (_) {},
    );

    expect(emitted, isTrue);
    await sub.cancel();
  });
}

void _settingsViewModelTests() {
  group('SettingsViewModel app update', () {
    test('load fetches appVersionLabel from AppUpdatePort', () async {
      final fake = _FakeAppUpdateService(versionLabel: '3.0.1 (99)');
      final vm = _createSettingsViewModel(appUpdateService: fake);

      await vm.load();

      expect(vm.appVersionLabel, '3.0.1 (99)');
      vm.dispose();
      fake.dispose();
    });

    _registerSettingsTriggerUpdateTests();
  });
}

AppUpdateInfoModel _availableInfo({
  bool immediateAllowed = true,
  bool flexibleAllowed = true,
  int updatePriority = 2,
  int? stalenessDays = 1,
}) {
  return AppUpdateInfoModel(
    available: true,
    immediateAllowed: immediateAllowed,
    flexibleAllowed: flexibleAllowed,
    updatePriority: updatePriority,
    stalenessDays: stalenessDays,
    isDownloaded: false,
    availableVersionCode: 10,
  );
}

void _registerSettingsTriggerUpdateTests() {
  test('checkAndTriggerUpdate starts flexible update when allowed', () async {
    final fake = _FakeAppUpdateService(updateInfo: _availableInfo());
    final vm = _createSettingsViewModel(appUpdateService: fake);

    final message = await vm.checkAndTriggerUpdate();

    expect(fake.checkCount, 1);
    expect(fake.flexibleCount, 1);
    expect(fake.immediateCount, 0);
    expect(message, 'Đang tải bản cập nhật ở chế độ nền...');
    vm.dispose();
    fake.dispose();
  });

  test('checkAndTriggerUpdate falls back to immediate when flexible blocked',
      () async {
    final fake = _FakeAppUpdateService(
      updateInfo: _availableInfo(flexibleAllowed: false, updatePriority: 5),
    );
    final vm = _createSettingsViewModel(appUpdateService: fake);

    final message = await vm.checkAndTriggerUpdate();

    expect(fake.checkCount, 1);
    expect(fake.flexibleCount, 0);
    expect(fake.immediateCount, 1);
    expect(message, 'Đang cập nhật ứng dụng...');
    vm.dispose();
    fake.dispose();
  });
}

void _vaultFoldersViewModelTests() {
  group('VaultFoldersViewModel.checkForUpdateInBackground', () {
    test('checks once per session and triggers immediate when priority >= 4',
        () async {
      final fake = _FakeAppUpdateService(
        updateInfo: const AppUpdateInfoModel(
          available: true,
          immediateAllowed: true,
          flexibleAllowed: true,
          updatePriority: 4,
          stalenessDays: 0,
          isDownloaded: false,
          availableVersionCode: 20,
        ),
      );
      final vm = _createFoldersViewModel(appUpdateService: fake);

      await vm.checkForUpdateInBackground();
      await vm.checkForUpdateInBackground();

      expect(fake.checkCount, 1);
      expect(fake.immediateCount, 1);
      expect(fake.flexibleCount, 0);
      vm.dispose();
      fake.dispose();
    });

    test('does not check for update in decoy mode', () async {
      final fake = _FakeAppUpdateService(
        updateInfo: const AppUpdateInfoModel(
          available: true,
          immediateAllowed: true,
          flexibleAllowed: true,
          updatePriority: 5,
          stalenessDays: 10,
          isDownloaded: false,
          availableVersionCode: 21,
        ),
      );
      final vm = _createFoldersViewModel(
        isDecoyMode: true,
        appUpdateService: fake,
      );

      await vm.checkForUpdateInBackground();

      expect(fake.checkCount, 0);
      expect(fake.immediateCount, 0);
      expect(fake.flexibleCount, 0);
      vm.dispose();
      fake.dispose();
    });
  });
}

void _settingsScreenWidgetTests() {
  group('SettingsScreen system update section', () {
    testWidgets('main mode displays version and triggers update on tap',
        (tester) async {
      final fake = _FakeAppUpdateService(
        versionLabel: '2.4.0 (24)',
        updateInfo: const AppUpdateInfoModel.unavailable(),
      );
      final vm = _createSettingsViewModel(appUpdateService: fake);
      await tester.runAsync(() => vm.load());
      await _pumpSettingsScreen(tester, vm);

      await tester.scrollUntilVisible(
        find.text('Kiểm tra cập nhật'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Phiên bản ứng dụng'), findsOneWidget);
      expect(find.text('2.4.0 (24)'), findsOneWidget);

      final updateTile = find.text('Kiểm tra cập nhật');
      expect(updateTile, findsOneWidget);
      await tester.ensureVisible(updateTile);
      await tester.tap(updateTile);
      await tester.pumpAndSettle();

      expect(fake.checkCount, 1);
      expect(find.text('Ứng dụng đang ở phiên bản mới nhất.'), findsOneWidget);
      vm.dispose();
      fake.dispose();
    });

    testWidgets('decoy mode hides system version and update tiles',
        (tester) async {
      final fake = _FakeAppUpdateService(versionLabel: '2.4.0 (24)');
      final vm = _createSettingsViewModel(
        isDecoyMode: true,
        appUpdateService: fake,
      );
      await tester.runAsync(() => vm.load());
      await _pumpSettingsScreen(tester, vm);

      expect(find.text('Phiên bản ứng dụng'), findsNothing);
      expect(find.text('Kiểm tra cập nhật'), findsNothing);
      vm.dispose();
      fake.dispose();
    });
  });
}

AppDependencies _createRouterTestDependencies({
  required bool isDecoyMode,
  required _FakeAppUpdateService updateService,
}) {
  return AppDependencies(
    secureStorage: _InMemorySecureStorage(),
    authRepository: _StubAuthRepo(decoyMode: isDecoyMode),
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    appUpdateService: updateService,
  );
}

void _vaultAutoUpdateAndBannerTests() {
  group('Vault route auto update and banner', () {
    testWidgets('vault route triggers auto check once per session in main mode',
        (tester) async {
      final fake = _FakeAppUpdateService();
      final deps = _createRouterTestDependencies(
        isDecoyMode: false,
        updateService: fake,
      );
      final router1 = createAppRouter(initialLocation: AppRoutes.vault);

      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router1),
        ),
      );
      await tester.pumpAndSettle();

      expect(fake.checkCount, 1);
      expect(deps.hasCheckedUpdateThisSession, isTrue);

      final router2 = createAppRouter(initialLocation: AppRoutes.vault);
      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router2),
        ),
      );
      await tester.pumpAndSettle();

      expect(fake.checkCount, 1);
      router1.dispose();
      router2.dispose();
      fake.dispose();
    });

    testWidgets('vault route skips auto check in decoy mode', (tester) async {
      final fake = _FakeAppUpdateService();
      final deps = _createRouterTestDependencies(
        isDecoyMode: true,
        updateService: fake,
      );
      final router = createAppRouter(initialLocation: AppRoutes.vault);

      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(fake.checkCount, 0);
      expect(deps.hasCheckedUpdateThisSession, isFalse);
      router.dispose();
      fake.dispose();
    });

    testWidgets('VaultFoldersScreen shows persistent restart banner when downloaded',
        (tester) async {
      final fake = _FakeAppUpdateService();
      final vm = _createFoldersViewModel(appUpdateService: fake);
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

      expect(find.text('Bản cập nhật mới đã sẵn sàng'), findsNothing);

      fake.emitDownloaded();
      await tester.pumpAndSettle();

      final bannerTitle = find.text('Bản cập nhật mới đã sẵn sàng');
      expect(bannerTitle, findsOneWidget);
      final bannerRow = find.ancestor(
        of: bannerTitle,
        matching: find.byType(Row),
      );
      final restartButton = find.descendant(
        of: bannerRow.first,
        matching: find.text('Khởi động lại'),
      );
      expect(restartButton, findsOneWidget);

      await tester.tap(restartButton);
      await tester.pump();
      expect(fake.completeCount, 1);

      vm.dispose();
      fake.dispose();
    });
  });
}
