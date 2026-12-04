import 'package:flutter/foundation.dart';

import '../../../../data/repositories/intruder_repository.dart';
import '../../../../domain/models/intruder_log.dart';

/// ViewModel managing the list of intruder selfie logs and decrypted thumbnails.
class IntruderLogsViewModel extends ChangeNotifier {
  final IntruderRepository _intruderRepository;

  List<IntruderLog> _logs = const [];
  Map<String, Uint8List> _decryptedImages = {};
  bool _isLoading = false;
  String? _errorMessage;

  IntruderLogsViewModel({required this._intruderRepository});

  /// Recorded intruder logs ordered newest-first.
  List<IntruderLog> get logs => _logs;

  /// Map of log ID to decrypted image bytes for display.
  Map<String, Uint8List> get decryptedImages =>
      Map.unmodifiable(_decryptedImages);

  /// Whether logs and images are currently being loaded or modified.
  bool get isLoading => _isLoading;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Loads all intruder logs and decrypts their captured images.
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fetchedLogs = await _intruderRepository.getLogs();
      final images = <String, Uint8List>{};
      for (final log in fetchedLogs) {
        final bytes = await _intruderRepository.decryptLogImage(log);
        if (bytes != null) {
          images[log.id] = bytes;
        }
      }
      _logs = fetchedLogs;
      _decryptedImages = images;
    } catch (e) {
      _errorMessage = 'Không thể tải nhật ký xâm nhập: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Deletes a single intruder log entry by [id].
  Future<void> deleteLog(String id) async {
    _errorMessage = null;
    try {
      await _intruderRepository.deleteLog(id);
      _logs = _logs.where((log) => log.id != id).toList();
      _decryptedImages.remove(id);
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Không thể xóa mục nhật ký: $e';
      notifyListeners();
    }
  }

  /// Clears all intruder logs and their encrypted photo files.
  Future<void> clearAll() async {
    _errorMessage = null;
    try {
      await _intruderRepository.clearAll();
      _logs = const [];
      _decryptedImages = {};
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Không thể xóa toàn bộ nhật ký: $e';
      notifyListeners();
    }
  }
}
