import 'package:uuid/uuid.dart';

import '../../domain/models/vault_folder.dart';
import '../services/database_service.dart';

/// Repository for managing vault folders in SQLCipher.
class FolderRepository {
  final DatabaseService _databaseService;
  final Uuid _uuid;

  FolderRepository({
    required this._databaseService,
    Uuid? uuid,
  })  : _uuid = uuid ?? const Uuid();

  /// Returns all folders with combined item counts from `items` and `notes`.
  Future<List<VaultFolder>> getAllFolders() async {
    final rows = await _databaseService.database.rawQuery('''
      SELECT f.id, f.name, f.type, f.is_system, f.created_at,
        (SELECT COUNT(*) FROM items i WHERE i.folder_id = f.id) +
        (SELECT COUNT(*) FROM notes n WHERE n.folder_id = f.id) AS item_count
      FROM folders f
      ORDER BY f.is_system DESC, f.created_at ASC
    ''');
    return rows.map(VaultFolder.fromMap).toList();
  }

  /// Creates a new custom folder with [name].
  Future<VaultFolder> createCustomFolder(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Folder name cannot be empty.');
    }
    final folder = VaultFolder(
      id: _uuid.v4(),
      name: trimmed,
      type: 'custom',
      isSystem: false,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _databaseService.database.insert('folders', folder.toMap());
    return folder;
  }

  /// Renames an existing folder identified by [id].
  Future<void> renameFolder(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Folder name cannot be empty.');
    }
    await _databaseService.database.update(
      'folders',
      {'name': trimmed},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Deletes a custom folder by [id]; refuses to delete system folders.
  Future<void> deleteCustomFolder(String id) async {
    final rows = await _databaseService.database.query(
      'folders',
      columns: ['is_system'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    if ((rows.first['is_system'] as int) == 1) {
      throw StateError('System folders cannot be deleted.');
    }
    await _databaseService.database.delete(
      'folders',
      where: 'id = ? AND is_system = 0',
      whereArgs: [id],
    );
  }
}
