import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/vault_action_dialogs.dart';
import '../view_models/media_viewer_view_model.dart';
import 'media_viewer_styles.dart';

/// Callback signature for picking an export destination directory.
typedef MediaExportDirectoryPicker = Future<String?> Function();

/// Viewer screen for decrypted images with Crisp Light Mode and OLED toggle.
class MediaViewerScreen extends StatelessWidget {
  final MediaViewerViewModel viewModel;

  final VoidCallback onDeleted;
  final MediaExportDirectoryPicker? onPickDirectory;
  const MediaViewerScreen({
    required this.viewModel,
    required this.onDeleted,
    this.onPickDirectory,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final isDark = viewModel.isDarkCanvas;
        return Scaffold(
          backgroundColor: isDark
              ? MediaViewerStyles.oledCanvas
              : AppColors.surface,
          appBar: _buildAppBar(isDark),
          body: SafeArea(child: _buildBody(context, isDark)),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    final iconColor = isDark
        ? MediaViewerStyles.oledText
        : AppColors.textPrimary;
    return AppBar(
      backgroundColor: isDark
          ? MediaViewerStyles.oledCanvas
          : AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: IconThemeData(color: iconColor),
      title: Text(
        viewModel.item.originalName,
        style: isDark
            ? MediaViewerStyles.appBarTitleDark
            : MediaViewerStyles.appBarTitleLight,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        IconButton(
          icon: Icon(
            isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            color: iconColor,
          ),
          tooltip: isDark ? 'Nền sáng' : 'Nền tối OLED',
          onPressed: viewModel.toggleDarkCanvas,
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, bool isDark) {
    return Column(
      children: [
        if (viewModel.errorMessage != null)
          _buildErrorBanner(viewModel.errorMessage!),
        Expanded(child: _buildCanvas()),
        _buildBottomBar(context, isDark),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: isDark
          ? MediaViewerStyles.bottomBarDark
          : MediaViewerStyles.bottomBarLight,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: viewModel.isLoading
                  ? null
                  : () => _handleUnhide(context),
              style: MediaViewerStyles.exportButtonStyle(isDark),
              icon: const Icon(Icons.lock_open_outlined, size: 18),
              label: const Text('Bỏ ẩn'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: viewModel.isLoading
                  ? null
                  : () => _handleExport(context),
              style: MediaViewerStyles.exportButtonStyle(isDark),
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Xuất'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: viewModel.isLoading
                  ? null
                  : () => _confirmDelete(context),
              style: MediaViewerStyles.deleteButtonStyle,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCanvas() {
    if (viewModel.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    final bytes = viewModel.imageBytes;
    if (bytes == null) {
      return const Center(
        child: Text(
          'Không thể hiển thị hình ảnh',
          style: MediaViewerStyles.emptyTextStyle,
        ),
      );
    }

    return Center(
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 5.0,
        child: Image.memory(bytes, fit: BoxFit.contain),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: MediaViewerStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: MediaViewerStyles.errorTextStyle),
          ),
        ],
      ),
    );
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
            style: MediaViewerStyles.deleteButtonStyle,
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

  Future<void> _handleExport(BuildContext context) async {
    final dir = onPickDirectory != null
        ? await onPickDirectory!()
        : (await AutoLockGuard.runWithoutAutoLock(
            () => FilePicker.pickDirectory(),
          ))?.toFilePath();
    if (dir == null || dir.isEmpty) return;

    await viewModel.exportTo(dir);
    if (context.mounted && viewModel.errorMessage == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã xuất tệp ra thiết bị')));
    }
  }

  Future<void> _handleUnhide(BuildContext context) async {
    final choice = await VaultActionDialogs.askUnhideDestination(
      context,
      itemCount: 1,
      originalHint:
          viewModel.item.sourceAlbum ?? viewModel.item.sourceRelativePath,
    );
    if (choice == null || !context.mounted) return;

    String? customDir;
    if (choice == UnhideDestinationChoice.customDirectory) {
      customDir = onPickDirectory != null
          ? await onPickDirectory!()
          : (await AutoLockGuard.runWithoutAutoLock(
              () => FilePicker.pickDirectory(),
            ))?.toFilePath();
      if (customDir == null || customDir.isEmpty) return;
    }

    final result = await viewModel.unhideItem(customDir: customDir);
    if (result != null && context.mounted && viewModel.errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã bỏ ẩn về ${result.destinations.first}')),
      );
      onDeleted();
    }
  }
}
