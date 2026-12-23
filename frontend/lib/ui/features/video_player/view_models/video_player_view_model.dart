import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/services/storage_service.dart';
import '../../../../data/services/video_stream_proxy_service.dart';
import '../../../../domain/models/vault_item.dart';

/// ViewModel managing local AES stream registration, export, and deletion for videos.
class VideoPlayerViewModel extends ChangeNotifier {
  final VaultItem item;
  final MediaRepository _mediaRepository;
  final AuthRepository _authRepository;
  final StorageService _storageService;
  final VideoStreamProxyService _proxyService;

  Uri? _streamUri;
  String? _registeredToken;
  bool _isLoading = false;
  String? _errorMessage;

  VideoPlayerViewModel({
    required this.item,
    required this._mediaRepository,
    required this._authRepository,
    required this._storageService,
    required this._proxyService,
  });

  /// Loopback `http://127.0.0.1:<port>/video/<token>` URI for playback.
  Uri? get streamUri => _streamUri;

  /// Whether stream registration, export, or deletion is currently running.
  bool get isLoading => _isLoading;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Registers [item] with [VideoStreamProxyService] and populates [streamUri].
  Future<void> load() async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return;

    _setLoading(true);
    try {
      _unregisterCurrent();
      final encryptedPath = await _storageService.findExistingEncryptedFilePath(
        item.encryptedFileName,
        mode: _authRepository.activeMode,
      );
      final uri = await _proxyService.registerVideo(
        item: item,
        encryptedPath: encryptedPath,
        key: masterKey,
      );
      _streamUri = uri;
      _registeredToken =
          uri.pathSegments.isNotEmpty ? uri.pathSegments.last : null;
    } catch (e) {
      _errorMessage = 'Không thể khởi tạo luồng phát video: $e';
    } finally {
      _setLoading(false);
    }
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
      _errorMessage = 'Không thể xuất video: $e';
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
      _unregisterCurrent();
      return await _mediaRepository.unhideItems(
        items: [item],
        masterKey: masterKey,
        customDir: customDir,
      );
    } catch (e) {
      _errorMessage = 'Không thể bỏ ẩn video: $e';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  /// Permanently deletes [item] from the vault, returning `true` on success.
  Future<bool> deleteItem() async {
    _setLoading(true);
    try {
      _unregisterCurrent();
      await _mediaRepository.deleteItems([item.id]);
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa video: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  @override
  void dispose() {
    _unregisterCurrent();
    super.dispose();
  }

  void _unregisterCurrent() {
    final token = _registeredToken;
    if (token != null) {
      _proxyService.unregisterVideo(token);
      _registeredToken = null;
    }
    _streamUri = null;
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
    if (!await File(candidate).exists()) return candidate;

    final baseName = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir, '${baseName}_$counter$ext');
      counter++;
    }
    return candidate;
  }
}
