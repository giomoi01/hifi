import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../domain/models/vault_item.dart';

/// ViewModel managing encrypted image decryption, canvas toggle, export, and deletion.
class MediaViewerViewModel extends ChangeNotifier {
  final VaultItem item;
  final MediaRepository _mediaRepository;
  final AuthRepository _authRepository;
  final SettingsRepository? _settingsRepository;

  Uint8List? _imageBytes;
  bool _isDarkCanvas;
  bool _hasUserToggledCanvas = false;
  bool _isLoading = false;
  String? _errorMessage;

  MediaViewerViewModel({
    required this.item,
    required this._mediaRepository,
    required this._authRepository,
    SettingsRepository? settingsRepository,
    bool? initialDarkCanvas,
  })  : _settingsRepository = settingsRepository,
        _isDarkCanvas = initialDarkCanvas ??
            settingsRepository?.cachedSettings.darkMediaViewer ??
            true;

  /// Decrypted image bytes ready for `Image.memory`, or `null` if not loaded.
  Uint8List? get imageBytes => _imageBytes;

  /// Whether the viewer uses a dark canvas background (`true` by default).
  bool get isDarkCanvas => _isDarkCanvas;

  /// Whether decryption, export, or deletion is currently running.
  bool get isLoading => _isLoading;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Decrypts [item] into memory for display.
  Future<void> load() async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return;

    _setLoading(true);
    try {
      final settingsRepo = _settingsRepository;
      if (settingsRepo != null && !_hasUserToggledCanvas) {
        try {
          final settings = await settingsRepo.loadSettings();
          _isDarkCanvas = settings.darkMediaViewer;
        } catch (e) {
          debugPrint('Settings read skipped in MediaViewer: $e');
        }
      }
      _imageBytes = await _mediaRepository.decryptItemBytes(
        item: item,
        masterKey: masterKey,
      );
    } catch (e) {
      _errorMessage = 'Không thể giải mã hình ảnh: $e';
    } finally {
      _setLoading(false);
    }
  }

  /// Toggles between dark and light canvas backgrounds.
  void toggleDarkCanvas() {
    _hasUserToggledCanvas = true;
    _isDarkCanvas = !_isDarkCanvas;
    notifyListeners();
  }

  /// Decrypts and exports [item] into [dir], returning `true` on success.
  Future<bool> exportTo(String dir) async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return false;

    _setLoading(true);
    try {
      final destPath = await _resolveUniqueDestPath(dir, item.originalName);
      await _mediaRepository.exportItemToPath(
        item: item,
        destPath: destPath,
        masterKey: masterKey,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xuất hình ảnh: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Restores [item] to its original album/folder (or [customDir]) and removes it from the vault.
  Future<UnhideBatchResult?> unhideItem({String? customDir}) async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;

    _setLoading(true);
    try {
      return await _mediaRepository.unhideItems(
        items: [item],
        masterKey: masterKey,
        customDir: customDir,
      );
    } catch (e) {
      _errorMessage = 'Không thể bỏ ẩn hình ảnh: $e';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  /// Permanently deletes [item] from the vault, returning `true` on success.
  Future<bool> deleteItem() async {
    _setLoading(true);
    try {
      await _mediaRepository.deleteItems([item.id]);
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa hình ảnh: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Uint8List? _requireMasterKey() {
    final key = _authRepository.activeMasterKey;
    if (key == null) {
      _errorMessage = 'Kho lưu trữ đang bị khóa.';
      notifyListeners();
    }
    return key;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }

  Future<String> _resolveUniqueDestPath(String dir, String fileName) async {
    var candidate = p.join(dir, fileName);
    if (!File(candidate).existsSync()) return candidate;

    final baseName = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (File(candidate).existsSync()) {
      candidate = p.join(dir, '${baseName}_$counter$ext');
      counter++;
    }
    return candidate;
  }
}
