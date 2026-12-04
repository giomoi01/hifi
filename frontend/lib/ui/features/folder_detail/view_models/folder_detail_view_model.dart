import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../domain/models/vault_folder.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../../domain/models/vault_note.dart';

/// ViewModel managing items or notes inside a single [VaultFolder].
class FolderDetailViewModel extends ChangeNotifier {
  final FolderRepository _folderRepository;
  final MediaRepository _mediaRepository;
  final NoteRepository _noteRepository;
  final AuthRepository _authRepository;

  VaultFolder _folder;
  List<VaultItem> _items = const [];
  List<VaultNote> _notes = const [];
  List<VaultFolder> _moveTargets = const [];
  final Set<String> _selectedIds = <String>{};
  final Map<String, Uint8List> _thumbnails = {};
  final Set<String> _loadingThumbnails = {};
  final Set<String> _failedThumbnails = {};
  bool _isSelectionMode = false;
  bool _isLoading = false;
  bool _isBusy = false;
  bool _disposed = false;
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

  /// Whether an import, delete, move, or export operation is running.
  bool get isBusy => _isBusy;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Whether this folder stores secret text notes instead of encrypted files.
  bool get isNoteFolder =>
      _folder.type == 'note' || _folder.type == 'system_note';

  /// Returns cached decrypted thumbnail bytes for [itemId], or `null` if not loaded.
  Uint8List? thumbnailFor(String itemId) => _thumbnails[itemId];

  /// Decrypts and caches thumbnail bytes in RAM for an image or video [item].
  Future<void> loadThumbnail(VaultItem item) async {
    if (_disposed ||
        item.type == VaultItemType.document ||
        _thumbnails.containsKey(item.id) ||
        _loadingThumbnails.contains(item.id) ||
        _failedThumbnails.contains(item.id)) {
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

  /// Encrypts and imports files at [paths] into this folder.
  Future<int> importFiles(List<String> paths, VaultItemType type) async {
    if (_isBusy || paths.isEmpty || isNoteFolder) return 0;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return 0;

    _setBusy(true);
    var imported = 0;
    try {
      for (final path in paths) {
        await _mediaRepository.importFile(
          sourcePath: path,
          folderId: _folder.id,
          type: type,
          masterKey: masterKey,
        );
        imported++;
      }
      await _fetchFolderData();
    } catch (e) {
      _errorMessage = 'Lỗi khi nhập tệp: $e';
      if (imported > 0) await _fetchFolderData();
    } finally {
      _setBusy(false);
    }
    return imported;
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
      for (final item in selectedItems) {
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
    if (_thumbnails.isEmpty && _failedThumbnails.isEmpty) return;
    final activeIds = _items.map((item) => item.id).toSet();
    _thumbnails.removeWhere((id, _) => !activeIds.contains(id));
    _failedThumbnails.removeWhere((id) => !activeIds.contains(id));
  }

  void _setBusy(bool value) {
    _isBusy = value;
    if (value) _errorMessage = null;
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
