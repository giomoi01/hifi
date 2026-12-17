import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/intruder_repository.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/database_service.dart';
import '../../../../data/services/intruder_camera_service.dart';
import '../../../../data/services/storage_service.dart';
import '../../../../domain/models/vault_session_mode.dart';
import 'calculator_engine.dart';

/// ViewModel coordinating calculator operations and hidden PIN vault unlocking.
class CalculatorViewModel extends ChangeNotifier {
  static const String _equalsHintSeenVersionKey = 'hifi_equals_hint_seen_version';
  static final RegExp _pinCandidatePattern = RegExp(r'^\d{4,8}$');

  final AuthRepository _authRepository;
  final DatabaseService? _databaseService;
  final StorageService? _storageService;
  final SettingsRepository? _settingsRepository;
  final IntruderCameraPort? _intruderCamera;
  final IntruderRepository? _intruderRepository;
  final SecureStoragePort? _secureStorage;
  final AppUpdatePort? _appUpdateService;
  final CalculatorEngine _engine;

  bool _isBusy = false;
  bool _shouldPulseEquals = false;
  String? _currentVersionLabel;
  int _failedAttempts = 0;

  CalculatorViewModel({
    required this._authRepository,
    this._databaseService,
    this._storageService,
    this._settingsRepository,
    this._intruderCamera,
    this._intruderRepository,
    this._secureStorage,
    this._appUpdateService,
    CalculatorEngine? engine,
  }) : _engine = engine ?? CalculatorEngine() {
    if (_secureStorage != null && _appUpdateService != null) {
      unawaited(checkEqualsHint());
    }
  }

  /// Current expression string displayed above the result.
  String get expression => _engine.expression;

  /// Current main display string.
  String get display => _engine.display;

  /// Whether the current display shows an error message.
  bool get isError => _engine.isError;

  /// Whether an asynchronous PIN verification or database unlock is running.
  bool get isBusy => _isBusy;

  /// Whether the `=` key should pulse to hint vault unlock on first install or update.
  bool get shouldPulseEquals => _shouldPulseEquals;

  /// Checks whether the `=` key should pulse for first-install or app update.
  Future<void> checkEqualsHint() async {
    final storage = _secureStorage;
    final updateService = _appUpdateService;
    if (storage == null || updateService == null) return;

    try {
      final rawVersion = await updateService.getAppVersionLabel();
      final currentVersion = rawVersion.isNotEmpty ? rawVersion : '1.0.0';
      _currentVersionLabel = currentVersion;
      final seenVersion = await storage.read(key: _equalsHintSeenVersionKey);
      if (seenVersion == null ||
          seenVersion.isEmpty ||
          seenVersion != currentVersion) {
        _shouldPulseEquals = true;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Equals hint check skipped: $e');
    }
  }

  /// Processes a keypad [key] press; returns `true` when the vault unlocks.
  Future<bool> pressKey(String key) async {
    if (_isBusy) return false;

    if (key == '=' && _isValidPinCandidate()) {
      final unlocked = await _tryUnlockWithPin(_engine.rawInput);
      if (unlocked) {
        _engine.pressKey('AC');
        notifyListeners();
        return true;
      }
    }

    _engine.pressKey(key);
    notifyListeners();
    return false;
  }

  bool _isValidPinCandidate() =>
      _engine.expression.isEmpty &&
      _pinCandidatePattern.hasMatch(_engine.rawInput);

  Future<bool> _tryUnlockWithPin(String candidate) async {
    _isBusy = true;
    notifyListeners();
    try {
      final mode = await _authRepository.verifyPinWithMode(candidate);
      if (mode == null) {
        _failedAttempts++;
        await _captureIntruderIfEnabled(candidate);
        return false;
      }
      _failedAttempts = 0;
      _shouldPulseEquals = false;
      unawaited(_markEqualsHintSeen());
      await _openDatabaseIfConfigured(mode);
      return true;
    } catch (e, stackTrace) {
      debugPrint('PIN unlock failed: $e\n$stackTrace');
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> _markEqualsHintSeen() async {
    final storage = _secureStorage;
    final version = _currentVersionLabel;
    if (storage == null || version == null) return;
    try {
      await storage.write(key: _equalsHintSeenVersionKey, value: version);
    } catch (e) {
      debugPrint('Equals hint save skipped: $e');
    }
  }

  Future<void> _captureIntruderIfEnabled(String attemptedPin) async {
    final settingsRepo = _settingsRepository;
    final camera = _intruderCamera;
    final intruderRepo = _intruderRepository;
    if (settingsRepo == null || camera == null || intruderRepo == null) {
      return;
    }

    try {
      final settings = await settingsRepo.loadSettings();
      if (!settings.intruderSelfieEnabled ||
          _failedAttempts < settings.intruderThreshold) {
        return;
      }
      final photoBytes = await camera.captureFrontPhoto();
      if (photoBytes == null || photoBytes.isEmpty) return;

      await intruderRepo.recordIntruder(
        imageBytes: photoBytes,
        attemptedPin: attemptedPin,
      );
    } catch (e) {
      debugPrint('Intruder selfie capture skipped: $e');
    }
  }

  Future<void> _openDatabaseIfConfigured(VaultSessionMode mode) async {
    final dbService = _databaseService;
    final dbPassword = _authRepository.databasePassword;
    if (dbService == null || dbPassword == null) return;

    final storage = _storageService ?? StorageService();
    try {
      final dbPath = await storage.getDatabasePath(mode: mode);
      await dbService.open(dbPath, dbPassword);
    } catch (e) {
      final fallbackName = mode == VaultSessionMode.decoy
          ? 'hifi_decoy_vault.db'
          : StorageService.defaultDbFileName;
      debugPrint(
        'Primary DB open failed ($e). Falling back to $fallbackName.',
      );
      await dbService.open(fallbackName, dbPassword);
    }
  }
}
