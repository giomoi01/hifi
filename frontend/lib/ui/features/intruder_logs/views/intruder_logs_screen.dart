import 'package:flutter/material.dart';

import '../../../../domain/models/intruder_log.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/intruder_logs_view_model.dart';
import 'intruder_logs_styles.dart';

/// Crisp Light Mode screen displaying captured intruder selfie logs.
class IntruderLogsScreen extends StatelessWidget {
  const IntruderLogsScreen({
    required this.viewModel,
    super.key,
  });

  final IntruderLogsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _buildAppBar(context),
          body: SafeArea(child: _buildBody(context)),
        );
      },
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      title: const Text(
        'Nhật ký đột nhập',
        style: IntruderLogsStyles.appBarTitleStyle,
      ),
      actions: [
        if (viewModel.logs.isNotEmpty)
          TextButton(
            onPressed: viewModel.isLoading ? null : () => _confirmClearAll(context),
            child: const Text(
              'Xóa tất cả',
              style: IntruderLogsStyles.clearAllButtonStyle,
            ),
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (viewModel.isLoading && viewModel.logs.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    final error = viewModel.errorMessage;
    return Column(
      children: [
        if (error != null) _buildErrorBanner(error),
        Expanded(
          child: viewModel.logs.isEmpty
              ? _buildEmptyState()
              : _buildLogsList(context),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: IntruderLogsStyles.errorBannerDecoration,
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 18, color: AppColors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: IntruderLogsStyles.errorBannerTextStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: IntruderLogsStyles.emptyIconDecoration,
              child: const Icon(
                Icons.verified_user_outlined,
                size: 36,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Chưa có phát hiện đột nhập',
              style: IntruderLogsStyles.emptyTitleStyle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Ảnh chụp sẽ tự động lưu tại đây khi có người nhập sai mã PIN 3 lần liên tiếp.',
              style: IntruderLogsStyles.emptySubtitleStyle,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogsList(BuildContext context) {
    final logs = viewModel.logs;
    return ListView.separated(
      padding: IntruderLogsStyles.listPadding,
      itemCount: logs.length,
      separatorBuilder: (_, _) =>
          const SizedBox(height: IntruderLogsStyles.cardSpacing),
      itemBuilder: (_, index) => _buildLogCard(context, logs[index]),
    );
  }

  Widget _buildLogCard(BuildContext context, IntruderLog log) {
    return Container(
      padding: IntruderLogsStyles.cardPadding,
      decoration: IntruderLogsStyles.cardDecoration,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildThumbnail(log),
          const SizedBox(width: 14),
          Expanded(child: _buildLogDetails(log)),
          IconButton(
            tooltip: 'Xóa nhật ký',
            onPressed: () => _confirmDeleteLog(context, log.id),
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(IntruderLog log) {
    final imageBytes = viewModel.decryptedImages[log.id] ??
        viewModel.decryptedImages[log.encryptedFileName];

    if (imageBytes == null || imageBytes.isEmpty) {
      return Container(
        width: IntruderLogsStyles.thumbnailWidth,
        height: IntruderLogsStyles.thumbnailHeight,
        decoration: IntruderLogsStyles.thumbnailPlaceholderDecoration,
        child: const Icon(
          Icons.no_photography_outlined,
          size: 28,
          color: AppColors.textSecondary,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(IntruderLogsStyles.thumbnailRadius),
      child: Image.memory(
        imageBytes,
        width: IntruderLogsStyles.thumbnailWidth,
        height: IntruderLogsStyles.thumbnailHeight,
        fit: BoxFit.cover,
      ),
    );
  }

  Widget _buildLogDetails(IntruderLog log) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.schedule_outlined,
              size: 15,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _formatTimestamp(log.capturedAt),
                style: IntruderLogsStyles.timestampStyle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Mã PIN đã thử',
          style: IntruderLogsStyles.pinLabelStyle,
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: IntruderLogsStyles.pinBadgeDecoration,
          child: Text(
            log.attemptedPin,
            style: IntruderLogsStyles.pinValueStyle,
          ),
        ),
      ],
    );
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString().padLeft(4, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  Future<void> _confirmDeleteLog(BuildContext context, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Xóa nhật ký này?',
          style: IntruderLogsStyles.appBarTitleStyle,
        ),
        content: const Text(
          'Ảnh chụp và thông tin lần nhập sai mã PIN này sẽ bị xóa vĩnh viễn.',
          style: IntruderLogsStyles.emptySubtitleStyle,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: IntruderLogsStyles.dangerDialogButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await viewModel.deleteLog(id);
    }
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Xóa toàn bộ nhật ký?',
          style: IntruderLogsStyles.appBarTitleStyle,
        ),
        content: const Text(
          'Tất cả ảnh chụp và lịch sử nhập sai mã PIN sẽ bị xóa vĩnh viễn.',
          style: IntruderLogsStyles.emptySubtitleStyle,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: IntruderLogsStyles.dangerDialogButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await viewModel.clearAll();
    }
  }
}
