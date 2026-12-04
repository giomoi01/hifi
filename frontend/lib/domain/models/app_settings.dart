/// Application-level user preferences for the vault.
class AppSettings {
  final bool darkMediaViewer;
  final bool autoLockOnBackground;
  final String? externalStoragePath;
  final bool intruderSelfieEnabled;
  final int intruderThreshold;
  final String appIcon;

  const AppSettings({
    this.darkMediaViewer = false,
    this.autoLockOnBackground = true,
    this.externalStoragePath,
    this.intruderSelfieEnabled = false,
    this.intruderThreshold = 3,
    this.appIcon = 'calculator',
  });

  /// Creates an [AppSettings] instance from a serialized map.
  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      darkMediaViewer: _parseBool(map['dark_media_viewer'], fallback: false),
      autoLockOnBackground:
          _parseBool(map['auto_lock_on_background'], fallback: true),
      externalStoragePath: map['external_storage_path'] as String?,
      intruderSelfieEnabled:
          _parseBool(map['intruder_selfie_enabled'], fallback: false),
      intruderThreshold: _parseInt(map['intruder_threshold'], fallback: 3),
      appIcon: _parseNonEmptyString(map['app_icon'], fallback: 'calculator'),
    );
  }

  /// Converts settings to a serializable map.
  Map<String, dynamic> toMap() {
    return {
      'dark_media_viewer': darkMediaViewer,
      'auto_lock_on_background': autoLockOnBackground,
      'external_storage_path': externalStoragePath,
      'intruder_selfie_enabled': intruderSelfieEnabled,
      'intruder_threshold': intruderThreshold,
      'app_icon': appIcon,
    };
  }

  /// Returns a copy of these settings with the given fields replaced.
  AppSettings copyWith({
    bool? darkMediaViewer,
    bool? autoLockOnBackground,
    String? externalStoragePath,
    bool clearExternalStoragePath = false,
    bool? intruderSelfieEnabled,
    int? intruderThreshold,
    String? appIcon,
  }) {
    return AppSettings(
      darkMediaViewer: darkMediaViewer ?? this.darkMediaViewer,
      autoLockOnBackground: autoLockOnBackground ?? this.autoLockOnBackground,
      externalStoragePath: clearExternalStoragePath
          ? null
          : (externalStoragePath ?? this.externalStoragePath),
      intruderSelfieEnabled:
          intruderSelfieEnabled ?? this.intruderSelfieEnabled,
      intruderThreshold: intruderThreshold ?? this.intruderThreshold,
      appIcon: appIcon ?? this.appIcon,
    );
  }

  static bool _parseBool(Object? value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is int) return value == 1;
    return fallback;
  }

  static int _parseInt(Object? value, {required int fallback}) {
    if (value is int && value > 0) return value;
    if (value is num && value.toInt() > 0) return value.toInt();
    return fallback;
  }

  static String _parseNonEmptyString(
    Object? value, {
    required String fallback,
  }) {
    if (value is String && value.isNotEmpty) return value;
    return fallback;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettings &&
        other.darkMediaViewer == darkMediaViewer &&
        other.autoLockOnBackground == autoLockOnBackground &&
        other.externalStoragePath == externalStoragePath &&
        other.intruderSelfieEnabled == intruderSelfieEnabled &&
        other.intruderThreshold == intruderThreshold &&
        other.appIcon == appIcon;
  }

  @override
  int get hashCode => Object.hash(
        darkMediaViewer,
        autoLockOnBackground,
        externalStoragePath,
        intruderSelfieEnabled,
        intruderThreshold,
        appIcon,
      );
}
