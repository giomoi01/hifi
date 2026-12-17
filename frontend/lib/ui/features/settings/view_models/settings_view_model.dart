import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/intruder_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/backup_service.dart';
import '../../../../data/services/icon_switcher_service.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../../domain/models/vault_note.dart';

/// ViewModel managing vault preferences, `.hifi` backup export, and restore flows.
class SettingsViewModel extends ChangeNotifier {
  final SettingsRepository _settingsRepository;
  final FolderRepository _folderRepository;
  final MediaRepository _mediaRepository;
  final NoteRepository _noteRepository;
  final AuthRepository _authRepository;
  final BackupService _backupService;
  final IntruderRepository? _intruderRepository;
  final IconSwitcherPort? _iconSwitcher;
  final AppUpdatePort? _appUpdateService;

  AppSettings _settings = const AppSettings();
  bool _hasDecoyPin = false;
  int _intruderLogCount = 0;
  String _appVersionLabel = '1.0.0';
  bool _isCheckingUpdate = false;
  bool _isUpdateDownloaded = false;
  StreamSubscription<void>? _updateDownloadedSub;
  bool _isBusy = false;
  String? _errorMessage;
  String? _statusMessage;

  SettingsViewModel({
    required this._settingsRepository,
    required this._folderRepository,
    required this._mediaRepository,
    required this._noteRepository,
    required this._authRepository,
    required this._backupService,
    this._intruderRepository,
    this._iconSwitcher,
    this._appUpdateService,
  }) {
    _updateDownloadedSub = _appUpdateService?.onUpdateDownloaded.listen((_) {
      _isUpdateDownloaded = true;
      _statusMessage = 'Bản cập nhật đã tải xong. Nhấn để khởi động lại.';
      notifyListeners();
    });
  }

  /// Current persisted vault preferences.
  AppSettings get settings => _settings;

  /// Whether the active vault session is in decoy mode.
  bool get isDecoyMode => _authRepository.isDecoyMode;

  /// Whether a decoy PIN has been configured.
  bool get hasDecoyPin => _hasDecoyPin;

  /// Number of recorded intruder selfie logs.
  int get intruderLogCount => _intruderLogCount;

  /// Formatted application version label (e.g. `1.0.0 (1)`).
  String get appVersionLabel => _appVersionLabel;

  /// Whether an in-app update check is currently in progress.
  bool get isCheckingUpdate => _isCheckingUpdate;

  /// Whether a flexible update has finished downloading and awaits restart.
  bool get isUpdateDownloaded => _isUpdateDownloaded;

  /// Whether a backup, restore, or settings update operation is running.
  bool get isBusy => _isBusy;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Latest user-facing status/success message, or `null` if none.
  String? get statusMessage => _statusMessage;

  /// Loads persisted [AppSettings] from secure storage.
  Future<void> load() async {
    _errorMessage = null;
    try {
      _settings = await _settingsRepository.loadSettings();
      _hasDecoyPin = _authRepository.isDecoyMode
          ? false
          : await _authRepository.hasDecoyPinSetup();
      _intruderLogCount = _intruderRepository == null
          ? 0
          : (await _intruderRepository.getLogs()).length;
      if (_appUpdateService != null) {
        _appVersionLabel = await _appUpdateService.getAppVersionLabel();
      }
    } catch (e) {
      _errorMessage = 'Không thể tải cài đặt: $e';
    }
    notifyListeners();
  }

  /// Updates and persists the dark media viewer preference.
  Future<void> toggleDarkMediaViewer(bool v) async {
    await _updateSettings(_settings.copyWith(darkMediaViewer: v));
  }

  /// Updates and persists the auto-lock on background preference.
  Future<void> toggleAutoLock(bool v) async {
    await _updateSettings(_settings.copyWith(autoLockOnBackground: v));
  }

  /// Updates and persists the intruder selfie capture preference.
  Future<void> toggleIntruderSelfie(bool value) async {
    await _updateSettings(_settings.copyWith(intruderSelfieEnabled: value));
  }

  /// Switches the native launcher icon and persists the selected [iconId].
  Future<bool> changeAppIcon(String iconId) async {
    if (_iconSwitcher != null) {
      final switched = await _iconSwitcher.switchIcon(iconId);
      if (!switched) {
        _setFeedback(error: 'Không thể đổi biểu tượng ứng dụng.');
        return false;
      }
    }
    await _updateSettings(_settings.copyWith(appIcon: iconId));
    return _errorMessage == null;
  }

  /// Exports all vault folders, items, and notes into an encrypted `.hifi` file.
  Future<String?> exportBackup({
    required String destDir,
    required String password,
  }) async {
    if (_isBusy) return null;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;
    if (password.isEmpty) {
      _setFeedback(error: 'Vui lòng nhập mật khẩu sao lưu.');
      return null;
    }

    _setBusy(true);
    try {
      final folders = await _folderRepository.getAllFolders();
      final items = <VaultItem>[];
      final notes = <VaultNote>[];
      for (final folder in folders) {
        items.addAll(await _mediaRepository.getItemsByFolder(folder.id));
        notes.addAll(await _noteRepository.getNotesByFolder(folder.id));
      }
      final path = await _backupService.exportBackup(
        destDirPath: destDir,
        password: password,
        folders: folders,
        items: items,
        notes: notes,
        masterKey: masterKey,
      );
      _statusMessage = 'Đã xuất sao lưu: $path';
      return path;
    } catch (e) {
      _errorMessage = 'Không thể xuất sao lưu: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Restores folders, items, and notes from an encrypted `.hifi` backup file.
  Future<RestoreSummary?> restoreBackup({
    required String filePath,
    required String password,
  }) async {
    if (_isBusy) return null;
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;
    if (password.isEmpty) {
      _setFeedback(error: 'Vui lòng nhập mật khẩu sao lưu.');
      return null;
    }

    _setBusy(true);
    try {
      final summary = await _backupService.restoreBackup(
        sourceFilePath: filePath,
        password: password,
        targetMasterKey: masterKey,
        folderRepository: _folderRepository,
        mediaRepository: _mediaRepository,
        noteRepository: _noteRepository,
      );
      _statusMessage =
          'Khôi phục thành công: ${summary.foldersRestored} thư mục, '
          '${summary.itemsRestored} tệp, ${summary.notesRestored} ghi chú.';
      return summary;
    } on FormatException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (e) {
      _errorMessage = 'Không thể khôi phục sao lưu: $e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Checks Google Play for an update and starts the appropriate update flow.
  Future<String> checkAndTriggerUpdate() async {
    final updateService = _appUpdateService;
    if (updateService == null) {
      return 'Không hỗ trợ cập nhật trên thiết bị này.';
    }
    if (_isCheckingUpdate) return 'Đang kiểm tra cập nhật...';

    _isCheckingUpdate = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final info = await updateService.checkForUpdate();
      final message = await _handleUpdateInfo(updateService, info);
      _statusMessage = message;
      return message;
    } catch (e) {
      final message = 'Không thể kiểm tra cập nhật: $e';
      _errorMessage = message;
      return message;
    } finally {
      _isCheckingUpdate = false;
      notifyListeners();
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

  Future<String> _handleUpdateInfo(
    AppUpdatePort updateService,
    AppUpdateInfoModel info,
  ) async {
    if (info.isDownloaded) {
      _isUpdateDownloaded = true;
      return 'Bản cập nhật đã tải xong. Nhấn để khởi động lại.';
    }
    if (!info.available) {
      return 'Ứng dụng đang ở phiên bản mới nhất.';
    }
    if (info.flexibleAllowed) {
      final started = await updateService.startFlexibleUpdate();
      return started
          ? 'Đang tải bản cập nhật ở chế độ nền...'
          : 'Không thể bắt đầu cập nhật.';
    }
    if (info.immediateAllowed) {
      final started = await updateService.startImmediateUpdate();
      return started
          ? 'Đang cập nhật ứng dụng...'
          : 'Không thể bắt đầu cập nhật.';
    }
    return 'Đã có phiên bản mới trên Google Play.';
  }

  Future<void> _updateSettings(AppSettings updated) async {
    _settings = updated;
    _errorMessage = null;
    notifyListeners();
    try {
      await _settingsRepository.saveSettings(_settings);
    } catch (e) {
      _errorMessage = 'Không thể lưu cài đặt: $e';
      notifyListeners();
    }
  }

  Uint8List? _requireMasterKey() {
    final masterKey = _authRepository.activeMasterKey;
    if (masterKey == null) {
      _setFeedback(error: 'Kho đang bị khóa.');
      return null;
    }
    return masterKey;
  }

  void _setBusy(bool value) {
    _isBusy = value;
    if (value) {
      _errorMessage = null;
      _statusMessage = null;
    }
    notifyListeners();
  }

  /// Sets a transient status banner message.
  void setStatus(String message) {
    _setFeedback(status: message);
  }

  void _setFeedback({String? error, String? status}) {
    _errorMessage = error;
    _statusMessage = status;
    notifyListeners();
  }
}
