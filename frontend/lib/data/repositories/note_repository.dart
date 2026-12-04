import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../domain/models/vault_note.dart';
import '../services/database_service.dart';

/// Repository for CRUD operations on encrypted notes stored in SQLCipher.
class NoteRepository {
  final DatabaseService _databaseService;

  NoteRepository({required this._databaseService});

  /// Returns all notes belonging to [folderId] ordered by last update descending.
  Future<List<VaultNote>> getNotesByFolder(String folderId) async {
    final rows = await _databaseService.database.query(
      'notes',
      where: 'folder_id = ?',
      whereArgs: [folderId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(VaultNote.fromMap).toList();
  }

  /// Returns a single note by [id], or `null` if not found.
  Future<VaultNote?> getNoteById(String id) async {
    final rows = await _databaseService.database.query(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return VaultNote.fromMap(rows.first);
  }

  /// Inserts or updates [note] in the `notes` table.
  Future<void> saveNote(VaultNote note) async {
    await _databaseService.database.insert(
      'notes',
      note.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Deletes the note identified by [id].
  Future<void> deleteNote(String id) async {
    await _databaseService.database.delete(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
