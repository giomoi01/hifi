import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:hifi/ui/features/media_viewer/view_models/media_viewer_view_model.dart';
import 'package:hifi/ui/features/media_viewer/views/media_viewer_screen.dart';
import 'package:hifi/ui/features/note_editor/view_models/note_editor_view_model.dart';
import 'package:hifi/ui/features/note_editor/views/note_editor_screen.dart';
import 'package:path/path.dart' as p;

// Valid 1x1 transparent PNG bytes so Image.memory decodes cleanly in widget tests.
final Uint8List _samplePngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakeAuthRepository implements AuthRepository {
  @override
  Uint8List? get activeMasterKey =>
      Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNoteRepository implements NoteRepository {
  final List<VaultNote> savedNotes = [];

  @override
  Future<List<VaultNote>> getNotesByFolder(String folderId) async =>
      List.of(savedNotes);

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

class _FakeMediaRepository implements MediaRepository {
  final List<String> deletedIds = [];

  @override
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async =>
      _samplePngBytes;

  @override
  Future<void> exportItemToPath({
    required VaultItem item,
    required String destPath,
    required Uint8List masterKey,
  }) async {
    File(destPath).writeAsBytesSync(_samplePngBytes);
  }

  @override
  Future<void> deleteItems(List<String> itemIds) async {
    deletedIds.addAll(itemIds);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('NoteEditorScreen', () {
    testWidgets('enters title and content and taps Lưu', (tester) async {
      final noteRepo = _FakeNoteRepository();
      final vm = NoteEditorViewModel(
        folderId: 'sys_note',
        noteRepository: noteRepo,
      );
      var callbackTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: NoteEditorScreen(
            viewModel: vm,
            onSavedOrDeleted: () => callbackTriggered = true,
          ),
        ),
      );

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));

      await tester.enterText(fields.at(0), 'Ghi chú bí mật');
      await tester.enterText(fields.at(1), 'Nội dung quan trọng');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(callbackTriggered, isTrue);
      expect(noteRepo.savedNotes.length, equals(1));
      expect(noteRepo.savedNotes.first.title, equals('Ghi chú bí mật'));
      expect(noteRepo.savedNotes.first.content, equals('Nội dung quan trọng'));
    });
  });

  group('MediaViewerScreen', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('media_screen_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
    });

    testWidgets('displays filename, toggles OLED canvas, exports and deletes',
        (tester) async {
      final authRepo = _FakeAuthRepository();
      final mediaRepo = _FakeMediaRepository();
      const item = VaultItem(
        id: 'img-1',
        folderId: 'sys_image',
        type: VaultItemType.image,
        originalName: 'secret_photo.png',
        encryptedFileName: 'img-1.enc',
        sizeBytes: 67,
        mimeType: 'image/png',
        createdAt: 1,
      );
      final vm = MediaViewerViewModel(
        item: item,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
      );
      await vm.load();
      var deletedTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaViewerScreen(
            viewModel: vm,
            onDeleted: () => deletedTriggered = true,
            onPickDirectory: () async => tempDir.path,
          ),
        ),
      );

      expect(find.text('secret_photo.png'), findsOneWidget);
      expect(find.text('Xuất'), findsOneWidget);
      expect(find.text('Xóa'), findsOneWidget);

      await tester.tap(find.byTooltip('Nền sáng'));
      await tester.pump();
      expect(vm.isDarkCanvas, isFalse);
      expect(find.byTooltip('Nền tối OLED'), findsOneWidget);

      await tester.tap(find.text('Xuất'));
      await tester.pump();
      final exportedFile = File(p.join(tempDir.path, 'secret_photo.png'));
      await tester.runAsync(() async {
        for (var i = 0;
            i < 20 && (!exportedFile.existsSync() || vm.isLoading);
            i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump(const Duration(milliseconds: 100));
      expect(exportedFile.existsSync(), isTrue);
      expect(vm.isLoading, isFalse);

      ScaffoldMessenger.of(
        tester.element(find.byType(MediaViewerScreen)),
      ).removeCurrentSnackBar();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final deleteButton = find.widgetWithText(FilledButton, 'Xóa');
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Xác nhận xóa'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa').last);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(mediaRepo.deletedIds, contains('img-1'));
      expect(deletedTriggered, isTrue);
    });
  });
}
