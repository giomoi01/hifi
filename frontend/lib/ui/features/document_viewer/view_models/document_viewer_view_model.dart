import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../domain/models/vault_item.dart';

/// ViewModel managing encrypted document decryption, UTF-8 text preview, export, and deletion.
class DocumentViewerViewModel extends ChangeNotifier {
  static const int _maxTextPreviewBytes = 2 * 1024 * 1024; // 2MB

  final VaultItem item;
  final MediaRepository _mediaRepository;
  final AuthRepository _authRepository;
  final List<String> _tempFilePaths = [];

  Uint8List? _plainBytes;
  String? _textPreview;
  bool _isLoading = false;
  String? _errorMessage;

  DocumentViewerViewModel({
    required this.item,
    required this._mediaRepository,
    required this._authRepository,
  });

  /// Decrypted raw document bytes, or `null` if not yet loaded.
  Uint8List? get plainBytes => _plainBytes;

  /// Decoded UTF-8 text preview if [plainBytes] is valid text, otherwise `null`.
  String? get textPreview => _textPreview;

  /// Whether decryption, export, or deletion is currently running.
  bool get isLoading => _isLoading;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Decrypts [item] into memory and extracts [textPreview] if valid UTF-8.
  Future<void> load() async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return;

    _setLoading(true);
    try {
      final bytes = await _mediaRepository.decryptItemBytes(
        item: item,
        masterKey: masterKey,
      );
      _plainBytes = bytes;
      _textPreview = _tryDecodeUtf8Text(bytes);
    } catch (e) {
      _errorMessage = 'Không thể giải mã tài liệu: $e';
    } finally {
      _setLoading(false);
    }
  }

  /// Registers a temporary file path to be deleted when this ViewModel disposes.
  void trackTempFile(String path) {
    if (!_tempFilePaths.contains(path)) {
      _tempFilePaths.add(path);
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
      _errorMessage = 'Không thể xuất tài liệu: $e';
      return false;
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
      _errorMessage = 'Không thể xóa tài liệu: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  @override
  void dispose() {
    _cleanupTempFiles();
    super.dispose();
  }

  String? _tryDecodeUtf8Text(Uint8List bytes) {
    if (bytes.length > _maxTextPreviewBytes) return null;
    if (bytes.contains(0)) return null;
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return null;
    }
  }

  void _cleanupTempFiles() {
    for (final path in _tempFilePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
    }
    _tempFilePaths.clear();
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
