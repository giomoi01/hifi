import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/domain/models/app_settings.dart';
import 'package:hifi/domain/models/vault_folder.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_note.dart';

void main() {
  _vaultFolderTests();
  _vaultItemTests();
  _vaultNoteTests();
  _appSettingsTests();
}

void _vaultFolderTests() {
  group('VaultFolder', () {
    test('toMap and fromMap round-trip preserves fields', () {
      const folder = VaultFolder(
        id: 'f-1',
        name: 'Photos',
        type: 'image',
        isSystem: true,
        createdAt: 1700000000,
        itemCount: 12,
      );

      final map = folder.toMap();
      expect(map['is_system'], 1);
      expect(map.containsKey('item_count'), isFalse);

      final restored = VaultFolder.fromMap({...map, 'item_count': 12});
      expect(restored, folder);
    });

    test('fromMap handles boolean is_system and missing item_count', () {
      final restored = VaultFolder.fromMap({
        'id': 'f-2',
        'name': 'Custom',
        'type': 'custom',
        'is_system': false,
        'created_at': 1700000001,
      });

      expect(restored.isSystem, isFalse);
      expect(restored.itemCount, 0);
    });

    test('copyWith updates only specified fields', () {
      const original = VaultFolder(
        id: 'f-1',
        name: 'Old',
        type: 'custom',
        isSystem: false,
        createdAt: 100,
        itemCount: 3,
      );

      final updated = original.copyWith(name: 'New', itemCount: 5);
      expect(updated.id, 'f-1');
      expect(updated.name, 'New');
      expect(updated.itemCount, 5);
      expect(updated == original, isFalse);
    });
  });
}

void _vaultItemTests() {
  group('VaultItem', () {
    test('toMap and fromMap round-trip handles nullable durationMs', () {
      const item = VaultItem(
        id: 'i-1',
        folderId: 'f-1',
        type: VaultItemType.video,
        originalName: 'clip.mp4',
        encryptedFileName: 'i-1.enc',
        sizeBytes: 4096,
        mimeType: 'video/mp4',
        durationMs: 15000,
        createdAt: 1700000100,
      );

      final restored = VaultItem.fromMap(item.toMap());
      expect(restored, item);
    });

    test('copyWith supports updating fields and clearing durationMs', () {
      const original = VaultItem(
        id: 'i-2',
        folderId: 'f-1',
        type: VaultItemType.image,
        originalName: 'img.jpg',
        encryptedFileName: 'i-2.enc',
        sizeBytes: 1024,
        mimeType: 'image/jpeg',
        durationMs: 500,
        createdAt: 100,
      );

      final cleared = original.copyWith(
        folderId: 'f-2',
        clearDurationMs: true,
      );
      expect(cleared.folderId, 'f-2');
      expect(cleared.durationMs, isNull);
      expect(cleared.originalName, 'img.jpg');
    });
  });
}

void _vaultNoteTests() {
  group('VaultNote', () {
    test('toMap and fromMap round-trip preserves fields', () {
      const note = VaultNote(
        id: 'n-1',
        folderId: 'notes',
        title: 'Secret',
        content: 'Top secret content',
        updatedAt: 200,
        createdAt: 100,
      );

      final restored = VaultNote.fromMap(note.toMap());
      expect(restored, note);
    });

    test('copyWith updates title and content without mutating original', () {
      const note = VaultNote(
        id: 'n-1',
        folderId: 'notes',
        title: 'Old',
        content: 'Body',
        updatedAt: 200,
        createdAt: 100,
      );

      final updated = note.copyWith(title: 'New', updatedAt: 300);
      expect(updated.title, 'New');
      expect(updated.content, 'Body');
      expect(updated.updatedAt, 300);
      expect(note.title, 'Old');
    });
  });
}

void _appSettingsTests() {
  group('AppSettings', () {
    test('defaults and toMap/fromMap round-trip work with int and bool', () {
      const defaults = AppSettings();
      expect(defaults.darkMediaViewer, isFalse);
      expect(defaults.autoLockOnBackground, isTrue);
      expect(defaults.externalStoragePath, isNull);

      final fromInts = AppSettings.fromMap({
        'dark_media_viewer': 1,
        'auto_lock_on_background': 0,
        'external_storage_path': '/vault/custom',
      });
      expect(fromInts.darkMediaViewer, isTrue);
      expect(fromInts.autoLockOnBackground, isFalse);
      expect(fromInts.externalStoragePath, '/vault/custom');

      final roundTrip = AppSettings.fromMap(fromInts.toMap());
      expect(roundTrip, fromInts);
    });

    test('copyWith can clear externalStoragePath', () {
      const settings = AppSettings(
        darkMediaViewer: true,
        externalStoragePath: '/some/path',
      );

      final cleared = settings.copyWith(clearExternalStoragePath: true);
      expect(cleared.darkMediaViewer, isTrue);
      expect(cleared.externalStoragePath, isNull);
    });
  });
}
