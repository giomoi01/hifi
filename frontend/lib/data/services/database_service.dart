import 'package:sqflite_sqlcipher/sqflite.dart';

/// Function signature for opening an encrypted SQLite database.
///
/// Allows injecting an in-memory or mock database opener in unit tests.
typedef DatabaseOpener = Future<Database> Function(
  String path, {
  String? password,
  int? version,
  OnDatabaseConfigureFn? onConfigure,
  OnDatabaseCreateFn? onCreate,
  OnDatabaseVersionChangeFn? onUpgrade,
});

/// Manages the lifecycle and schema of the SQLCipher encrypted database.
class DatabaseService {
  static const int _schemaVersion = 4;

  static const List<({String id, String name, String type})> _systemFolders = [
    (id: 'sys_image', name: 'Ảnh', type: 'system_image'),
    (id: 'sys_video', name: 'Video', type: 'system_video'),
    (id: 'sys_document', name: 'Tài liệu', type: 'system_document'),
    (id: 'sys_note', name: 'Ghi chú bí mật', type: 'system_note'),
  ];

  final DatabaseOpener _opener;
  Database? _database;

  DatabaseService({DatabaseOpener? opener}) : _opener = opener ?? openDatabase;

  /// Whether a database connection is currently open.
  bool get isOpen => _database?.isOpen ?? false;

  /// Returns the active [Database] instance or throws [StateError] if closed.
  Database get database {
    final db = _database;
    if (db == null || !db.isOpen) {
      throw StateError('Database is not open. Call open() first.');
    }
    return db;
  }

  /// Opens the SQLCipher database at [dbPath] using [password].
  Future<void> open(String dbPath, String password) async {
    if (isOpen) {
      await close();
    }

    _database = await _opener(
      dbPath,
      password: password,
      version: _schemaVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Closes the active database connection if open.
  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  /// Re-encrypts the open SQLCipher database with [newPassword].
  Future<void> rekey(String newPassword) async {
    final escaped = newPassword.replaceAll("'", "''");
    await database.rawQuery("PRAGMA rekey = '$escaped'");
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createTables(db);
    await _seedSystemFolders(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE items ADD COLUMN source_uri TEXT');
      await db.execute(
        'ALTER TABLE items ADD COLUMN source_relative_path TEXT',
      );
      await db.execute('ALTER TABLE items ADD COLUMN source_album TEXT');
      await db.execute(
        'ALTER TABLE items ADD COLUMN original_created_at INTEGER',
      );
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE items ADD COLUMN cipher_mode TEXT');
      await db.execute(
        "UPDATE items SET cipher_mode = 'ctr' WHERE type = 'video' AND cipher_mode IS NULL",
      );
      await db.execute(
        "UPDATE items SET cipher_mode = 'gcm' WHERE type != 'video' AND cipher_mode IS NULL",
      );
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE items ADD COLUMN content_hash TEXT');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_items_hash ON items (content_hash)',
      );
    }
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE folders (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        is_system INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE items (
        id TEXT PRIMARY KEY,
        folder_id TEXT NOT NULL,
        type TEXT NOT NULL,
        original_name TEXT NOT NULL,
        encrypted_file_name TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        mime_type TEXT NOT NULL,
        duration_ms INTEGER,
        created_at INTEGER NOT NULL,
        source_uri TEXT,
        source_relative_path TEXT,
        source_album TEXT,
        original_created_at INTEGER,
        cipher_mode TEXT,
        content_hash TEXT,
        FOREIGN KEY (folder_id) REFERENCES folders (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        folder_id TEXT NOT NULL,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (folder_id) REFERENCES folders (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('CREATE INDEX idx_items_folder ON items (folder_id)');
    await db.execute('CREATE INDEX idx_items_hash ON items (content_hash)');
    await db.execute('CREATE INDEX idx_notes_folder ON notes (folder_id)');
  }

  Future<void> _seedSystemFolders(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final folder in _systemFolders) {
      await db.insert('folders', {
        'id': folder.id,
        'name': folder.name,
        'type': folder.type,
        'is_system': 1,
        'created_at': now,
      });
    }
  }
}
