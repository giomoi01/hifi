import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/native_media_service.dart';
import '../../../../domain/models/vault_folder.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../../domain/models/vault_note.dart';

/// ViewModel managing vault folder listing, creation, deletion, and quick actions.
class VaultFoldersViewModel extends ChangeNotifier {
  final FolderRepository _folderRepository;
  final MediaRepository _mediaRepository;
  final NoteRepository _noteRepository;
  final AuthRepository _authRepository;
  final AppUpdatePort? _appUpdateService;
  final Uuid _uuid;

  List<VaultFolder> _folders = const [];
  bool _isLoading = false;
  bool _isBusy = false;
  bool _cancelRequested = false;
  bool _disposed = false;
  bool _isUpdateDownloaded = false;
  bool _hasCheckedUpdateThisSession = false;
  StreamSubscription<void>? _updateDownloadedSub;
  double? _progress;
  String? _progressText;
  List<SafDocumentEntry> _pendingSharedFiles = const [];
  String? _errorMessage;

  VaultFoldersViewModel({
    required this._folderRepository,
    required this._mediaRepository,
    required this._noteRepository,
    required this._authRepository,
    this._appUpdateService,
    Uuid? uuid,
  })  : _uuid = uuid ?? const Uuid() {
    _updateDownloadedSub = _appUpdateService?.onUpdateDownloaded.listen((_) {
      _isUpdateDownloaded = true;
      _notifySafely();
    });
  }

  /// Unmodifiable list of vault folders with item counts.
  List<VaultFolder> get folders => List.unmodifiable(_folders);

  /// Whether the initial or full folder list load is in progress.
  bool get isLoading => _isLoading;

  /// Whether a mutation (create, delete, import, note) is running.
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

  /// Determinate progress `[0..1]` for multi-file operations, or `null` if indeterminate.
  double? get progress => _progress;

  /// Human-readable progress status (e.g., `"Đang ẩn 2/10 (20%)"`).
  String? get progressText => _progressText;

  /// Files shared to the app from external Share Sheets awaiting import.
  List<SafDocumentEntry> get pendingSharedFiles =>
      List.unmodifiable(_pendingSharedFiles);

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Whether a flexible update has finished downloading and awaits restart.
  bool get isUpdateDownloaded => _isUpdateDownloaded;

  /// Stream emitting when a flexible update finishes downloading.
  Stream<void> get onUpdateDownloaded =>
      _appUpdateService?.onUpdateDownloaded ?? const Stream<void>.empty();

  /// Checks and triggers an in-app update once per session when not in decoy mode.
  Future<void> checkForUpdateInBackground() async {
    final updateService = _appUpdateService;
    if (_hasCheckedUpdateThisSession ||
        _authRepository.isDecoyMode ||
        updateService == null) {
      return;
    }
    _hasCheckedUpdateThisSession = true;
    try {
      final info = await updateService.checkForUpdate();
      if (info.isDownloaded) {
        _isUpdateDownloaded = true;
        _notifySafely();
        return;
      }
      if (!info.available) return;
      final shouldImmediate =
          info.immediateAllowed &&
          (info.updatePriority >= 4 || (info.stalenessDays ?? 0) >= 7);
      if (shouldImmediate) {
        await updateService.startImmediateUpdate();
      } else if (info.flexibleAllowed) {
        await updateService.startFlexibleUpdate();
      } else if (info.immediateAllowed) {
        await updateService.startImmediateUpdate();
      }
    } catch (_) {
      // Background update checks fail silently to avoid disrupting the vault.
    }
  }

  /// Completes a downloaded flexible update by restarting the app.
  Future<void> completeUpdate() async {
    await _appUpdateService?.completeUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    _updateDownloadedSub?.cancel();
    super.dispose();
  }

  /// Loads all folders from SQLCipher.
  Future<void> loadFolders() async {
    _isLoading = true;
    _errorMessage = null;
    _notifySafely();
    try {
      _folders = await _folderRepository.getAllFolders();
    } catch (e) {
      _errorMessage = 'Không thể tải danh sách thư mục: $e';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Creates a new custom folder named [name] and refreshes the list.
  Future<VaultFolder?> createFolder(String name) async {
    if (_isBusy) return null;
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _setError('Tên thư mục không được để trống.');
      return null;
    }

    _setBusy(true);
    try {
      final folder = await _folderRepository.createCustomFolder(trimmed);
      _folders = await _folderRepository.getAllFolders();
      return folder;
    } catch (e) {
      _errorMessage = 'Không thể tạo thư mục: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Deletes a custom folder identified by [id] and refreshes the list.
  Future<void> deleteFolder(String id) async {
    if (_isBusy) return;
    _setBusy(true);
    try {
      await _folderRepository.deleteCustomFolder(id);
      _folders = await _folderRepository.getAllFolders();
    } catch (e) {
      _errorMessage = 'Không thể xóa thư mục: $e';
    } finally {
      _setBusy(false);
    }
  }

  /// Encrypts and imports files at [paths] into [folderId] with duplicate skipping.
  Future<int> importFiles({
    required String folderId,
    required List<String> paths,
    required VaultItemType type,
  }) async {
    if (_isBusy || paths.isEmpty) return 0;
    final masterKey = _authRepository.activeMasterKey;
    if (masterKey == null) {
      _setError('Kho đang bị khóa.');
      return 0;
    }

    _setBusy(true);
    var imported = 0;
    try {
      final result = await _mediaRepository.importFilesBatch(
        paths: paths,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      imported = result.importedCount;
      _folders = await _folderRepository.getAllFolders();
    } catch (e) {
      _errorMessage = 'Lỗi khi nhập tệp: $e';
      if (imported > 0) {
        _folders = await _folderRepository.getAllFolders();
      }
    } finally {
      _setBusy(false);
    }
    return imported;
  }

  /// Checks native Share intent queue after unlocking the main vault.
  Future<void> loadPendingSharedFiles(NativeMediaPort nativeMedia) async {
    if (_authRepository.activeMasterKey == null || _authRepository.isDecoyMode) {
      return;
    }
    final incoming = await nativeMedia.consumePendingSharedFiles();
    if (incoming.isEmpty) return;
    _pendingSharedFiles = [..._pendingSharedFiles, ...incoming];
    _notifySafely();
  }

  /// Discards queued shared files and cleans up their temporary cache files.
  Future<void> dismissPendingSharedFiles() async {
    if (_pendingSharedFiles.isEmpty) return;
    final entries = List<SafDocumentEntry>.from(_pendingSharedFiles);
    _pendingSharedFiles = const [];
    _notifySafely();
    for (final entry in entries) {
      try {
        final file = File(entry.tempPath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }

  /// Imports queued shared files into [folderId] and clears the queue.
  Future<HideBatchResult?> importPendingSharedFiles(String folderId) async {
    if (_isBusy || _pendingSharedFiles.isEmpty) return null;
    final entries = List<SafDocumentEntry>.from(_pendingSharedFiles);
    _pendingSharedFiles = const [];
    _notifySafely();
    return hideSafDocuments(
      folderId: folderId,
      entries: entries,
      deleteOriginals: false,
    );
  }

  /// Hides [entries] from the native gallery into [folderId] and optionally deletes originals.
  Future<HideBatchResult?> hideGalleryEntries({
    required String folderId,
    required List<GalleryMediaEntry> entries,
    required VaultItemType type,
    bool deleteOriginals = true,
  }) async {
    if (_isBusy || entries.isEmpty) return null;
    final masterKey = _authRepository.activeMasterKey;
    if (masterKey == null) {
      _setError('Kho đang bị khóa.');
      return null;
    }
    _setBusy(true);
    try {
      final result = await _mediaRepository.hideGalleryEntries(
        entries: entries,
        folderId: folderId,
        type: type,
        masterKey: masterKey,
        deleteOriginals: deleteOriginals,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      _folders = await _folderRepository.getAllFolders();
      return result;
    } catch (e) {
      _errorMessage = 'Lỗi khi ẩn tệp: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Hides SAF [entries] into [folderId] and deletes originals if supported.
  Future<HideBatchResult?> hideSafDocuments({
    required String folderId,
    required List<SafDocumentEntry> entries,
    bool deleteOriginals = true,
  }) async {
    if (_isBusy || entries.isEmpty) return null;
    final masterKey = _authRepository.activeMasterKey;
    if (masterKey == null) {
      _setError('Kho đang bị khóa.');
      return null;
    }
    _setBusy(true);
    try {
      final result = await _mediaRepository.hideSafDocuments(
        entries: entries,
        folderId: folderId,
        masterKey: masterKey,
        deleteOriginals: deleteOriginals,
        onProgress: (c, t) => _updateProgress('Đang ẩn', c, t),
        isCancelled: () => _cancelRequested,
      );
      _folders = await _folderRepository.getAllFolders();
      return result;
    } catch (e) {
      _errorMessage = 'Lỗi khi ẩn tài liệu: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Creates and saves a quick encrypted note inside [folderId].
  Future<VaultNote?> createQuickNote({
    required String folderId,
    required String title,
    required String content,
  }) async {
    if (_isBusy) return null;
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty && content.trim().isEmpty) {
      _setError('Nội dung ghi chú không được để trống.');
      return null;
    }

    _setBusy(true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final note = VaultNote(
        id: _uuid.v4(),
        folderId: folderId,
        title: trimmedTitle.isEmpty ? 'Ghi chú không tiêu đề' : trimmedTitle,
        content: content,
        updatedAt: now,
        createdAt: now,
      );
      await _noteRepository.saveNote(note);
      _folders = await _folderRepository.getAllFolders();
      return note;
    } catch (e) {
      _errorMessage = 'Không thể lưu ghi chú: $e';
      return null;
    } finally {
      _setBusy(false);
    }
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

  void _setError(String message) {
    _errorMessage = message;
    _notifySafely();
  }
}
