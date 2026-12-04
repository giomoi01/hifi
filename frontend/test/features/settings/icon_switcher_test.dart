import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/data/services/icon_switcher_service.dart';
import 'package:hifi/domain/models/app_settings.dart';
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

class _FakeIconSwitcher implements IconSwitcherPort {
  _FakeIconSwitcher({this.shouldSucceed = true});

  final bool shouldSucceed;
  final List<String> switchedTo = [];
  String currentIcon = AppIconOption.calculatorId;

  @override
  Future<bool> switchIcon(String iconId) async {
    switchedTo.add(iconId);
    if (!shouldSucceed) return false;
    currentIcon = iconId;
    return true;
  }

  @override
  Future<String> getCurrentIcon() async => currentIcon;
}

SettingsViewModel _createViewModel({
  bool isDecoyMode = false,
  IconSwitcherPort? iconSwitcher,
  SettingsRepository? settingsRepository,
}) {
  final repo = settingsRepository ??
      SettingsRepository(secureStorage: _InMemorySecureStorage());
  return SettingsViewModel(
    settingsRepository: repo,
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    authRepository: _StubAuthRepo(decoyMode: isDecoyMode),
    backupService: _StubBackupService(),
    iconSwitcher: iconSwitcher,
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
  _appSettingsTests();
  _methodChannelTests();
  _viewModelTests();
  _widgetTests();
  _manifestAndPlistTests();
}

void _appSettingsTests() {
  group('AppSettings.appIcon', () {
    test('defaults to calculator', () {
      const settings = AppSettings();
      expect(settings.appIcon, AppIconOption.calculatorId);
    });

    test('fromMap, toMap, and copyWith preserve appIcon', () {
      const original = AppSettings(appIcon: AppIconOption.notesId);
      final map = original.toMap();
      expect(map['app_icon'], AppIconOption.notesId);

      final restored = AppSettings.fromMap(map);
      expect(restored.appIcon, AppIconOption.notesId);

      final fallback = AppSettings.fromMap(<String, dynamic>{'app_icon': ''});
      expect(fallback.appIcon, AppIconOption.calculatorId);

      final copied = restored.copyWith(appIcon: AppIconOption.calculatorId);
      expect(copied.appIcon, AppIconOption.calculatorId);
    });
  });
}

void _methodChannelTests() {
  const channel = MethodChannel('com.vn.hifi/icon');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('MethodChannelIconSwitcher', () {
    late MethodChannelIconSwitcher switcher;

    setUp(() {
      switcher = const MethodChannelIconSwitcher();
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    _registerChannelSuccessTests(channel, messenger, () => switcher);
    _registerChannelErrorTests(channel, messenger, () => switcher);
  });
}

void _registerChannelSuccessTests(
  MethodChannel channel,
  TestDefaultBinaryMessenger messenger,
  MethodChannelIconSwitcher Function() getSwitcher,
) {
  test('switchIcon invokes setAppIcon with iconId and returns true', () async {
    MethodCall? captured;
    messenger.setMockMethodCallHandler(channel, (call) async {
      captured = call;
      return true;
    });

    final result = await getSwitcher().switchIcon(AppIconOption.notesId);

    expect(result, isTrue);
    expect(captured?.method, 'setAppIcon');
    expect(captured?.arguments, <String, dynamic>{'iconId': 'notes'});
  });

  test('getCurrentIcon invokes getAppIcon and returns native value', () async {
    MethodCall? captured;
    messenger.setMockMethodCallHandler(channel, (call) async {
      captured = call;
      return AppIconOption.notesId;
    });

    final result = await getSwitcher().getCurrentIcon();

    expect(captured?.method, 'getAppIcon');
    expect(result, AppIconOption.notesId);
  });
}

void _registerChannelErrorTests(
  MethodChannel channel,
  TestDefaultBinaryMessenger messenger,
  MethodChannelIconSwitcher Function() getSwitcher,
) {
  test('returns false and calculator on PlatformException', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'ICON_ERROR', message: 'Native failure');
    });

    expect(await getSwitcher().switchIcon(AppIconOption.notesId), isFalse);
    expect(await getSwitcher().getCurrentIcon(), AppIconOption.calculatorId);
  });

  test('returns false and calculator on MissingPluginException', () async {
    messenger.setMockMethodCallHandler(channel, null);

    expect(await getSwitcher().switchIcon(AppIconOption.notesId), isFalse);
    expect(await getSwitcher().getCurrentIcon(), AppIconOption.calculatorId);
  });
}

void _viewModelTests() {
  group('SettingsViewModel.changeAppIcon', () {
    test('updates settings and persists when switchIcon succeeds', () async {
      final repo = SettingsRepository(secureStorage: _InMemorySecureStorage());
      final fakeSwitcher = _FakeIconSwitcher(shouldSucceed: true);
      final vm = _createViewModel(
        iconSwitcher: fakeSwitcher,
        settingsRepository: repo,
      );

      final ok = await vm.changeAppIcon(AppIconOption.notesId);

      expect(ok, isTrue);
      expect(fakeSwitcher.switchedTo, [AppIconOption.notesId]);
      expect(vm.settings.appIcon, AppIconOption.notesId);
      expect(vm.errorMessage, isNull);
      expect((await repo.loadSettings()).appIcon, AppIconOption.notesId);
    });

    test('sets errorMessage and keeps old icon when switchIcon fails',
        () async {
      final repo = SettingsRepository(secureStorage: _InMemorySecureStorage());
      final fakeSwitcher = _FakeIconSwitcher(shouldSucceed: false);
      final vm = _createViewModel(
        iconSwitcher: fakeSwitcher,
        settingsRepository: repo,
      );

      final ok = await vm.changeAppIcon(AppIconOption.notesId);

      expect(ok, isFalse);
      expect(fakeSwitcher.switchedTo, [AppIconOption.notesId]);
      expect(vm.settings.appIcon, AppIconOption.calculatorId);
      expect(vm.errorMessage, isNotNull);
      expect((await repo.loadSettings()).appIcon, AppIconOption.calculatorId);
    });
  });
}

void _widgetTests() {
  group('SettingsScreen app icon tile', () {
    testWidgets('main mode displays tile, opens sheet, and switches to notes',
        (tester) async {
      final fakeSwitcher = _FakeIconSwitcher(shouldSucceed: true);
      final vm = _createViewModel(iconSwitcher: fakeSwitcher);
      await tester.runAsync(() => vm.load());
      await _pumpSettingsScreen(tester, vm);

      final tileFinder = find.text('Biểu tượng ứng dụng');
      expect(tileFinder, findsOneWidget);
      expect(find.text('Máy tính'), findsOneWidget);

      await tester.ensureVisible(tileFinder);
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      final notesOption = find.text('Ghi chú (Ngụy trang phụ)');
      expect(notesOption, findsOneWidget);
      await tester.tap(notesOption);
      await tester.pumpAndSettle();

      expect(fakeSwitcher.switchedTo, [AppIconOption.notesId]);
      expect(vm.settings.appIcon, AppIconOption.notesId);
      expect(find.text('Ghi chú'), findsOneWidget);
    });

    testWidgets('decoy mode hides app icon tile', (tester) async {
      final vm = _createViewModel(isDecoyMode: true);
      await tester.runAsync(() => vm.load());
      await _pumpSettingsScreen(tester, vm);

      expect(find.text('Biểu tượng ứng dụng'), findsNothing);
    });
  });
}

void _manifestAndPlistTests() {
  group('Native manifest & Info.plist configuration', () {
    test('AndroidManifest defines aliases and enables INTERNET permission', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

      expect(manifest, contains('.CalculatorAlias'));
      expect(manifest, contains('.NotesAlias'));
      expect(
        manifest,
        contains('android:name="android.permission.INTERNET" />'),
      );
    });

    test('Info.plist defines CFBundleAlternateIcons and NotesIcon', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();

      expect(plist, contains('CFBundleAlternateIcons'));
      expect(plist, contains('NotesIcon'));
    });
  });
}
