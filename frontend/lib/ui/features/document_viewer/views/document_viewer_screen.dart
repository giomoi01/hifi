import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/document_viewer_view_model.dart';
import 'document_viewer_styles.dart';

/// Callback signature for picking an export destination directory.
typedef DocumentExportDirectoryPicker = Future<String?> Function();

/// Crisp Light Mode viewer screen for encrypted documents and text previews.
class DocumentViewerScreen extends StatelessWidget {
  const DocumentViewerScreen({
    required this.viewModel,
    required this.onDeleted,
    this.onPickDirectory,
    super.key,
  });

  final DocumentViewerViewModel viewModel;
  final VoidCallback onDeleted;
  final DocumentExportDirectoryPicker? onPickDirectory;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _buildAppBar(),
          body: SafeArea(child: _buildBody(context)),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: const IconThemeData(color: AppColors.textPrimary),
      title: Text(
        viewModel.item.originalName,
        style: DocumentViewerStyles.appBarTitleStyle,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      children: [
        if (viewModel.errorMessage != null)
          _buildErrorBanner(viewModel.errorMessage!),
        Expanded(child: _buildContent()),
        _buildBottomBar(context),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: DocumentViewerStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: DocumentViewerStyles.errorTextStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (viewModel.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    return SingleChildScrollView(
      padding: DocumentViewerStyles.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildFileInfoCard(),
          const SizedBox(height: 16),
          _buildPreviewCard(),
        ],
      ),
    );
  }

  Widget _buildFileInfoCard() {
    final item = viewModel.item;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: DocumentViewerStyles.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.insert_drive_file_outlined,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.originalName,
                  style: DocumentViewerStyles.fileNameStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${item.mimeType} • ${_formatBytes(item.sizeBytes)}',
            style: DocumentViewerStyles.metaTextStyle,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: DocumentViewerStyles.badgeDecoration,
            child: const Text(
              'Đã mã hóa trong kho',
              style: DocumentViewerStyles.badgeTextStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewCard() {
    final text = viewModel.textPreview;
    if (text == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: DocumentViewerStyles.cardDecoration,
        child: const Text(
          'Tệp nhị phân không hỗ trợ xem trước văn bản trực tiếp. '
          'Vui lòng nhấn "Xuất" để mở bằng ứng dụng ngoài.',
          style: DocumentViewerStyles.metaTextStyle,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: DocumentViewerStyles.cardDecoration,
      child: SelectableText(
        text,
        style: DocumentViewerStyles.previewTextStyle,
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: DocumentViewerStyles.bottomBarDecoration,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed:
                  viewModel.isLoading ? null : () => _handleExport(context),
              style: DocumentViewerStyles.exportButtonStyle,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Xuất'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed:
                  viewModel.isLoading ? null : () => _confirmDelete(context),
              style: DocumentViewerStyles.deleteButtonStyle,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleExport(BuildContext context) async {
    final dir = onPickDirectory != null
        ? await onPickDirectory!()
        : (await AutoLockGuard.runWithoutAutoLock(
            () => FilePicker.pickDirectory(),
          ))?.toFilePath();
    if (dir == null || dir.isEmpty) return;

    await viewModel.exportTo(dir);
    if (context.mounted && viewModel.errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xuất tệp ra thiết bị')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Xác nhận xóa'),
        content: Text(
          'Bạn có chắc muốn xóa vĩnh viễn "${viewModel.item.originalName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: DocumentViewerStyles.deleteButtonStyle,
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await viewModel.deleteItem();
    if (context.mounted && viewModel.errorMessage == null) {
      onDeleted();
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
