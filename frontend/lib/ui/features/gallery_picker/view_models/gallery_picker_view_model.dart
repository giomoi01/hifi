import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../../data/services/native_media_service.dart';
import '../../../../domain/models/vault_item.dart';

/// Result returned when the user confirms hiding selected items from the gallery.
class GalleryPickerSelection {
  final List<GalleryMediaEntry> entries;
  final bool deleteOriginals;

  const GalleryPickerSelection({
    required this.entries,
    required this.deleteOriginals,
  });
}

/// ViewModel managing native gallery permissions, album filtering, pagination, and multi-select.
class GalleryPickerViewModel extends ChangeNotifier {
  static const int _pageSize = 60;
  static const int _maxCachedThumbnails = 150;

  final NativeMediaPort _nativeMediaService;
  final VaultItemType mediaType;

  final List<GalleryAlbum> _albums = [];
  final List<GalleryMediaEntry> _items = [];
  final LinkedHashMap<String, GalleryMediaEntry> _selectedEntries =
      LinkedHashMap<String, GalleryMediaEntry>();
  final LinkedHashMap<String, Uint8List> _thumbnails =
      LinkedHashMap<String, Uint8List>();
  final Set<String> _loadingThumbUris = <String>{};

  bool _hasPermission = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _deleteOriginals = true;
  String? _selectedAlbumId;
  String? _errorMessage;

  GalleryPickerViewModel({
    required this._nativeMediaService,
    required this.mediaType,
  });

  List<GalleryAlbum> get albums => List.unmodifiable(_albums);
  bool get deleteOriginals => _deleteOriginals;
  String? get errorMessage => _errorMessage;
  bool get hasMore => _hasMore;
  bool get hasPermission => _hasPermission;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  List<GalleryMediaEntry> get items => List.unmodifiable(_items);
  String? get selectedAlbumId => _selectedAlbumId;
  int get selectedCount => _selectedEntries.length;

  /// Builds the confirmed [GalleryPickerSelection] preserving selection order across albums.
  GalleryPickerSelection buildSelection() {
    return GalleryPickerSelection(
      entries: _selectedEntries.values.toList(),
      deleteOriginals: _deleteOriginals,
    );
  }

  /// Requests and caches a compressed thumbnail for [uri].
  Future<void> ensureThumbnail(String uri) async {
    if (_thumbnails.containsKey(uri) || _loadingThumbUris.contains(uri)) return;
    _loadingThumbUris.add(uri);
    try {
      final bytes = await _nativeMediaService.loadGalleryThumbnail(uri);
      if (bytes != null && bytes.isNotEmpty) {
        if (_thumbnails.length >= _maxCachedThumbnails) {
          _thumbnails.remove(_thumbnails.keys.first);
        }
        _thumbnails[uri] = bytes;
        notifyListeners();
      }
    } catch (_) {
      // Skip unreadable thumbnail silently.
    } finally {
      _loadingThumbUris.remove(uri);
    }
  }

  /// Requests permission and loads albums + the first page of media.
  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final granted = await AutoLockGuard.runWithoutAutoLock(
        () => _nativeMediaService.requestMediaPermission(mediaType.name),
      );
      _hasPermission = granted;
      if (!granted) {
        _isLoading = false;
        notifyListeners();
        return;
      }
      final fetchedAlbums = await _nativeMediaService.listGalleryAlbums(
        mediaType.name,
      );
      _albums
        ..clear()
        ..addAll(fetchedAlbums);
      await _loadFirstPage();
    } catch (e) {
      _errorMessage = 'Không thể tải thư viện: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  bool isSelected(String uri) => _selectedEntries.containsKey(uri);

  /// Loads the next page of media if available.
  Future<void> loadMore() async {
    if (!_hasPermission || _isLoading || _isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    notifyListeners();
    try {
      final page = await _nativeMediaService.listGalleryMedia(
        type: mediaType.name,
        albumId: _selectedAlbumId,
        limit: _pageSize,
        offset: _items.length,
      );
      _items.addAll(page);
      _hasMore = page.length >= _pageSize;
    } catch (_) {
      _hasMore = false;
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// Switches the active album filter (`null` = All) and reloads items.
  Future<void> selectAlbum(String? albumId) async {
    if (_selectedAlbumId == albumId) return;
    _selectedAlbumId = albumId;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _loadFirstPage();
    } catch (e) {
      _errorMessage = 'Không thể tải album: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Toggles whether originals are deleted after vault encryption.
  void setDeleteOriginals(bool value) {
    if (_deleteOriginals == value) return;
    _deleteOriginals = value;
    notifyListeners();
  }

  Uint8List? thumbnailFor(String uri) => _thumbnails[uri];

  /// Toggles selection state of [uri].
  void toggleSelection(String uri) {
    if (_selectedEntries.remove(uri) == null) {
      final match = _items.where((item) => item.uri == uri).firstOrNull;
      if (match != null) {
        _selectedEntries[uri] = match;
      }
    }
    notifyListeners();
  }

  Future<void> _loadFirstPage() async {
    final page = await _nativeMediaService.listGalleryMedia(
      type: mediaType.name,
      albumId: _selectedAlbumId,
      limit: _pageSize,
      offset: 0,
    );
    _items
      ..clear()
      ..addAll(page);
    _hasMore = page.length >= _pageSize;
  }
}
