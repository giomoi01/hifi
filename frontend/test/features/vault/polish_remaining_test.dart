import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/media_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/database_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:hifi/domain/models/vault_session_mode.dart';
import 'package:hifi/ui/features/document_viewer/utils/office_ooxml_parser.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

class _InMemoryItemsDb implements Database {
  final Map<String, Map<String, Object?>> rows = {};

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final id = values['id'] as String;
    rows[id] = Map<String, Object?>.from(values);
    return 1;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    if (where == 'id = ?' && whereArgs != null && whereArgs.isNotEmpty) {
      final id = whereArgs.first as String;
      final existing = rows[id];
      if (existing != null) {
        existing.addAll(values);
        return 1;
      }
    }
    return 0;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    var list = rows.values.map((r) => Map<String, Object?>.from(r)).toList();
    if (where == 'content_hash = ? AND folder_id = ?' &&
        whereArgs != null &&
        whereArgs.length == 2) {
      list = list
          .where(
            (r) =>
                r['content_hash'] == whereArgs[0] &&
                r['folder_id'] == whereArgs[1],
          )
          .toList();
    } else if (where == 'folder_id = ? AND content_hash = ?' &&
        whereArgs != null &&
        whereArgs.length == 2) {
      list = list
          .where(
            (r) =>
                r['folder_id'] == whereArgs[0] &&
                r['content_hash'] == whereArgs[1],
          )
          .toList();
    } else if (where == 'folder_id = ?' &&
        whereArgs != null &&
        whereArgs.isNotEmpty) {
      list = list.where((r) => r['folder_id'] == whereArgs.first).toList();
    }
    if (limit != null && list.length > limit) {
      list = list.sublist(0, limit);
    }
    return list;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDbService extends DatabaseService {
  _FakeDbService(this._db);
  final _InMemoryItemsDb _db;

  @override
  Database get database => _db;
}

Uint8List _zipEntries(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('OfficeOoxmlParser', () {
    test('parseDocx extracts paragraphs, tables, and decodes entities safely', () {
      final docxBytes = _zipEntries({
        'word/document.xml': '''
<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>Hello &amp;lt;World&amp;gt;</w:t></w:r></w:p>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:t>Col1</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Col2</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>B</w:t></w:r></w:p></w:tc>
      </w:tr>
    </w:tbl>
  </w:body>
</w:document>
''',
      });

      final parsed = OfficeOoxmlParser.parseDocx(docxBytes);
      expect(parsed, isNotNull);
      expect(parsed!.paragraphs.length, 3);
      expect(parsed.paragraphs[0], 'Hello &lt;World&gt;');
      expect(parsed.paragraphs[1], 'Col1  |  Col2');
      expect(parsed.paragraphs[2], 'A  |  B');
    });

    test('parseXlsx sorts sheets numerically and reads shared/inline strings', () {
      final xlsxBytes = _zipEntries({
        'xl/sharedStrings.xml': '''
<sst><si><t>Header</t></si><si><t>Value</t></si></sst>
''',
        'xl/worksheets/sheet10.xml': '''
<worksheet><sheetData><row><c t="inlineStr"><is><t>Ten</t></is></c></row></sheetData></worksheet>
''',
        'xl/worksheets/sheet2.xml': '''
<worksheet><sheetData><row><c t="s"><v>0</v></c><c t="s"><v>1</v></c></row></sheetData></worksheet>
''',
      });

      final workbook = OfficeOoxmlParser.parseXlsx(xlsxBytes);
      expect(workbook, isNotNull);
      expect(workbook!.sheets.length, 2);
      expect(workbook.sheets[0].name, 'Sheet 1');
      expect(workbook.sheets[0].rows.first, ['Header', 'Value']);
      expect(workbook.sheets[1].name, 'Sheet 2');
      expect(workbook.sheets[1].rows.first, ['Ten']);
    });
  });

  group('MediaRepository polish features', () {
    late Directory tempRoot;
    late StorageService storage;
    late _InMemoryItemsDb db;
    late CryptoService crypto;
    late Uint8List masterKey;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('hifi_polish_test_');
      storage = StorageService(vaultPathOverride: tempRoot.path);
      db = _InMemoryItemsDb();
      crypto = CryptoService();
      masterKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('isolates decoy mode encrypted files into decoy directory', () async {
      final repo = MediaRepository(
        databaseService: _FakeDbService(db),
        cryptoService: crypto,
        storageService: storage,
        sessionModeProvider: () => VaultSessionMode.decoy,
      );
      final src = File(p.join(tempRoot.path, 'secret.txt'));
      await src.writeAsString('decoy content');

      final item = await repo.importFile(
        sourcePath: src.path,
        folderId: 'sys_doc',
        type: VaultItemType.document,
        masterKey: masterKey,
      );

      final decoyFile = File(
        p.join(tempRoot.path, StorageService.decoyFolderName, item.encryptedFileName),
      );
      final mainFile = File(
        p.join(tempRoot.path, item.encryptedFileName),
      );
      expect(await decoyFile.exists(), isTrue);
      expect(await mainFile.exists(), isFalse);
    });

    test('updateDocumentTextBytes re-encrypts content and updates metadata', () async {
      final repo = MediaRepository(
        databaseService: _FakeDbService(db),
        cryptoService: crypto,
        storageService: storage,
      );
      final src = File(p.join(tempRoot.path, 'note.txt'));
      await src.writeAsString('old text');

      final item = await repo.importFile(
        sourcePath: src.path,
        folderId: 'sys_doc',
        type: VaultItemType.document,
        masterKey: masterKey,
      );

      final newBytes = Uint8List.fromList(utf8.encode('updated secret text'));
      final updated = await repo.updateDocumentTextBytes(
        item: item,
        plainBytes: newBytes,
        masterKey: masterKey,
      );

      expect(updated.sizeBytes, newBytes.length);
      expect(updated.contentHash, isNot(equals(item.contentHash)));
      final decrypted = await repo.decryptItemBytes(
        item: updated,
        masterKey: masterKey,
      );
      expect(utf8.decode(decrypted), 'updated secret text');
    });

    test('importFilesBatch skips duplicates and honors cancellation', () async {
      final repo = MediaRepository(
        databaseService: _FakeDbService(db),
        cryptoService: crypto,
        storageService: storage,
      );
      final fileA = File(p.join(tempRoot.path, 'a.txt'))..writeAsStringSync('same');
      final fileADup = File(p.join(tempRoot.path, 'a_copy.txt'))
        ..writeAsStringSync('same');
      final fileDistinct = File(p.join(tempRoot.path, 'c.txt'))
        ..writeAsStringSync('distinct');
      final fileB = File(p.join(tempRoot.path, 'b.txt'))..writeAsStringSync('diff');

      final dedupResult = await repo.importFilesBatch(
        paths: [fileA.path, fileADup.path, fileDistinct.path],
        folderId: 'sys_doc',
        type: VaultItemType.document,
        masterKey: masterKey,
      );
      expect(dedupResult.importedCount, 2);
      expect(dedupResult.skippedDuplicateCount, 1);
      expect(dedupResult.cancelled, isFalse);

      var calls = 0;
      final cancelResult = await repo.importFilesBatch(
        paths: [fileB.path],
        folderId: 'sys_doc',
        type: VaultItemType.document,
        masterKey: masterKey,
        isCancelled: () {
          calls++;
          return true;
        },
      );
      expect(calls, 1);
      expect(cancelResult.importedCount, 0);
      expect(cancelResult.cancelled, isTrue);
    });
  });
}
