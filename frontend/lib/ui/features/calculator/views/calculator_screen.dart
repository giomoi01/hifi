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
    ['AC', '+/-', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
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
            return LayoutBuilder(
              builder: (context, constraints) => _buildResponsiveBody(constraints),
            );
          },
        ),
      ),
    );
  }

  Widget _buildResponsiveBody(BoxConstraints constraints) {
    final isLandscape = constraints.maxWidth > constraints.maxHeight &&
        constraints.maxWidth >= CalculatorStyles.landscapeMinWidth;
    if (isLandscape) {
      return _buildLandscapeLayout();
    }
    final isCompact = constraints.maxHeight < CalculatorStyles.shortHeightThreshold;
    return _buildPortraitLayout(isCompact: isCompact);
  }

  Widget _buildPortraitLayout({required bool isCompact}) {
    final padding = isCompact
        ? CalculatorStyles.compactPadding
        : CalculatorStyles.screenPadding;
    final gap = isCompact ? 10.0 : 16.0;
    return Padding(
      padding: padding,
      child: Column(
        children: [
          _buildDisplayCard(isCompact: isCompact),
          SizedBox(height: gap),
          Expanded(child: _buildKeypad(isCompact: isCompact)),
        ],
      ),
    );
  }

  Widget _buildLandscapeLayout() {
    return Padding(
      padding: CalculatorStyles.landscapePadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 4,
            child: _buildDisplayCard(isCompact: true, fillHeight: true),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 6,
            child: _buildKeypad(isCompact: true),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayCard({
    required bool isCompact,
    bool fillHeight = false,
  }) {
    final expression = viewModel.expression;
    final resultStyle = viewModel.isError
        ? CalculatorStyles.errorResultStyle
        : CalculatorStyles.resultStyle;
    return Container(
      width: double.infinity,
      padding: isCompact
          ? CalculatorStyles.compactDisplayPadding
          : CalculatorStyles.displayPadding,
      decoration: CalculatorStyles.displayDecoration,
      child: Column(
        mainAxisAlignment:
            fillHeight ? MainAxisAlignment.end : MainAxisAlignment.center,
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
            child: Text(viewModel.display, style: resultStyle, maxLines: 1),
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad({required bool isCompact}) {
    final rowCount = _keypadRows.length;
    return Column(
      children: [
        for (var i = 0; i < rowCount; i++)
          _buildKeyRow(
            _keypadRows[i],
            isCompact: isCompact,
            isLastRow: i == rowCount - 1,
          ),
      ],
    );
  }

  Widget _buildKeyRow(
    List<String> row, {
    required bool isCompact,
    required bool isLastRow,
  }) {
    final bottomPadding = isLastRow
        ? 0.0
        : (isCompact
            ? CalculatorStyles.compactButtonSpacing
            : CalculatorStyles.buttonSpacing);
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: Row(
          children: row
              .map((label) => _buildKeyButton(label, isCompact: isCompact))
              .toList(),
        ),
      ),
    );
  }

  Widget _buildKeyButton(String label, {required bool isCompact}) {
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
      isCompact: isCompact,
    );
    final isPulsingEquals =
        isEquals && viewModel.shouldPulseEquals && !viewModel.isBusy;
    final hPadding = isCompact
        ? CalculatorStyles.compactHorizontalKeyPadding
        : CalculatorStyles.horizontalKeyPadding;

    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPadding),
        child: label == 'AC' && onRecoverPinTap != null
            ? _AcHoldDetector(onLongHold: onRecoverPinTap!, child: button)
            : isPulsingEquals
                ? _PulsingEqualsButton(child: button)
                : button,
      ),
    );
  }

  Widget _buildButtonSurface({
    required String label,
    required Color bgColor,
    required TextStyle textStyle,
    required bool showBorder,
    required bool isCompact,
  }) {
    final radius = isCompact
        ? CalculatorStyles.compactButtonRadius
        : CalculatorStyles.buttonRadius;
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: () => _handleKeyTap(label),
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: showBorder ? Border.all(color: AppColors.border) : null,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: textStyle),
          ),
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

/// Gently pulses the '=' key when a valid PIN candidate is ready to submit.
class _PulsingEqualsButton extends StatefulWidget {
  const _PulsingEqualsButton({required this.child});

  final Widget child;

  @override
  State<_PulsingEqualsButton> createState() => _PulsingEqualsButtonState();
}

class _PulsingEqualsButtonState extends State<_PulsingEqualsButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: CalculatorStyles.equalsPulseDuration,
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      child: widget.child,
      builder: (context, child) {
        final t = _pulse.value;
        final opacity = CalculatorStyles.equalsPulseMinOpacity +
            ((CalculatorStyles.equalsPulseMaxOpacity -
                    CalculatorStyles.equalsPulseMinOpacity) *
                t);
        return Opacity(
          opacity: opacity,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: CalculatorStyles.equalsPulseDecoration(t),
            child: child,
          ),
        );
      },
    );
  }
}
