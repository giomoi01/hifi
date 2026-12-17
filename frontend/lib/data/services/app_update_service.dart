import 'dart:async';

import 'package:flutter/services.dart';

import 'auto_lock_guard.dart';

/// Metadata describing an available Google Play in-app update.
class AppUpdateInfoModel {
  final bool available;
  final bool immediateAllowed;
  final bool flexibleAllowed;
  final int updatePriority;
  final int? stalenessDays;
  final bool isDownloaded;
  final int availableVersionCode;

  const AppUpdateInfoModel({
    required this.available,
    required this.immediateAllowed,
    required this.flexibleAllowed,
    required this.updatePriority,
    required this.stalenessDays,
    required this.isDownloaded,
    required this.availableVersionCode,
  });

  /// Returns a default unavailable update descriptor.
  const AppUpdateInfoModel.unavailable()
      : available = false,
        immediateAllowed = false,
        flexibleAllowed = false,
        updatePriority = 0,
        stalenessDays = null,
        isDownloaded = false,
        availableVersionCode = 0;

  /// Parses an [AppUpdateInfoModel] from a native platform channel map.
  factory AppUpdateInfoModel.fromMap(Map<Object?, Object?> map) {
    const int downloadedInstallStatus = 11;
    final installStatus = (map['installStatus'] as num?)?.toInt();
    return AppUpdateInfoModel(
      available: map['available'] == true,
      immediateAllowed: map['immediateAllowed'] == true,
      flexibleAllowed: map['flexibleAllowed'] == true,
      updatePriority: (map['updatePriority'] as num?)?.toInt() ?? 0,
      stalenessDays: (map['stalenessDays'] as num?)?.toInt(),
      isDownloaded: installStatus == downloadedInstallStatus ||
          map['isDownloaded'] == true,
      availableVersionCode: (map['availableVersionCode'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Port for checking, starting, and completing in-app updates.
abstract class AppUpdatePort {
  /// Emits when a flexible update has finished downloading and is ready to install.
  Stream<void> get onUpdateDownloaded;

  /// Queries the store for an available update.
  Future<AppUpdateInfoModel> checkForUpdate();

  /// Starts a background flexible update flow. Returns `true` if accepted.
  Future<bool> startFlexibleUpdate();

  /// Starts a blocking immediate update flow. Returns `true` if accepted.
  Future<bool> startImmediateUpdate();

  /// Completes a downloaded flexible update by restarting the app.
  Future<bool> completeUpdate();

  /// Returns a formatted app version label (e.g. `1.0.0 (1)`).
  Future<String> getAppVersionLabel();

  /// Releases stream and channel resources.
  void dispose();
}

/// [AppUpdatePort] backed by the `com.vn.hifi/app_update` platform channel.
class MethodChannelAppUpdateService implements AppUpdatePort {
  static const MethodChannel _defaultChannel =
      MethodChannel('com.vn.hifi/app_update');

  final MethodChannel _channel;
  final StreamController<void> _downloadedController =
      StreamController<void>.broadcast();
  bool _isDisposed = false;

  MethodChannelAppUpdateService([MethodChannel? channel])
      : _channel = channel ?? _defaultChannel {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  @override
  Stream<void> get onUpdateDownloaded => _downloadedController.stream;

  @override
  Future<AppUpdateInfoModel> checkForUpdate() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('checkForUpdate');
      if (result == null) return const AppUpdateInfoModel.unavailable();
      return AppUpdateInfoModel.fromMap(result);
    } on PlatformException {
      return const AppUpdateInfoModel.unavailable();
    } on MissingPluginException {
      return const AppUpdateInfoModel.unavailable();
    }
  }

  @override
  Future<bool> startFlexibleUpdate() => _startUpdate(immediate: false);

  @override
  Future<bool> startImmediateUpdate() => _startUpdate(immediate: true);

  @override
  Future<bool> completeUpdate() async {
    try {
      final result = await _channel.invokeMethod<bool>('completeUpdate');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<String> getAppVersionLabel() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getAppVersion');
      if (result == null) return '1.0.0';
      final name = (result['versionName'] as String?)?.trim();
      final code = (result['versionCode'] as num?)?.toInt();
      if (name == null || name.isEmpty) return '1.0.0';
      if (code != null && code > 0) return '$name ($code)';
      return name;
    } on PlatformException {
      return '1.0.0';
    } on MissingPluginException {
      return '1.0.0';
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _channel.setMethodCallHandler(null);
    _downloadedController.close();
  }

  Future<bool> _startUpdate({required bool immediate}) async {
    try {
      final result = await AutoLockGuard.runWithoutAutoLock(
        () => _channel.invokeMethod<bool>(
          'startUpdate',
          <String, dynamic>{'immediate': immediate},
        ),
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (_isDisposed) return;
    if (call.method == 'onUpdateDownloaded' && !_downloadedController.isClosed) {
      _downloadedController.add(null);
    }
  }
}
