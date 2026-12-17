import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/folder_repository.dart';
import 'package:hifi/data/repositories/intruder_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/backup_service.dart';
import 'package:hifi/domain/models/intruder_log.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/intruder_logs/view_models/intruder_logs_view_model.dart';
import 'package:hifi/ui/features/intruder_logs/views/intruder_logs_screen.dart';
import 'package:hifi/ui/features/settings/view_models/settings_view_model.dart';
import 'package:hifi/ui/features/settings/views/settings_screen.dart';

final Uint8List _valid1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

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

class _FakeIntruderRepository implements IntruderRepository {
  _FakeIntruderRepository({List<IntruderLog>? initialLogs})
      : logs = List<IntruderLog>.from(initialLogs ?? const []);

  final List<IntruderLog> logs;
  final List<String> deletedIds = [];
  int clearAllCalls = 0;

  @override
  Future<List<IntruderLog>> getLogs() async => List<IntruderLog>.from(logs);

  @override
  Future<Uint8List?> decryptLogImage(IntruderLog log) async => _valid1x1Png;

  @override
  Future<void> deleteLog(String id) async {
    deletedIds.add(id);
    logs.removeWhere((e) => e.id == id);
  }

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    logs.clear();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

SettingsViewModel _createSettingsVm({
  required bool isDecoyMode,
  required int logCount,
}) {
  final fakeLogs = List<IntruderLog>.generate(
    logCount,
    (i) => IntruderLog(
      id: 'log-$i',
      encryptedFileName: 'intruder_log-$i.enc',
      attemptedPin: '000$i',
      capturedAt: DateTime(2026, 5, 10, 14, 30),
    ),
  );
  return SettingsViewModel(
    settingsRepository: SettingsRepository(
      secureStorage: _InMemorySecureStorage(),
    ),
    folderRepository: _StubFolderRepo(),
    mediaRepository: _StubMediaRepo(),
    noteRepository: _StubNoteRepo(),
    authRepository: _StubAuthRepo(decoyMode: isDecoyMode),
    backupService: _StubBackupService(),
    intruderRepository: _FakeIntruderRepository(initialLogs: fakeLogs),
  );
}

Future<void> _pumpLogsScreen(
  WidgetTester tester,
  IntruderLogsViewModel viewModel,
) async {
  await viewModel.load();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: IntruderLogsScreen(viewModel: viewModel),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpSettings(
  WidgetTester tester,
  SettingsViewModel viewModel,
) async {
  await viewModel.load();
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
  _intruderLogsEmptyAndListTests();
  _intruderLogsDeleteTests();
  _intruderLogsClearAllTests();
  _settingsIntruderVisibilityTests();
}

void _intruderLogsEmptyAndListTests() {
  group('IntruderLogsScreen rendering', () {
    testWidgets('shows empty state when there are no logs', (tester) async {
      final vm = IntruderLogsViewModel(
        intruderRepository: _FakeIntruderRepository(),
      );
      await _pumpLogsScreen(tester, vm);

      expect(find.text('Chưa có phát hiện đột nhập'), findsOneWidget);
      expect(find.text('Xóa tất cả'), findsNothing);
    });

    testWidgets('renders log cards with attempted PIN, timestamp, and image',
        (tester) async {
      final capturedAt = DateTime(2026, 6, 15, 9, 5);
      final repo = _FakeIntruderRepository(
        initialLogs: [
          IntruderLog(
            id: '1',
            encryptedFileName: 'intruder_1.enc',
            attemptedPin: '7890',
            capturedAt: capturedAt,
          ),
          IntruderLog(
            id: '2',
            encryptedFileName: 'intruder_2.enc',
            attemptedPin: '4561',
            capturedAt: capturedAt,
          ),
        ],
      );
      final vm = IntruderLogsViewModel(intruderRepository: repo);
      await _pumpLogsScreen(tester, vm);

      expect(find.text('7890'), findsOneWidget);
      expect(find.text('4561'), findsOneWidget);
      expect(find.text('15/06/2026 09:05'), findsNWidgets(2));
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.text('Xóa tất cả'), findsOneWidget);
    });
  });
}

void _intruderLogsDeleteTests() {
  group('IntruderLogsScreen delete action', () {
    testWidgets('delete button removes individual log', (tester) async {
      final repo = _FakeIntruderRepository(
        initialLogs: [
          IntruderLog(
            id: 'log-a',
            encryptedFileName: 'intruder_a.enc',
            attemptedPin: '1111',
            capturedAt: DateTime(2026, 6, 15, 10, 0),
          ),
          IntruderLog(
            id: 'log-b',
            encryptedFileName: 'intruder_b.enc',
            attemptedPin: '2222',
            capturedAt: DateTime(2026, 6, 15, 10, 1),
          ),
        ],
      );
      final vm = IntruderLogsViewModel(intruderRepository: repo);
      await _pumpLogsScreen(tester, vm);

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      expect(find.text('Xóa nhật ký này?'), findsOneWidget);

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(repo.deletedIds, isEmpty);

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
      await tester.pumpAndSettle();

      expect(repo.deletedIds, ['log-a']);
      expect(find.text('1111'), findsNothing);
      expect(find.text('2222'), findsOneWidget);
    });
  });
}

void _intruderLogsClearAllTests() {
  group('IntruderLogsScreen clear all action', () {
    testWidgets('clear all shows confirmation dialog before calling clearAll',
        (tester) async {
      final repo = _FakeIntruderRepository(
        initialLogs: [
          IntruderLog(
            id: 'log-1',
            encryptedFileName: 'intruder_1.enc',
            attemptedPin: '9999',
            capturedAt: DateTime(2026, 6, 15, 12, 0),
          ),
        ],
      );
      final vm = IntruderLogsViewModel(intruderRepository: repo);
      await _pumpLogsScreen(tester, vm);

      await tester.tap(find.text('Xóa tất cả'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa toàn bộ nhật ký?'), findsOneWidget);

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(repo.clearAllCalls, 0);
      expect(find.text('9999'), findsOneWidget);

      await tester.tap(find.text('Xóa tất cả'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa tất cả'));
      await tester.pumpAndSettle();

      expect(repo.clearAllCalls, 1);
      expect(find.text('Chưa có phát hiện đột nhập'), findsOneWidget);
    });
  });
}

void _settingsIntruderVisibilityTests() {
  group('SettingsScreen intruder controls visibility', () {
    testWidgets('main mode shows intruder switch, logs row, and count badge',
        (tester) async {
      final vm = _createSettingsVm(isDecoyMode: false, logCount: 3);
      await _pumpSettings(tester, vm);

      expect(find.text('Chụp kẻ đột nhập (sai 3 lần)'), findsOneWidget);
      expect(find.text('Nhật ký đột nhập'), findsOneWidget);
      expect(find.text('3 phát hiện'), findsOneWidget);
    });

    testWidgets('main mode hides count badge when intruderLogCount is zero',
        (tester) async {
      final vm = _createSettingsVm(isDecoyMode: false, logCount: 0);
      await _pumpSettings(tester, vm);

      expect(find.text('Chụp kẻ đột nhập (sai 3 lần)'), findsOneWidget);
      expect(find.text('Nhật ký đột nhập'), findsOneWidget);
      expect(find.textContaining('phát hiện'), findsNothing);
    });

    testWidgets('decoy mode hides intruder switch and intruder logs row',
        (tester) async {
      final vm = _createSettingsVm(isDecoyMode: true, logCount: 4);
      await _pumpSettings(tester, vm);

      expect(find.text('Chụp kẻ đột nhập (sai 3 lần)'), findsNothing);
      expect(find.text('Nhật ký đột nhập'), findsNothing);
      expect(find.text('4 phát hiện'), findsNothing);
    });
  });
}
