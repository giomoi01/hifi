import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/services/native_media_service.dart';
import '../../../../domain/models/vault_folder.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../../domain/models/vault_note.dart';

/// ViewModel managing items or notes inside a single [VaultFolder].
class FolderDetailViewModel extends ChangeNotifier {
  static const int _maxCachedThumbnails = 80;
  static const int _maxConcurrentThumbnails = 3;

  final FolderRepository _folderRepository;
  final MediaRepository _mediaRepository;
  final NoteRepository _noteRepository;
  final AuthRepository _authRepository;

  VaultFolder _folder;
  List<VaultItem> _items = const [];
  List<VaultNote> _notes = const [];
  List<VaultFolder> _moveTargets = const [];
  final Set<String> _selectedIds = <String>{};
  final LinkedHashMap<String, Uint8List> _thumbnails =
      LinkedHashMap<String, Uint8List>();
  final Set<String> _loadingThumbnails = {};
  final Set<String> _failedThumbnails = {};
  bool _isSelectionMode = false;
  bool _isLoading = false;
  bool _isBusy = false;
  bool _cancelRequested = false;
  bool _disposed = false;
  double? _progress;
  String? _progressText;
  String? _errorMessage;

  FolderDetailViewModel({
    required this._folder,
    required this._folderRepository,
    required this._mediaRepository,
    required this._noteRepository,
    required this._authRepository,
  });

  /// Current folder metadata.
  VaultFolder get folder => _folder;

  /// Unmodifiable list of media/document items in this folder.
  List<VaultItem> get items => List.unmodifiable(_items);

  /// Unmodifiable list of notes in this folder (when [isNoteFolder] is true).
  List<VaultNote> get notes => List.unmodifiable(_notes);

  /// Available destination folders for moving media items.
  List<VaultFolder> get moveTargets => List.unmodifiable(_moveTargets);

  /// Currently selected item or note IDs.
  Set<String> get selectedIds => Set.unmodifiable(_selectedIds);

  /// Whether multi-selection mode is active.
  bool get isSelectionMode => _isSelectionMode;

  /// Whether folder content is currently loading.
  bool get isLoading => _isLoading;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Determinate progress `[0..1]` for multi-file operations, or `null` if indeterminate.
  double? get progress => _progress;

  /// Human-readable progress status (e.g., `"Đang ẩn 2/10 (20%)"`).
  String? get progressText => _progressText;

  /// Whether an import, delete, move, or export operation is running.
  bool get isBusy => _isBusy;

  /// Whether the user requested cancelling the active batch operation.
  bool get isCancelling => _cancelRequested;

  /// Requests graceful cancellation of the active multi-file batch operation.
  void cancelOperation() {
    if (!_isBusy || _cancelRequested) return;
    _cancelRequested = true;
    _progressText = 'Đang hủy...';
    _notifySafely();
  }

  /// Whether this folder stores secret text notes instead of encrypted files.
  bool get isNoteFolder =>
      _folder.type == 'note' || _folder.type == 'system_note';

  /// Returns cached decrypted thumbnail bytes for [itemId], or `null` if not loaded.
  Uint8List? thumbnailFor(String itemId) {
    final existing = _thumbnails.remove(itemId);
    if (existing != null) {
      _thumbnails[itemId] = existing;
    }
    return existing;
  }

  /// Decrypts and caches thumbnail bytes in RAM for an image or video [item].
  Future<void> loadThumbnail(VaultItem item) async {
    if (_disposed ||
        item.type == VaultItemType.document ||
        _thumbnails.containsKey(item.id) ||
        _loadingThumbnails.contains(item.id) ||
        _failedThumbnails.contains(item.id) ||
        _loadingThumbnails.length >= _maxConcurrentThumbnails) {
      return;
    }
    final masterKey = _authRepository.activeMasterKey;
    if (masterKey == null) return;

    _loadingThumbnails.add(item.id);
    try {
      final bytes = await _mediaRepository.decryptThumbnailBytes(
        item: item,
        masterKey: masterKey,
      );
      if (!_disposed) {
        if (bytes != null) {
          if (_thumbnails.length >= _maxCachedThumbnails) {
            _thumbnails.remove(_thumbnails.keys.first);
          }
          _thumbnails[item.id] = bytes;
        } else {
          _failedThumbnails.add(item.id);
        }
      }
    } catch (e) {
      _failedThumbnails.add(item.id);
      debugPrint('Failed to load thumbnail for ${item.id}: $e');
    } finally {
      _loadingThumbnails.remove(item.id);
      _notifySafely();
    }
  }

  /// Loads items or notes for [_folder] and refreshes available move targets.
  Future<void> loadContent() async {
    _isLoading = true;
    _errorMessage = null;
    _notifySafely();
    try {
      await _fetchFolderData();
    } catch (e) {
      _errorMessage = 'Không thể tải nội dung thư mục: $e';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// Toggles multi-selection mode, clearing selected IDs when turning off.
  void toggleSelectionMode() {
    _isSelectionMode = !_isSelectionMode;
    if (!_isSelectionMode) {
      _selectedIds.clear();
    }
    notifyListeners();
  }

  /// Toggles selection state for [id] and enters selection mode if needed.
  void toggleSelect(String id) {
    if (!_isSelectionMode) {
      _isSelectionMode = true;
    }
    if (!_selectedIds.remove(id)) {
      _selectedIds.add(id);
    }
    notifyListeners();
  }

  /// Selects all items or notes currently loaded in this folder.
  void selectAll() {
    _isSelectionMode = true;
    _selectedIds
      ..clear()
      ..addAll(
        isNoteFolder
            ? _notes.map((note) => note.id)
            : _items.map((item) => item.id),
      );
    notifyListeners();
  }

  /// Clears all selected IDs and exits multi-selection mode.
  void clearSelection() {
    _selectedIds.clear();
    _isSelectionMode = false;
    notifyListeners();
  }

  /// Encrypts and imports files at [paths] into this folder with duplicate skipping.
  Future<int> importFiles(List<String> paths, VaultItemType type) async {
    if (_isBusy || paths.isEmpty || isNoteFolder) return 0;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return 0;

    _setBusy(true);
    var imported = 0;
    try {
      final result = await _mediaRepository.importFilesBatch(
        paths: paths,
        folderId: _folder.id,
        type: type,
        masterKey: masterKey,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      imported = result.importedCount;
      await _fetchFolderData();
    } catch (e) {
      _errorMessage = 'Lỗi khi nhập tệp: $e';
      if (imported > 0) await _fetchFolderData();
    } finally {
      _setBusy(false);
    }
    return imported;
  }

  /// Hides [entries] from the native gallery and optionally deletes originals.
  Future<HideBatchResult?> hideGalleryEntries(
    List<GalleryMediaEntry> entries,
    VaultItemType type, {
    bool deleteOriginals = true,
  }) async {
    if (_isBusy || entries.isEmpty || isNoteFolder) return null;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;

    _setBusy(true);
    try {
      final result = await _mediaRepository.hideGalleryEntries(
        entries: entries,
        folderId: _folder.id,
        type: type,
        masterKey: masterKey,
        deleteOriginals: deleteOriginals,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      await _fetchFolderData();
      return result;
    } catch (e) {
      _errorMessage = 'Lỗi khi ẩn tệp: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Hides [entries] picked via SAF and deletes originals if supported.
  Future<HideBatchResult?> hideSafDocuments(
    List<SafDocumentEntry> entries, {
    bool deleteOriginals = true,
  }) async {
    if (_isBusy || entries.isEmpty || isNoteFolder) return null;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;

    _setBusy(true);
    try {
      final result = await _mediaRepository.hideSafDocuments(
        entries: entries,
        folderId: _folder.id,
        masterKey: masterKey,
        deleteOriginals: deleteOriginals,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      await _fetchFolderData();
      return result;
    } catch (e) {
      _errorMessage = 'Lỗi khi ẩn tài liệu: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Restores selected items to their original location (or [customDir]) and removes them from vault.
  Future<UnhideBatchResult?> unhideSelected({String? customDir}) async {
    if (_isBusy || _selectedIds.isEmpty || isNoteFolder) return null;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;

    _setBusy(true);
    try {
      final selectedItems =
          _items.where((item) => _selectedIds.contains(item.id)).toList();
      final result = await _mediaRepository.unhideItems(
        items: selectedItems,
        masterKey: masterKey,
        customDir: customDir,
        onProgress: (c, t) => _updateProgress('Đang bỏ ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      _clearSelectionState();
      return result;
    } catch (e) {
      _errorMessage = 'Không thể bỏ ẩn tệp: $e';
      return null;
    } finally {
      try {
        await _fetchFolderData();
      } catch (_) {}
      _setBusy(false);
    }
  }

  /// Permanently deletes all selected items or notes.
  Future<void> deleteSelected() async {
    if (_isBusy || _selectedIds.isEmpty) return;
    _setBusy(true);
    try {
      if (isNoteFolder) {
        for (final id in _selectedIds.toList()) {
          await _noteRepository.deleteNote(id);
        }
      } else {
        await _mediaRepository.deleteItems(_selectedIds.toList());
      }
      _clearSelectionState();
      await _fetchFolderData();
    } catch (e) {
      _errorMessage = 'Không thể xóa mục đã chọn: $e';
    } finally {
      _setBusy(false);
    }
  }

  /// Moves all selected media items to [targetFolderId].
  Future<void> moveSelected(String targetFolderId) async {
    if (_isBusy || _selectedIds.isEmpty || isNoteFolder) return;
    _setBusy(true);
    try {
      await _mediaRepository.moveItems(
        itemIds: _selectedIds.toList(),
        targetFolderId: targetFolderId,
      );
      _clearSelectionState();
      await _fetchFolderData();
    } catch (e) {
      _errorMessage = 'Không thể di chuyển mục đã chọn: $e';
    } finally {
      _setBusy(false);
    }
  }

  /// Decrypts and exports selected media items into [destinationDir].
  Future<int> exportSelected(String destinationDir) async {
    if (_isBusy || _selectedIds.isEmpty || isNoteFolder) return 0;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return 0;

    _setBusy(true);
    var exported = 0;
    try {
      final selectedItems =
          _items.where((item) => _selectedIds.contains(item.id)).toList();
      for (var i = 0; i < selectedItems.length; i++) {
        if (_cancelRequested) break;
        _updateProgress('Đang xuất', i + 1, selectedItems.length);
        final item = selectedItems[i];
        final destPath = await _resolveUniqueDestPath(
          destinationDir,
          item.originalName,
        );
        await _mediaRepository.exportItemToPath(
          item: item,
          destPath: destPath,
          masterKey: masterKey,
        );
        exported++;
      }
      _clearSelectionState();
    } catch (e) {
      _errorMessage = 'Không thể xuất tệp: $e';
    } finally {
      _setBusy(false);
    }
    return exported;
  }

  Future<void> _fetchFolderData() async {
    if (isNoteFolder) {
      _notes = await _noteRepository.getNotesByFolder(_folder.id);
      _items = const [];
    } else {
      if (_folder.type == 'custom') {
        await _mediaRepository.repairMisclassifiedImagesInFolder(_folder.id);
      }
      _items = await _mediaRepository.getItemsByFolder(_folder.id);
      _notes = const [];
    }

    final allFolders = await _folderRepository.getAllFolders();
    for (final candidate in allFolders) {
      if (candidate.id == _folder.id) {
        _folder = candidate;
        break;
      }
    }
    _moveTargets = allFolders
        .where((f) => f.id != _folder.id && f.type != 'system_note')
        .toList();
    _pruneStaleThumbnails();
  }

  Future<String> _resolveUniqueDestPath(String dir, String fileName) async {
    var candidate = p.join(dir, fileName);
    if (!await File(candidate).exists()) return candidate;

    final baseName = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir, '$baseName ($counter)$ext');
      counter++;
    }
    return candidate;
  }

  Uint8List? _requireMasterKey() {
    final key = _authRepository.activeMasterKey;
    if (key == null) {
      _errorMessage = 'Kho đang bị khóa.';
      notifyListeners();
    }
    return key;
  }

  void _clearSelectionState() {
    _selectedIds.clear();
    _isSelectionMode = false;
  }

  void _pruneStaleThumbnails() {
    _failedThumbnails.clear();
    if (_thumbnails.isEmpty) return;
    final activeIds = _items.map((item) => item.id).toSet();
    _thumbnails.removeWhere((id, _) => !activeIds.contains(id));
  }

  void _updateProgress(String label, int current, int total) {
    if (total <= 0) return;
    _progress = (current / total).clamp(0.0, 1.0);
    final pct = (_progress! * 100).round();
    _progressText = '$label $current/$total ($pct%)';
    _notifySafely();
  }

  void _setBusy(bool value) {
    _isBusy = value;
    _cancelRequested = false;
    if (value) {
      _errorMessage = null;
    } else {
      _progress = null;
      _progressText = null;
    }
    _notifySafely();
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _thumbnails.clear();
    _loadingThumbnails.clear();
    _failedThumbnails.clear();
    super.dispose();
  }
}
