/// Coordinates temporary auto-lock suppression during external pickers or OS dialogs.
abstract final class AutoLockGuard {
  static int _suppressionDepth = 0;

  /// Whether background auto-lock is currently suppressed.
  static bool get isSuppressed => _suppressionDepth > 0;

  /// Runs [action] while keeping the vault unlocked across external picker pauses.
  static Future<T> runWithoutAutoLock<T>(Future<T> Function() action) async {
    _suppressionDepth++;
    try {
      return await action();
    } finally {
      if (_suppressionDepth > 0) {
        _suppressionDepth--;
      }
    }
  }
}
