/// Represents an unauthorized unlock attempt captured by the front camera.
class IntruderLog {
  final String id;
  final String encryptedFileName;
  final String attemptedPin;
  final DateTime capturedAt;

  const IntruderLog({
    required this.id,
    required this.encryptedFileName,
    required this.attemptedPin,
    required this.capturedAt,
  });

  /// Creates an [IntruderLog] from a serialized JSON/storage map.
  factory IntruderLog.fromMap(Map<String, dynamic> map) {
    return IntruderLog(
      id: map['id'] as String,
      encryptedFileName: map['encrypted_file_name'] as String,
      attemptedPin: map['attempted_pin'] as String,
      capturedAt: _parseTimestamp(map['captured_at']),
    );
  }

  /// Converts this log entry to a serializable map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'encrypted_file_name': encryptedFileName,
      'attempted_pin': attemptedPin,
      'captured_at': capturedAt.toIso8601String(),
    };
  }

  static DateTime _parseTimestamp(Object? value) {
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}
