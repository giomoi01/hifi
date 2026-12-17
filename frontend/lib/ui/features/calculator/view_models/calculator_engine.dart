/// Pure calculation engine supporting standard operator precedence.
class CalculatorEngine {
  static const String errorText = 'Lỗi';
  static const String divisionByZeroText = 'Không chia được cho 0';
  static const List<String> _operators = ['+', '-', '×', '÷'];

  final List<String> _tokens = [];
  String _currentInput = '0';
  String _rawDigitBuffer = '';
  String _expression = '';
  bool _hasPendingInput = false;
  bool _justEvaluated = false;

  /// Current expression shown above the main display.
  String get expression => _expression;

  /// Current main value or error text shown on the display.
  String get display => _currentInput;

  /// Whether the current display value is an error state.
  bool get isError =>
      _currentInput == errorText || _currentInput == divisionByZeroText;

  /// Pure numeric digit sequence currently entered before any operation.
  String get rawInput {
    if (_tokens.isNotEmpty || _justEvaluated || !_hasPendingInput) {
      return '';
    }
    if (_currentInput.contains('.') || _currentInput.startsWith('-')) {
      return '';
    }
    return _rawDigitBuffer;
  }

  /// Processes a single keypad [key] press.
  void pressKey(String key) {
    if (key == 'AC') {
      _handleClear();
      return;
    }
    if (isError) {
      _handleClear();
    }

    if (key == '⌫') {
      _handleBackspace();
    } else if (key == '+/-') {
      _handleToggleSign();
    } else if (key == '%') {
      _handlePercent();
    } else if (key == '.') {
      _handleDecimal();
    } else if (_operators.contains(key)) {
      _handleOperator(key);
    } else if (key == '=') {
      _handleEquals();
    } else if (_isDigitKey(key)) {
      _handleDigit(key);
    }
  }

  bool _isDigitKey(String key) =>
      key == '00' || (key.length == 1 && key.codeUnitAt(0) >= 48 && key.codeUnitAt(0) <= 57);

  void _handleClear() {
    _tokens.clear();
    _currentInput = '0';
    _rawDigitBuffer = '';
    _expression = '';
    _hasPendingInput = false;
    _justEvaluated = false;
  }

  void _handleBackspace() {
    if (_justEvaluated) {
      _handleClear();
      return;
    }
    if (!_hasPendingInput) return;

    if (_currentInput.length <= 1 ||
        (_currentInput.length == 2 && _currentInput.startsWith('-'))) {
      _currentInput = '0';
      _rawDigitBuffer = '';
      _hasPendingInput = false;
      return;
    }
    _currentInput = _currentInput.substring(0, _currentInput.length - 1);
    if (_rawDigitBuffer.isNotEmpty) {
      _rawDigitBuffer =
          _rawDigitBuffer.substring(0, _rawDigitBuffer.length - 1);
    }
  }

  void _handleToggleSign() {
    if (_currentInput == '0') return;
    _currentInput = _currentInput.startsWith('-')
        ? _currentInput.substring(1)
        : '-$_currentInput';
    _rawDigitBuffer = '';
    _hasPendingInput = true;
    _justEvaluated = false;
  }

  void _handlePercent() {
    final value = double.tryParse(_currentInput);
    if (value == null) return;
    _currentInput = _formatNumber(value / 100);
    _rawDigitBuffer = '';
    _hasPendingInput = true;
    _justEvaluated = false;
  }

  void _handleDecimal() {
    _rawDigitBuffer = '';
    if (_justEvaluated) {
      _tokens.clear();
      _expression = '';
      _currentInput = '0.';
      _hasPendingInput = true;
      _justEvaluated = false;
      return;
    }
    if (!_hasPendingInput) {
      _currentInput = '0.';
      _hasPendingInput = true;
      return;
    }
    if (!_currentInput.contains('.')) {
      _currentInput = '$_currentInput.';
    }
  }

  void _handleDigit(String key) {
    if (_justEvaluated) {
      _tokens.clear();
      _expression = '';
      _currentInput = '0';
      _rawDigitBuffer = '';
      _justEvaluated = false;
    }
    if (!_hasPendingInput || _currentInput == '0') {
      _currentInput = key == '00' ? '0' : key;
    } else {
      _currentInput = '$_currentInput$key';
    }
    _rawDigitBuffer = '$_rawDigitBuffer$key';
    _hasPendingInput = true;
  }

  void _handleOperator(String op) {
    _rawDigitBuffer = '';
    if (_justEvaluated) {
      _tokens
        ..clear()
        ..add(_currentInput)
        ..add(op);
      _justEvaluated = false;
      _hasPendingInput = false;
      _expression = _tokens.join(' ');
      return;
    }

    if (_hasPendingInput || _tokens.isEmpty) {
      _tokens.add(_currentInput);
      _tokens.add(op);
      _hasPendingInput = false;
    } else if (_operators.contains(_tokens.last)) {
      _tokens[_tokens.length - 1] = op;
    }
    _expression = _tokens.join(' ');
  }

  void _handleEquals() {
    _rawDigitBuffer = '';
    if (_tokens.isEmpty) {
      _expression = _currentInput;
      _justEvaluated = true;
      _hasPendingInput = false;
      return;
    }

    final evalTokens = List<String>.from(_tokens);
    if (_hasPendingInput) {
      evalTokens.add(_currentInput);
    } else if (_operators.contains(evalTokens.last)) {
      evalTokens.add(_currentInput);
    }

    _expression = '${evalTokens.join(' ')} =';
    final result = _evaluateTokens(evalTokens);
    _tokens.clear();
    _currentInput = result ?? divisionByZeroText;
    _hasPendingInput = false;
    _justEvaluated = true;
  }

  String? _evaluateTokens(List<String> tokens) {
    final highResolved = _applyHighPrecedence(tokens);
    if (highResolved == null) return null;
    final total = _applyLowPrecedence(highResolved);
    return _formatNumber(total);
  }

  List<String>? _applyHighPrecedence(List<String> tokens) {
    final output = <String>[tokens.first];
    for (var i = 1; i < tokens.length; i += 2) {
      final op = tokens[i];
      final right = double.parse(tokens[i + 1]);
      if (op == '×' || op == '÷') {
        final left = double.parse(output.removeLast());
        if (op == '÷' && right == 0) return null;
        final value = op == '×' ? left * right : left / right;
        output.add(value.toString());
      } else {
        output.add(op);
        output.add(tokens[i + 1]);
      }
    }
    return output;
  }

  double _applyLowPrecedence(List<String> tokens) {
    var result = double.parse(tokens.first);
    for (var i = 1; i < tokens.length; i += 2) {
      final op = tokens[i];
      final right = double.parse(tokens[i + 1]);
      result = op == '+' ? result + right : result - right;
    }
    return result;
  }

  String _formatNumber(double value) {
    if (value.isNaN || value.isInfinite) return errorText;
    final rounded = double.parse(value.toStringAsPrecision(12));
    if (rounded == rounded.truncateToDouble()) {
      return rounded.toInt().toString();
    }
    return rounded.toString();
  }
}
