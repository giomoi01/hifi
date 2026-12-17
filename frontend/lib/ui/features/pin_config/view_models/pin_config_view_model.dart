import 'package:flutter/foundation.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/services/database_service.dart';

/// Supported PIN configuration workflows.
enum PinConfigMode { initial, change, recover, decoy }

/// ViewModel handling initial PIN setup, PIN change, and Recovery Key reset.
class PinConfigViewModel extends ChangeNotifier {
  static const int minPinLength = 4;
  static const int maxPinLength = 8;

  final AuthRepository _authRepository;
  final PinConfigMode _mode;
  final DatabaseService? _databaseService;

  String _pin = '';
  String _confirmPin = '';
  String _recoveryInput = '';
  String _oldPin = '';
  bool _isConfirmStep = false;
  bool _isRecoveryVerified = false;
  bool _isOldPinVerified;
  bool _isBusy = false;
  String? _errorMessage;
  String? _generatedRecoveryKey;

  PinConfigViewModel({
    required this._authRepository,
    required this._mode,
    this._databaseService,
    String? currentPin,
  })  : _oldPin = currentPin ?? '',
        _isOldPinVerified = currentPin != null && currentPin.isNotEmpty;

  /// Active configuration mode.
  PinConfigMode get mode => _mode;

  /// First PIN entry (4-8 digits).
  String get pin => _pin;

  /// Confirmation PIN entry (4-8 digits).
  String get confirmPin => _confirmPin;

  /// Whether the flow is currently on the PIN confirmation step.
  bool get isConfirmStep => _isConfirmStep;

  /// Whether the Recovery Key has been verified in [PinConfigMode.recover].
  bool get isRecoveryVerified => _isRecoveryVerified;

  /// Whether the flow is currently verifying the current PIN before setting a new one.
  bool get isOldPinStep => _mode == PinConfigMode.change && !_isOldPinVerified;

  /// Current PIN entry while verifying the existing PIN in [PinConfigMode.change].
  String get oldPinInput => _oldPin;

  /// Current validation or authentication error message, if any.
  String? get errorMessage => _errorMessage;

  /// Newly generated 4x4 Recovery Key after [PinConfigMode.initial] succeeds.
  String? get generatedRecoveryKey => _generatedRecoveryKey;

  /// Whether an asynchronous cryptographic or storage operation is running.
  bool get isBusy => _isBusy;

  /// Current Recovery Key text entered by the user.
  String get recoveryInput => _recoveryInput;

  /// Appends a single numeric digit [d] to the active PIN buffer.
  void appendDigit(String d) {
    if (_isBusy || d.length != 1) return;
    final code = d.codeUnitAt(0);
    if (code < 48 || code > 57) return;

    _errorMessage = null;
    if (isOldPinStep) {
      if (_oldPin.length < maxPinLength) {
        _oldPin = '$_oldPin$d';
        notifyListeners();
      }
      return;
    }
    if (_isConfirmStep) {
      if (_confirmPin.length < maxPinLength) {
        _confirmPin = '$_confirmPin$d';
        notifyListeners();
      }
      return;
    }
    if (_pin.length < maxPinLength) {
      _pin = '$_pin$d';
      notifyListeners();
    }
  }

  /// Removes the last digit from the active PIN buffer.
  void backspace() {
    if (_isBusy) return;
    _errorMessage = null;
    if (isOldPinStep) {
      if (_oldPin.isNotEmpty) {
        _oldPin = _oldPin.substring(0, _oldPin.length - 1);
        notifyListeners();
      }
      return;
    }
    if (_isConfirmStep) {
      if (_confirmPin.isNotEmpty) {
        _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        notifyListeners();
      }
      return;
    }
    if (_pin.isNotEmpty) {
      _pin = _pin.substring(0, _pin.length - 1);
      notifyListeners();
    }
  }

  /// Clears the active PIN buffer.
  void clearPin() {
    if (_isBusy) return;
    _errorMessage = null;
    if (isOldPinStep) {
      _oldPin = '';
    } else if (_isConfirmStep) {
      _confirmPin = '';
    } else {
      _pin = '';
    }
    notifyListeners();
  }

  /// Updates the Recovery Key input string.
  void setRecoveryInput(String value) {
    _recoveryInput = value;
    _errorMessage = null;
    notifyListeners();
  }

  /// Sets the current PIN when changing PIN in [PinConfigMode.change].
  void setOldPin(String value) {
    _oldPin = value;
    _isOldPinVerified = value.isNotEmpty;
    _errorMessage = null;
    notifyListeners();
  }

  /// Clears any active error message.
  void resetError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  /// Advances or completes the current configuration step.
  Future<bool> submit() async {
    if (_isBusy) return false;
    _errorMessage = null;

    if (_mode == PinConfigMode.recover && !_isRecoveryVerified) {
      return _verifyRecoveryStep();
    }
    if (isOldPinStep) {
      return _verifyOldPinStep();
    }
    if (!_isConfirmStep) {
      return _advanceToConfirmStep();
    }
    return _submitConfirmedPin();
  }

  Future<bool> _verifyOldPinStep() async {
    if (_authRepository.isDecoyMode) {
      _setError('Không thể đổi mã PIN chính ở chế độ Kho giả.');
      return false;
    }
    if (_oldPin.length < minPinLength || _oldPin.length > maxPinLength) {
      _setError('Mã PIN hiện tại phải từ $minPinLength đến $maxPinLength chữ số.');
      return false;
    }
    return _runBusy(() async {
      final valid = await _authRepository.verifyPin(_oldPin);
      if (!valid) {
        _oldPin = '';
        _setError('Mã PIN hiện tại không đúng.');
        return false;
      }
      _isOldPinVerified = true;
      return false;
    });
  }

  Future<bool> _verifyRecoveryStep() async {
    if (_recoveryInput.trim().isEmpty) {
      _setError('Vui lòng nhập mã khôi phục.');
      return false;
    }
    return _runBusy(() async {
      final valid = await _authRepository.verifyRecoveryKey(_recoveryInput);
      if (!valid) {
        _setError('Mã khôi phục không hợp lệ.');
        return false;
      }
      _isRecoveryVerified = true;
      return false;
    });
  }

  bool _advanceToConfirmStep() {
    if (_pin.length < minPinLength || _pin.length > maxPinLength) {
      _setError('Mã PIN phải từ $minPinLength đến $maxPinLength chữ số.');
      return false;
    }
    _isConfirmStep = true;
    notifyListeners();
    return false;
  }

  Future<bool> _submitConfirmedPin() async {
    if (_confirmPin != _pin) {
      _confirmPin = '';
      _setError('Mã PIN xác nhận không khớp.');
      return false;
    }
    return _runBusy(_persistByMode);
  }

  Future<bool> _persistByMode() async {
    switch (_mode) {
      case PinConfigMode.initial:
        _generatedRecoveryKey = await _authRepository.setupPin(_pin);
        return true;
      case PinConfigMode.change:
        if (_authRepository.isDecoyMode) {
          _setError('Không thể đổi mã PIN chính ở chế độ Kho giả.');
          return false;
        }
        final changed = await _authRepository.changePin(_oldPin, _pin);
        if (!changed) {
          _setError('Không thể đổi mã PIN. Vui lòng kiểm tra mã PIN hiện tại.');
          return false;
        }
        await _rekeyDatabaseIfOpen();
        return true;
      case PinConfigMode.recover:
        final reset =
            await _authRepository.resetPinWithRecoveryKey(_recoveryInput, _pin);
        if (!reset) {
          _setError('Khôi phục mã PIN thất bại.');
          return false;
        }
        return true;
      case PinConfigMode.decoy:
        try {
          await _authRepository.setupDecoyPin(_pin);
          return true;
        } on ArgumentError {
          _pin = '';
          _confirmPin = '';
          _isConfirmStep = false;
          _setError('Mã PIN giả không được trùng mã PIN chính');
          return false;
        }
    }
  }

  Future<void> _rekeyDatabaseIfOpen() async {
    final db = _databaseService;
    final password = _authRepository.databasePassword;
    if (db != null && db.isOpen && password != null) {
      await db.rekey(password);
    }
  }

  Future<bool> _runBusy(Future<bool> Function() action) async {
    _isBusy = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  void _setError(String message) {
    _errorMessage = message;
    notifyListeners();
  }
}
