/// Represents an encrypted text note stored inside SQLCipher.
class VaultNote {
  final String id;
  final String folderId;
  final String title;
  final String content;
  final int updatedAt;
  final int createdAt;

  const VaultNote({
    required this.id,
    required this.folderId,
    required this.title,
    required this.content,
    required this.updatedAt,
    required this.createdAt,
  });

  /// Creates a [VaultNote] from a SQLite row map.
  factory VaultNote.fromMap(Map<String, dynamic> map) {
    return VaultNote(
      id: map['id'] as String,
      folderId: map['folder_id'] as String,
      title: map['title'] as String,
      content: map['content'] as String,
      updatedAt: map['updated_at'] as int,
      createdAt: map['created_at'] as int,
    );
  }

  /// Converts this note to a SQLite row map for the `notes` table.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'folder_id': folderId,
      'title': title,
      'content': content,
      'updated_at': updatedAt,
      'created_at': createdAt,
    };
  }

  /// Returns a copy of this note with the given fields replaced.
  VaultNote copyWith({
    String? id,
    String? folderId,
    String? title,
    String? content,
    int? updatedAt,
    int? createdAt,
  }) {
    return VaultNote(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      title: title ?? this.title,
      content: content ?? this.content,
      updatedAt: updatedAt ?? this.updatedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VaultNote &&
        other.id == id &&
        other.folderId == folderId &&
        other.title == title &&
        other.content == content &&
        other.updatedAt == updatedAt &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, folderId, title, content, updatedAt, createdAt);
}
