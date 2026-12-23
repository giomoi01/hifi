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
    this.onDisguiseAsCalculator,
    super.key,
  });

  final PinConfigViewModel viewModel;
  final VoidCallback onCompleted;
  final Future<bool> Function()? onDisguiseAsCalculator;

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
    if (viewModel.isOldPinStep) return 'Nhập mã PIN hiện tại để xác minh';
    if (viewModel.isConfirmStep) {
      return viewModel.mode == PinConfigMode.change
          ? 'Nhập lại mã PIN mới để xác nhận'
          : 'Nhập lại mã PIN để xác nhận';
    }
    if (viewModel.mode == PinConfigMode.recover &&
        !viewModel.isRecoveryVerified) {
      return 'Nhập mã dự phòng 16 ký tự để xác minh';
    }
    if (viewModel.mode == PinConfigMode.change ||
        viewModel.mode == PinConfigMode.recover) {
      return 'Nhập mã PIN mới (4–8 chữ số)';
    }
    if (viewModel.mode == PinConfigMode.decoy) {
      return 'Nhập mã PIN phụ (khác PIN chính, 4–8 chữ số)';
    }
    return 'Nhập mã PIN (4–8 chữ số)';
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
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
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
    final isRecoveryStep =
        viewModel.mode == PinConfigMode.recover && !viewModel.isRecoveryVerified;
    if (isRecoveryStep) {
      return _buildRecoveryVerificationBody();
    }
    final activePin = viewModel.isOldPinStep
        ? viewModel.oldPinInput
        : (viewModel.isConfirmStep ? viewModel.confirmPin : viewModel.pin);
    final canSubmit = activePin.length >= PinConfigViewModel.minPinLength;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keypad = _buildNumericKeypad();
        final children = <Widget>[
          if (viewModel.mode == PinConfigMode.initial) ...[
            _buildFormulaCard(),
            const SizedBox(height: 16),
          ],
          Text(_subtitleText(), style: PinConfigStyles.subtitleStyle),
          const SizedBox(height: 16),
          _buildPinDots(activePin.length),
          const SizedBox(height: 10),
          _buildErrorBanner(),
          const SizedBox(height: 12),
          if (constraints.maxHeight < 480)
            SizedBox(height: 244, child: keypad)
          else
            Expanded(child: keypad),
          const SizedBox(height: 12),
          _buildSubmitButton(canSubmit),
        ];
        if (constraints.maxHeight < 480) {
          return SingleChildScrollView(child: Column(children: children));
        }
        return Column(children: children);
      },
    );
  }

  Widget _buildRecoveryVerificationBody() {
    final canVerify = viewModel.recoveryInput.trim().isNotEmpty;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Text(
            _subtitleText(),
            style: PinConfigStyles.subtitleStyle,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          _buildRecoveryInputField(),
          const SizedBox(height: 10),
          _buildErrorBanner(),
          const SizedBox(height: 16),
          _buildSubmitButton(canVerify, labelOverride: 'Xác minh mã dự phòng'),
        ],
      ),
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
              'Nhập mã PIN rồi bấm [ = ] để mở khóa\n(Ví dụ: 123456 rồi bấm =)',
              style: PinConfigStyles.formulaTextStyle,
              textAlign: TextAlign.center,
              maxLines: 2,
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
    final dotCount = filledCount > 6 ? filledCount : 6;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(dotCount, (index) {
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

  Widget _buildSubmitButton(bool isReady, {String? labelOverride}) {
    final buttonText =
        labelOverride ?? (viewModel.isOldPinStep ? 'Tiếp tục' : 'Xác nhận mã PIN');
    return ElevatedButton(
      onPressed: (!viewModel.isBusy && isReady) ? _handleSubmit : null,
      style: PinConfigStyles.primaryButtonStyle,
      child: viewModel.isBusy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            )
          : Text(buttonText),
    );
  }

  Widget _buildRecoveryKeyCard(BuildContext context, String recoveryKey) {
    return Center(
      child: SingleChildScrollView(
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
              _buildRecoveryKeyBox(recoveryKey),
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
                onPressed: () => _handleRecoveryDone(context),
                style: PinConfigStyles.primaryButtonStyle,
                child: const Text('Hoàn tất'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleRecoveryDone(BuildContext context) async {
    final disguiseAction = onDisguiseAsCalculator;
    if (viewModel.mode == PinConfigMode.initial && disguiseAction != null) {
      final shouldDisguise = await _showDisguiseGuideDialog(context);
      if (shouldDisguise == true) {
        await disguiseAction();
      }
    }
    if (!context.mounted) return;
    onCompleted();
  }

  Future<bool?> _showDisguiseGuideDialog(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Row(
          children: [
            Icon(Icons.calculate_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(child: Text('Ngụy trang thành "Máy tính"?')),
          ],
        ),
        content: const Text(
          'Bạn có thể đổi biểu tượng và tên ứng dụng từ Hifi thành "Máy tính" '
          'để ẩn mình trên màn hình chính.\n\n'
          'Khi muốn mở kho, chỉ cần mở Máy tính và nhập mã PIN rồi bấm [=]. '
          'Màn hình chính cần 2–5 giây để cập nhật và bạn có thể đổi lại bất cứ '
          'lúc nào trong Cài đặt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Để sau (Giữ Hifi)'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ngụy trang ngay'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecoveryKeyBox(String recoveryKey) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: PinConfigStyles.recoveryKeyBoxDecoration,
      child: SelectableText(
        recoveryKey,
        style: PinConfigStyles.recoveryKeyTextStyle,
        textAlign: TextAlign.center,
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
