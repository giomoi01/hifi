import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('StorageService', () {
    late Directory tempRoot;
    late String vaultPath;
    late StorageService storage;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('hifi_storage_test_');
      vaultPath = p.join(tempRoot.path, 'vault_dir');
      storage = StorageService(vaultPathOverride: vaultPath);
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('ensureVaultDirectory creates directory if missing', () async {
      expect(await Directory(vaultPath).exists(), isFalse);

      final dir = await storage.ensureVaultDirectory();

      expect(dir.path, vaultPath);
      expect(await dir.exists(), isTrue);
    });

    test('writeEncryptedBytes and readEncryptedBytes round-trip bytes',
        () async {
      final payload = Uint8List.fromList([10, 20, 30, 40, 50]);

      final writtenFile = await storage.writeEncryptedBytes('item.enc', payload);
      final readBack = await storage.readEncryptedBytes('item.enc');

      expect(writtenFile.path, p.join(vaultPath, 'item.enc'));
      expect(readBack, equals(payload));
    });

    test('deleteEncryptedFile removes existing file and ignores missing file',
        () async {
      await storage.writeEncryptedBytes(
        'to_delete.enc',
        Uint8List.fromList([1, 2, 3]),
      );
      final path = await storage.getEncryptedFilePath('to_delete.enc');
      expect(await File(path).exists(), isTrue);

      await storage.deleteEncryptedFile('to_delete.enc');
      expect(await File(path).exists(), isFalse);

      await expectLater(
        storage.deleteEncryptedFile('non_existent.enc'),
        completes,
      );
    });

    test(
        'clearPickerTempCache removes files in systemTemp/file_picker and keeps outside files',
        () async {
      final tempFile = File(p.join(tempRoot.path, 'temp_pick.jpg'));
      final pickerSubDir = Directory(p.join(tempRoot.path, 'file_picker'));
      await pickerSubDir.create(recursive: true);
      final pickerFile = File(p.join(pickerSubDir.path, 'picker_copy.jpg'));
      await tempFile.writeAsBytes([1, 2, 3], flush: true);
      await pickerFile.writeAsBytes([4, 5, 6], flush: true);

      final outsideDir = await Directory.current.createTemp('.hifi_outside_');
      try {
        final outsideFile = File(p.join(outsideDir.path, 'original.jpg'));
        await outsideFile.writeAsBytes([7, 8, 9], flush: true);

        await storage.clearPickerTempCache([
          tempFile.path,
          pickerFile.path,
          outsideFile.path,
        ]);

        expect(await tempFile.exists(), isFalse);
        expect(await pickerFile.exists(), isFalse);
        expect(await outsideFile.exists(), isTrue);
      } finally {
        if (await outsideDir.exists()) {
          await outsideDir.delete(recursive: true);
        }
      }
    });
  });
}
