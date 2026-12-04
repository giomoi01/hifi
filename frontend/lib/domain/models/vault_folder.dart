/// Represents a folder inside the encrypted vault.
class VaultFolder {
  final String id;
  final String name;
  final String type;
  final bool isSystem;
  final int createdAt;
  final int itemCount;

  const VaultFolder({
    required this.id,
    required this.name,
    required this.type,
    required this.isSystem,
    required this.createdAt,
    this.itemCount = 0,
  });

  /// Creates a [VaultFolder] from a SQLite row map.
  factory VaultFolder.fromMap(Map<String, dynamic> map) {
    final rawSystem = map['is_system'];
    final isSystem = rawSystem is bool ? rawSystem : (rawSystem as int) == 1;

    return VaultFolder(
      id: map['id'] as String,
      name: map['name'] as String,
      type: map['type'] as String,
      isSystem: isSystem,
      createdAt: map['created_at'] as int,
      itemCount: (map['item_count'] as int?) ?? 0,
    );
  }

  /// Converts this folder to a SQLite row map for the `folders` table.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'type': type,
      'is_system': isSystem ? 1 : 0,
      'created_at': createdAt,
    };
  }

  /// Returns a copy of this folder with the given fields replaced.
  VaultFolder copyWith({
    String? id,
    String? name,
    String? type,
    bool? isSystem,
    int? createdAt,
    int? itemCount,
  }) {
    return VaultFolder(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      isSystem: isSystem ?? this.isSystem,
      createdAt: createdAt ?? this.createdAt,
      itemCount: itemCount ?? this.itemCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VaultFolder &&
        other.id == id &&
        other.name == name &&
        other.type == type &&
        other.isSystem == isSystem &&
        other.createdAt == createdAt &&
        other.itemCount == itemCount;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, type, isSystem, createdAt, itemCount);
}
