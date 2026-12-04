/// Supported encrypted media/file types inside the vault.
enum VaultItemType { image, video, document }

/// Represents an encrypted file item stored in a vault folder.
class VaultItem {
  final String id;
  final String folderId;
  final VaultItemType type;
  final String originalName;
  final String encryptedFileName;
  final int sizeBytes;
  final String mimeType;
  final int? durationMs;
  final int createdAt;

  const VaultItem({
    required this.id,
    required this.folderId,
    required this.type,
    required this.originalName,
    required this.encryptedFileName,
    required this.sizeBytes,
    required this.mimeType,
    this.durationMs,
    required this.createdAt,
  });

  /// Creates a [VaultItem] from a SQLite row map.
  factory VaultItem.fromMap(Map<String, dynamic> map) {
    return VaultItem(
      id: map['id'] as String,
      folderId: map['folder_id'] as String,
      type: VaultItemType.values.byName(map['type'] as String),
      originalName: map['original_name'] as String,
      encryptedFileName: map['encrypted_file_name'] as String,
      sizeBytes: map['size_bytes'] as int,
      mimeType: map['mime_type'] as String,
      durationMs: map['duration_ms'] as int?,
      createdAt: map['created_at'] as int,
    );
  }

  /// Converts this item to a SQLite row map for the `items` table.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'folder_id': folderId,
      'type': type.name,
      'original_name': originalName,
      'encrypted_file_name': encryptedFileName,
      'size_bytes': sizeBytes,
      'mime_type': mimeType,
      'duration_ms': durationMs,
      'created_at': createdAt,
    };
  }

  /// Returns a copy of this item with the given fields replaced.
  VaultItem copyWith({
    String? id,
    String? folderId,
    VaultItemType? type,
    String? originalName,
    String? encryptedFileName,
    int? sizeBytes,
    String? mimeType,
    int? durationMs,
    bool clearDurationMs = false,
    int? createdAt,
  }) {
    return VaultItem(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      type: type ?? this.type,
      originalName: originalName ?? this.originalName,
      encryptedFileName: encryptedFileName ?? this.encryptedFileName,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mimeType: mimeType ?? this.mimeType,
      durationMs: clearDurationMs ? null : (durationMs ?? this.durationMs),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VaultItem &&
        other.id == id &&
        other.folderId == folderId &&
        other.type == type &&
        other.originalName == originalName &&
        other.encryptedFileName == encryptedFileName &&
        other.sizeBytes == sizeBytes &&
        other.mimeType == mimeType &&
        other.durationMs == durationMs &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        folderId,
        type,
        originalName,
        encryptedFileName,
        sizeBytes,
        mimeType,
        durationMs,
        createdAt,
      );
}
