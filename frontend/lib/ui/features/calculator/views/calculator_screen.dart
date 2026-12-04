import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/calculator_view_model.dart';
import 'calculator_styles.dart';

/// Crisp Light Mode calculator screen acting as the disguised vault entry.
class CalculatorScreen extends StatelessWidget {
  const CalculatorScreen({
    required this.viewModel,
    required this.onUnlocked,
    this.onRecoverPinTap,
    super.key,
  });

  final CalculatorViewModel viewModel;
  final VoidCallback onUnlocked;
  final VoidCallback? onRecoverPinTap;

  static const List<List<String>> _keypadRows = [
    ['AC', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['+/-', '0', '.', '='],
  ];

  static const Set<String> _functionKeys = {'AC', '⌫', '%', '+/-'};
  static const Set<String> _operatorKeys = {'÷', '×', '-', '+'};

  Future<void> _handleKeyTap(String key) async {
    if (viewModel.isBusy) return;
    final unlocked = await viewModel.pressKey(key);
    if (unlocked) {
      onUnlocked();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) {
            return Padding(
              padding: CalculatorStyles.screenPadding,
              child: Column(
                children: [
                  _buildDisplayCard(),
                  const SizedBox(height: 20),
                  Expanded(child: _buildKeypad()),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDisplayCard() {
    final expression = viewModel.expression;
    return Container(
      width: double.infinity,
      padding: CalculatorStyles.displayPadding,
      decoration: CalculatorStyles.displayDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            expression.isEmpty ? ' ' : expression,
            style: CalculatorStyles.expressionStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              viewModel.display,
              style: CalculatorStyles.resultStyle,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad() {
    return Column(
      children: _keypadRows.map(_buildKeyRow).toList(),
    );
  }

  Widget _buildKeyRow(List<String> row) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: CalculatorStyles.buttonSpacing),
        child: Row(
          children: row.map(_buildKeyButton).toList(),
        ),
      ),
    );
  }

  Widget _buildKeyButton(String label) {
    final isEquals = label == '=';
    final isOperator = _operatorKeys.contains(label);
    final isFunction = _functionKeys.contains(label);

    final bgColor = isEquals
        ? AppColors.primary
        : (isOperator || isFunction)
            ? AppColors.surfaceVariant
            : AppColors.background;

    final textStyle = isEquals
        ? CalculatorStyles.equalsButtonTextStyle
        : isOperator
            ? CalculatorStyles.operatorButtonTextStyle
            : isFunction
                ? CalculatorStyles.functionButtonTextStyle
                : CalculatorStyles.digitButtonTextStyle;

    final button = _buildButtonSurface(
      label: label,
      bgColor: bgColor,
      textStyle: textStyle,
      showBorder: !isEquals,
    );

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: label == 'AC' && onRecoverPinTap != null
            ? _AcHoldDetector(onLongHold: onRecoverPinTap!, child: button)
            : button,
      ),
    );
  }

  Widget _buildButtonSurface({
    required String label,
    required Color bgColor,
    required TextStyle textStyle,
    required bool showBorder,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(CalculatorStyles.buttonRadius),
      child: InkWell(
        onTap: () => _handleKeyTap(label),
        borderRadius: BorderRadius.circular(CalculatorStyles.buttonRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CalculatorStyles.buttonRadius),
            border: showBorder ? Border.all(color: AppColors.border) : null,
          ),
          alignment: Alignment.center,
          child: Text(label, style: textStyle),
        ),
      ),
    );
  }
}

/// Discreetly detects a 2-second hold on the AC button without visual cues.
class _AcHoldDetector extends StatefulWidget {
  const _AcHoldDetector({
    required this.onLongHold,
    required this.child,
  });

  final VoidCallback onLongHold;
  final Widget child;

  @override
  State<_AcHoldDetector> createState() => _AcHoldDetectorState();
}

class _AcHoldDetectorState extends State<_AcHoldDetector> {
  Timer? _holdTimer;

  void _startTimer() {
    _holdTimer?.cancel();
    _holdTimer = Timer(const Duration(seconds: 2), widget.onLongHold);
  }

  void _cancelTimer() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _startTimer(),
      onPointerUp: (_) => _cancelTimer(),
      onPointerCancel: (_) => _cancelTimer(),
      child: widget.child,
    );
  }
}
