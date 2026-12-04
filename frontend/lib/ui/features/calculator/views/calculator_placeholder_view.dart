import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import 'calculator_styles.dart';

/// Initial Crisp Light Mode calculator screen.
class CalculatorPlaceholderView extends StatefulWidget {
  const CalculatorPlaceholderView({super.key});

  @override
  State<CalculatorPlaceholderView> createState() =>
      _CalculatorPlaceholderViewState();
}

class _CalculatorPlaceholderViewState extends State<CalculatorPlaceholderView> {
  String _expression = '';
  String _display = '0';

  static const List<List<String>> _keypadRows = [
    ['AC', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['00', '0', '.', '='],
  ];

  void _onKeyPressed(String key) {
    setState(() {
      if (key == 'AC') {
        _expression = '';
        _display = '0';
        return;
      }
      if (key == '⌫') {
        _display = _display.length > 1
            ? _display.substring(0, _display.length - 1)
            : '0';
        return;
      }
      if (key == '=') {
        _expression = _display;
        return;
      }
      _display = _display == '0' && key != '.' ? key : '$_display$key';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Máy tính', style: CalculatorStyles.titleStyle),
      ),
      body: SafeArea(
        child: Padding(
          padding: CalculatorStyles.screenPadding,
          child: Column(
            children: [
              _buildDisplayCard(),
              const SizedBox(height: 20),
              Expanded(child: _buildKeypad()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDisplayCard() {
    return Container(
      width: double.infinity,
      padding: CalculatorStyles.displayPadding,
      decoration: CalculatorStyles.displayDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _expression.isEmpty ? 'Sẵn sàng' : _expression,
            style: CalculatorStyles.expressionStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            _display,
            style: CalculatorStyles.resultStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad() {
    return Column(
      children: _keypadRows.map((row) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(
              bottom: CalculatorStyles.buttonSpacing,
            ),
            child: Row(
              children: row.map((label) => _buildKeyButton(label)).toList(),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildKeyButton(String label) {
    final isEquals = label == '=';
    final isOperator = const {'AC', '⌫', '%', '÷', '×', '-', '+'}.contains(label);
    final bgColor = isEquals
        ? AppColors.primary
        : isOperator
            ? AppColors.surfaceVariant
            : AppColors.surface;
    final textStyle = isEquals
        ? CalculatorStyles.equalsButtonTextStyle
        : isOperator
            ? CalculatorStyles.operatorButtonTextStyle
            : CalculatorStyles.digitButtonTextStyle;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(CalculatorStyles.buttonRadius),
          child: InkWell(
            onTap: () => _onKeyPressed(label),
            borderRadius: BorderRadius.circular(CalculatorStyles.buttonRadius),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  CalculatorStyles.buttonRadius,
                ),
                border: isEquals ? null : Border.all(color: AppColors.border),
              ),
              alignment: Alignment.center,
              child: Text(label, style: textStyle),
            ),
          ),
        ),
      ),
    );
  }
}
