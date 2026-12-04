import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/pin_config_view_model.dart';
import 'pin_config_styles.dart';

/// Crisp Light Mode screen for initial PIN setup, PIN change, and recovery.
class PinConfigScreen extends StatelessWidget {
  const PinConfigScreen({
    required this.viewModel,
    required this.onCompleted,
    super.key,
  });

  final PinConfigViewModel viewModel;
  final VoidCallback onCompleted;

  static const List<List<String>> _keypadRows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['', '0', '⌫'],
  ];

  String _titleForMode(PinConfigMode mode) {
    switch (mode) {
      case PinConfigMode.initial:
        return 'Thiết lập mã PIN';
      case PinConfigMode.change:
        return 'Đổi mã PIN';
      case PinConfigMode.recover:
        return 'Khôi phục bằng mã dự phòng';
      case PinConfigMode.decoy:
        return 'Thiết lập Kho giả (PIN phụ)';
    }
  }

  String _subtitleText() {
    if (viewModel.isConfirmStep) return 'Nhập lại mã PIN để xác nhận';
    if (viewModel.mode == PinConfigMode.recover) {
      return 'Nhập mã dự phòng và mã PIN mới (6 chữ số)';
    }
    if (viewModel.mode == PinConfigMode.decoy) {
      return 'Nhập mã PIN phụ (khác PIN chính) để mở Kho giả';
    }
    return 'Nhập mã PIN gồm 6 chữ số';
  }

  Future<void> _handleSubmit() async {
    if (viewModel.isBusy) return;
    final success = await viewModel.submit();
    if (success && viewModel.generatedRecoveryKey == null) {
      onCompleted();
    }
  }

  Future<void> _copyRecoveryKey(BuildContext context, String key) async {
    await Clipboard.setData(ClipboardData(text: key));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã sao chép mã dự phòng')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final generatedKey = viewModel.generatedRecoveryKey;
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: AppBar(
            title: Text(
              _titleForMode(viewModel.mode),
              style: PinConfigStyles.appBarTitleStyle,
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: PinConfigStyles.screenPadding,
              child: generatedKey != null
                  ? _buildRecoveryKeyCard(context, generatedKey)
                  : _buildPinEntryBody(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPinEntryBody() {
    final activePin = viewModel.isConfirmStep
        ? viewModel.confirmPin
        : viewModel.pin;
    final showRecoveryInput =
        viewModel.mode == PinConfigMode.recover && !viewModel.isConfirmStep;

    return Column(
      children: [
        _buildFormulaCard(),
        const SizedBox(height: 16),
        if (showRecoveryInput) ...[
          _buildRecoveryInputField(),
          const SizedBox(height: 16),
        ],
        Text(_subtitleText(), style: PinConfigStyles.subtitleStyle),
        const SizedBox(height: 16),
        _buildPinDots(activePin.length),
        const SizedBox(height: 10),
        _buildErrorBanner(),
        const SizedBox(height: 12),
        Expanded(child: _buildNumericKeypad()),
        const SizedBox(height: 12),
        _buildSubmitButton(activePin.length == 6),
      ],
    );
  }

  Widget _buildFormulaCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: PinConfigStyles.formulaCardDecoration,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.lock_outline, size: 18, color: AppColors.primary),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              '[ PIN ] + [ = ] → Mở khóa Kho',
              style: PinConfigStyles.formulaTextStyle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecoveryInputField() {
    return TextField(
      onChanged: viewModel.setRecoveryInput,
      textCapitalization: TextCapitalization.characters,
      decoration: PinConfigStyles.recoveryInputDecoration(),
    );
  }

  Widget _buildPinDots(int filledCount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(6, (index) {
        final isFilled = index < filledCount;
        return Container(
          width: PinConfigStyles.pinDotSize,
          height: PinConfigStyles.pinDotSize,
          margin: const EdgeInsets.symmetric(
            horizontal: PinConfigStyles.pinDotSpacing / 2,
          ),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isFilled ? AppColors.primary : AppColors.background,
            border: Border.all(
              color: isFilled ? AppColors.primary : AppColors.border,
              width: 1.5,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildErrorBanner() {
    final error = viewModel.errorMessage;
    if (error == null || error.isEmpty) {
      return const SizedBox(height: 18);
    }
    return Text(
      error,
      style: PinConfigStyles.errorStyle,
      textAlign: TextAlign.center,
    );
  }

  Widget _buildNumericKeypad() {
    return Column(
      children: _keypadRows.map((row) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: PinConfigStyles.keypadSpacing),
            child: Row(
              children: row.map(_buildKeypadCell).toList(),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildKeypadCell(String label) {
    if (label.isEmpty) {
      return const Expanded(child: SizedBox.shrink());
    }
    final isBackspace = label == '⌫';
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: isBackspace ? AppColors.surfaceVariant : AppColors.background,
          borderRadius: BorderRadius.circular(PinConfigStyles.keyRadius),
          child: InkWell(
            onTap: () => isBackspace
                ? viewModel.backspace()
                : viewModel.appendDigit(label),
            borderRadius: BorderRadius.circular(PinConfigStyles.keyRadius),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(PinConfigStyles.keyRadius),
                border: Border.all(color: AppColors.border),
              ),
              alignment: Alignment.center,
              child: isBackspace
                  ? const Icon(
                      Icons.backspace_outlined,
                      size: 22,
                      color: AppColors.textPrimary,
                    )
                  : Text(label, style: PinConfigStyles.keyTextStyle),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitButton(bool isPinComplete) {
    return ElevatedButton(
      onPressed: (!viewModel.isBusy && isPinComplete) ? _handleSubmit : null,
      style: PinConfigStyles.primaryButtonStyle,
      child: viewModel.isBusy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.onPrimary,
              ),
            )
          : const Text('Xác nhận mã PIN'),
    );
  }

  Widget _buildRecoveryKeyCard(BuildContext context, String recoveryKey) {
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: PinConfigStyles.recoveryCardDecoration,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.key_rounded, size: 36, color: AppColors.primary),
            const SizedBox(height: 12),
            const Text(
              'Mã dự phòng khôi phục PIN',
              style: PinConfigStyles.recoveryTitleStyle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: PinConfigStyles.recoveryKeyBoxDecoration,
              child: SelectableText(
                recoveryKey,
                style: PinConfigStyles.recoveryKeyTextStyle,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            _buildWarningBanner(),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _copyRecoveryKey(context, recoveryKey),
              style: PinConfigStyles.secondaryButtonStyle,
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Sao chép'),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: onCompleted,
              style: PinConfigStyles.primaryButtonStyle,
              child: const Text('Hoàn tất'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWarningBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: PinConfigStyles.warningBannerDecoration,
      child: Row(
        children: const [
          Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Hãy lưu mã này ở nơi an toàn để khôi phục nếu quên PIN.',
              style: PinConfigStyles.warningTextStyle,
            ),
          ),
        ],
      ),
    );
  }
}
