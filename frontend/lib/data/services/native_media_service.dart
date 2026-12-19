import 'package:flutter/services.dart';

/// Result of an OS-level request to delete original files after vault encryption.
enum OriginalDeleteStatus {
  deleted,
  userCancelled,
  partial,
  failed,
}

/// Album metadata returned by the native media gallery.
class GalleryAlbum {
  final String id;
  final String name;
  final int count;

  const GalleryAlbum({
    required this.id,
    required this.name,
    required this.count,
  });

  factory GalleryAlbum.fromMap(Map<Object?, Object?> map) {
    return GalleryAlbum(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Album',
      count: (map['count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Media item metadata queried from Android MediaStore or iOS PhotoKit.
class GalleryMediaEntry {
  final String uri;
  final String displayName;
  final String mimeType;
  final int sizeBytes;
  final int? durationMs;
  final String? relativePath;
  final String? albumName;
  final int? dateTaken;

  const GalleryMediaEntry({
    required this.uri,
    required this.displayName,
    required this.mimeType,
    required this.sizeBytes,
    this.durationMs,
    this.relativePath,
    this.albumName,
    this.dateTaken,
  });

  factory GalleryMediaEntry.fromMap(Map<Object?, Object?> map) {
    return GalleryMediaEntry(
      uri: (map['uri'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'media',
      mimeType: (map['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt(),
      relativePath: map['relativePath'] as String?,
      albumName: map['albumName'] as String?,
      dateTaken: (map['dateTaken'] as num?)?.toInt(),
    );
  }
}

/// Document item returned from Android SAF (`ACTION_OPEN_DOCUMENT`).
class SafDocumentEntry {
  final String tempPath;
  final String uri;
  final String displayName;
  final String mimeType;
  final int sizeBytes;
  final String? relativePath;
  final bool canDelete;

  const SafDocumentEntry({
    required this.tempPath,
    required this.uri,
    required this.displayName,
    required this.mimeType,
    required this.sizeBytes,
    this.relativePath,
    this.canDelete = false,
  });

  factory SafDocumentEntry.fromMap(Map<Object?, Object?> map) {
    return SafDocumentEntry(
      tempPath: (map['tempPath'] as String?) ?? '',
      uri: (map['uri'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'document',
      mimeType: (map['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      relativePath: map['relativePath'] as String?,
      canDelete: (map['canDelete'] as bool?) ?? false,
    );
  }
}

/// Port for native gallery queries, SAF picking, original deletion, and unhide restore.
abstract class NativeMediaPort {
  Future<bool> requestMediaPermission(String type);
  Future<List<GalleryAlbum>> listGalleryAlbums(String type);
  Future<List<GalleryMediaEntry>> listGalleryMedia({
    required String type,
    String? albumId,
    int limit = 60,
    int offset = 0,
  });
  Future<Uint8List?> loadGalleryThumbnail(String uri, {int size = 256});
  Future<String> copyUriToTemp(String uri, {String? fileName});
  Future<List<SafDocumentEntry>> pickDocumentsWithSaf({bool allowMultiple = true});
  Future<OriginalDeleteStatus> deleteOriginalByUris(
    List<String> uris, {
    bool isDocument = false,
  });
  Future<String> restoreMediaToGallery({
    required String tempPlainPath,
    required String displayName,
    required String mimeType,
    required String type,
    String? relativePath,
    String? albumTitle,
    int? originalCreatedAt,
  });
  Future<int> renderPdfPageCount(String path);
  Future<Uint8List?> renderPdfPage(
    String path, {
    required int pageIndex,
    int targetWidth = 1080,
  });
  Future<List<SafDocumentEntry>> consumePendingSharedFiles();
}

/// MethodChannel implementation backed by `com.vn.hifi/media`.
class MethodChannelNativeMediaService implements NativeMediaPort {
  static const MethodChannel _channel = MethodChannel('com.vn.hifi/media');

  final MethodChannel _mediaChannel;

  const MethodChannelNativeMediaService({MethodChannel? channel})
      : _mediaChannel = channel ?? _channel;

  @override
  Future<bool> requestMediaPermission(String type) async {
    final status = await _mediaChannel.invokeMethod<String>(
      'requestMediaPermission',
      <String, Object>{'type': type},
    );
    return status == 'granted';
  }

  @override
  Future<List<GalleryAlbum>> listGalleryAlbums(String type) async {
    final raw = await _mediaChannel.invokeMethod<List<Object?>>(
      'listGalleryAlbums',
      <String, Object>{'type': type},
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(GalleryAlbum.fromMap)
        .toList();
  }

  @override
  Future<List<GalleryMediaEntry>> listGalleryMedia({
    required String type,
    String? albumId,
    int limit = 60,
    int offset = 0,
  }) async {
    final raw = await _mediaChannel.invokeMethod<List<Object?>>(
      'listGalleryMedia',
      <String, Object?>{
        'type': type,
        'albumId': albumId,
        'limit': limit,
        'offset': offset,
      },
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(GalleryMediaEntry.fromMap)
        .toList();
  }

  @override
  Future<Uint8List?> loadGalleryThumbnail(String uri, {int size = 256}) {
    return _mediaChannel.invokeMethod<Uint8List>(
      'loadGalleryThumbnail',
      <String, Object>{'uri': uri, 'size': size},
    );
  }

  @override
  Future<String> copyUriToTemp(String uri, {String? fileName}) async {
    final path = await _mediaChannel.invokeMethod<String>(
      'copyUriToTemp',
      <String, Object?>{'uri': uri, 'fileName': fileName},
    );
    if (path == null || path.isEmpty) {
      throw StateError('Failed to copy media URI to temp file.');
    }
    return path;
  }

  @override
  Future<List<SafDocumentEntry>> pickDocumentsWithSaf({
    bool allowMultiple = true,
  }) async {
    final raw = await _mediaChannel.invokeMethod<List<Object?>>(
      'pickDocumentsWithSaf',
      <String, Object>{'allowMultiple': allowMultiple},
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(SafDocumentEntry.fromMap)
        .toList();
  }

  @override
  Future<OriginalDeleteStatus> deleteOriginalByUris(
    List<String> uris, {
    bool isDocument = false,
  }) async {
    if (uris.isEmpty) return OriginalDeleteStatus.deleted;
    final status = await _mediaChannel.invokeMethod<String>(
      'deleteOriginalByUris',
      <String, Object>{'uris': uris, 'isDocument': isDocument},
    );
    return switch (status) {
      'deleted' => OriginalDeleteStatus.deleted,
      'userCancelled' => OriginalDeleteStatus.userCancelled,
      'partial' => OriginalDeleteStatus.partial,
      _ => OriginalDeleteStatus.failed,
    };
  }

  @override
  Future<String> restoreMediaToGallery({
    required String tempPlainPath,
    required String displayName,
    required String mimeType,
    required String type,
    String? relativePath,
    String? albumTitle,
    int? originalCreatedAt,
  }) async {
    final restored = await _mediaChannel.invokeMethod<String>(
      'restoreMediaToGallery',
      <String, Object?>{
        'tempPlainPath': tempPlainPath,
        'displayName': displayName,
        'mimeType': mimeType,
        'type': type,
        'relativePath': relativePath,
        'albumTitle': albumTitle,
        'originalCreatedAt': originalCreatedAt,
      },
    );
    return restored ?? displayName;
  }

  @override
  Future<int> renderPdfPageCount(String path) async {
    final count = await _mediaChannel.invokeMethod<int>(
      'renderPdfPageCount',
      <String, Object>{'path': path},
    );
    return count ?? 0;
  }

  @override
  Future<Uint8List?> renderPdfPage(
    String path, {
    required int pageIndex,
    int targetWidth = 1080,
  }) {
    return _mediaChannel.invokeMethod<Uint8List>(
      'renderPdfPage',
      <String, Object>{
        'path': path,
        'pageIndex': pageIndex,
        'targetWidth': targetWidth,
      },
    );
  }

  @override
  Future<List<SafDocumentEntry>> consumePendingSharedFiles() async {
    try {
      final raw = await _mediaChannel.invokeMethod<List<Object?>>(
        'consumePendingSharedFiles',
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(SafDocumentEntry.fromMap)
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }
}
