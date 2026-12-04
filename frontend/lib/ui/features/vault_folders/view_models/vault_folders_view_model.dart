import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/services/app_update_service.dart';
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
  bool _isUpdateDownloaded = false;
  bool _hasCheckedUpdateThisSession = false;
  StreamSubscription<void>? _updateDownloadedSub;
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
      notifyListeners();
    });
  }

  /// Unmodifiable list of vault folders with item counts.
  List<VaultFolder> get folders => List.unmodifiable(_folders);

  /// Whether the initial or full folder list load is in progress.
  bool get isLoading => _isLoading;

  /// Whether a mutation (create, delete, import, note) is running.
  bool get isBusy => _isBusy;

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
        notifyListeners();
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
    _updateDownloadedSub?.cancel();
    super.dispose();
  }

  /// Loads all folders from SQLCipher.
  Future<void> loadFolders() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _folders = await _folderRepository.getAllFolders();
    } catch (e) {
      _errorMessage = 'Không thể tải danh sách thư mục: $e';
    } finally {
      _isLoading = false;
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

  /// Encrypts and imports files at [paths] into [folderId], returning imported count.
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
      for (final path in paths) {
        await _mediaRepository.importFile(
          sourcePath: path,
          folderId: folderId,
          type: type,
          masterKey: masterKey,
        );
        imported++;
      }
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

  void _setBusy(bool value) {
    _isBusy = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }

  void _setError(String message) {
    _errorMessage = message;
    notifyListeners();
  }
}
