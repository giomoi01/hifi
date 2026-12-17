import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/repositories/note_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/domain/models/app_settings.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';
import 'package:hifi/ui/features/media_viewer/view_models/media_viewer_view_model.dart';
import 'package:hifi/ui/features/note_editor/view_models/note_editor_view_model.dart';
import 'package:path/path.dart' as p;

class _MemStorage implements SecureStoragePort {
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

class _FakeAuthRepository implements AuthRepository {
  Uint8List? masterKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  @override
  Uint8List? get activeMasterKey => masterKey;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNoteRepository implements NoteRepository {
  final List<VaultNote> notes = [];

  @override
  Future<List<VaultNote>> getNotesByFolder(String folderId) async =>
      notes.where((n) => n.folderId == folderId).toList();

  @override
  Future<VaultNote?> getNoteById(String id) async {
    for (final note in notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  @override
  Future<void> saveNote(VaultNote note) async {
    notes.removeWhere((n) => n.id == note.id);
    notes.add(note);
  }

  @override
  Future<void> deleteNote(String id) async {
    notes.removeWhere((n) => n.id == id);
  }
}

class _FakeMediaRepository implements MediaRepository {
  final Map<String, Uint8List> decryptedStore = {};
  final List<String> deletedIds = [];

  @override
  Future<Uint8List> decryptItemBytes({
    required VaultItem item,
    required Uint8List masterKey,
  }) async {
    final bytes = decryptedStore[item.id];
    if (bytes == null) {
      throw StateError('Missing item bytes');
    }
    return bytes;
  }

  @override
  Future<void> exportItemToPath({
    required VaultItem item,
    required String destPath,
    required Uint8List masterKey,
  }) async {
    final bytes = decryptedStore[item.id] ?? Uint8List(0);
    await File(destPath).writeAsBytes(bytes, flush: true);
  }

  @override
  Future<void> deleteItems(List<String> itemIds) async {
    deletedIds.addAll(itemIds);
    for (final id in itemIds) {
      decryptedStore.remove(id);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('NoteEditorViewModel', () {
    late _FakeNoteRepository noteRepo;

    setUp(() {
      noteRepo = _FakeNoteRepository();
    });

    test('validates empty note and saves new note', () async {
      final vm = NoteEditorViewModel(
        folderId: 'sys_note',
        noteRepository: noteRepo,
      );

      expect(vm.isNewNote, isTrue);
      expect(await vm.save(), isFalse);
      expect(vm.errorMessage, isNotNull);

      vm.setTitle('  Mật khẩu WiFi  ');
      vm.setContent('12345678');

      final saved = await vm.save();
      expect(saved, isTrue);
      expect(vm.isNewNote, isFalse);
      expect(noteRepo.notes.length, equals(1));
      expect(noteRepo.notes.first.title, equals('Mật khẩu WiFi'));
      expect(noteRepo.notes.first.content, equals('12345678'));
    });

    test('updates existing note and preserves id and createdAt', () async {
      const existing = VaultNote(
        id: 'note-1',
        folderId: 'sys_note',
        title: 'Cũ',
        content: 'Nội dung cũ',
        updatedAt: 100,
        createdAt: 50,
      );
      await noteRepo.saveNote(existing);

      final vm = NoteEditorViewModel(
        folderId: 'sys_note',
        initialNote: existing,
        noteRepository: noteRepo,
      );

      vm.setTitle('Mới');
      vm.setContent('Nội dung mới');
      final saved = await vm.save();

      expect(saved, isTrue);
      expect(noteRepo.notes.length, equals(1));
      expect(noteRepo.notes.first.id, equals('note-1'));
      expect(noteRepo.notes.first.createdAt, equals(50));
      expect(noteRepo.notes.first.title, equals('Mới'));
    });

    test('deletes existing note and rejects delete on new note', () async {
      final newVm = NoteEditorViewModel(
        folderId: 'sys_note',
        noteRepository: noteRepo,
      );
      expect(await newVm.delete(), isFalse);

      const existing = VaultNote(
        id: 'note-2',
        folderId: 'sys_note',
        title: 'Xóa tôi',
        content: 'abc',
        updatedAt: 100,
        createdAt: 100,
      );
      await noteRepo.saveNote(existing);

      final editVm = NoteEditorViewModel(
        folderId: 'sys_note',
        initialNote: existing,
        noteRepository: noteRepo,
      );
      expect(await editVm.delete(), isTrue);
      expect(noteRepo.notes, isEmpty);
    });
  });

  group('MediaViewerViewModel', () {
    late _FakeAuthRepository authRepo;
    late _FakeMediaRepository mediaRepo;
    late Directory tempDir;
    late VaultItem imageItem;

    setUp(() async {
      authRepo = _FakeAuthRepository();
      mediaRepo = _FakeMediaRepository();
      tempDir = await Directory.systemTemp.createTemp('media_vm_test_');
      imageItem = const VaultItem(
        id: 'img-1',
        folderId: 'sys_image',
        type: VaultItemType.image,
        originalName: 'photo.png',
        encryptedFileName: 'img-1.enc',
        sizeBytes: 4,
        mimeType: 'image/png',
        createdAt: 1,
      );
      mediaRepo.decryptedStore['img-1'] = Uint8List.fromList([1, 2, 3, 4]);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('toggles dark canvas state', () {
      final vm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
      );

      expect(vm.isDarkCanvas, isTrue);
      vm.toggleDarkCanvas();
      expect(vm.isDarkCanvas, isFalse);
      vm.toggleDarkCanvas();
      expect(vm.isDarkCanvas, isTrue);
    });

    test('respects darkMediaViewer preference from SettingsRepository',
        () async {
      final settingsRepo = SettingsRepository(secureStorage: _MemStorage());
      await settingsRepo.saveSettings(
        const AppSettings(darkMediaViewer: false),
      );

      final lightVm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
        settingsRepository: settingsRepo,
      );
      await lightVm.load();
      expect(lightVm.isDarkCanvas, isFalse);

      await settingsRepo.saveSettings(
        const AppSettings(darkMediaViewer: true),
      );
      final darkVm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
        settingsRepository: settingsRepo,
      );
      await darkVm.load();
      expect(darkVm.isDarkCanvas, isTrue);
    });

    test('loads decrypted image bytes and handles locked vault', () async {
      final vm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
      );

      await vm.load();
      expect(vm.imageBytes, equals(Uint8List.fromList([1, 2, 3, 4])));
      expect(vm.errorMessage, isNull);

      authRepo.masterKey = null;
      final lockedVm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
      );
      await lockedVm.load();
      expect(lockedVm.imageBytes, isNull);
      expect(lockedVm.errorMessage, isNotNull);
    });

    test('exports decrypted image and deletes item', () async {
      final vm = MediaViewerViewModel(
        item: imageItem,
        mediaRepository: mediaRepo,
        authRepository: authRepo,
      );

      final exported = await vm.exportTo(tempDir.path);
      expect(exported, isTrue);
      final outFile = File(p.join(tempDir.path, 'photo.png'));
      expect(await outFile.exists(), isTrue);
      expect(await outFile.readAsBytes(), equals([1, 2, 3, 4]));

      final deleted = await vm.deleteItem();
      expect(deleted, isTrue);
      expect(mediaRepo.deletedIds, contains('img-1'));
    });
  });
}
