import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../../domain/models/vault_folder.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../../domain/models/vault_note.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/vault_action_dialogs.dart';
import '../view_models/folder_detail_view_model.dart';
import 'folder_detail_styles.dart';

/// Callback signature for picking files inside [FolderDetailScreen].
typedef FolderFilesPicker = Future<List<String>?> Function(VaultItemType type);

/// Callback signature for picking an export destination directory.
typedef ExportDirectoryPicker = Future<String?> Function();

/// Crisp Light Mode screen showing items or encrypted notes inside a vault folder.
class FolderDetailScreen extends StatelessWidget {
  const FolderDetailScreen({
    required this.viewModel,
    required this.onItemTap,
    required this.onNoteTap,
    required this.onLockTap,
    this.onCreateNoteTap,
    this.onPickFiles,
    this.onPickDirectory,
    super.key,
  });

  final FolderDetailViewModel viewModel;
  final ValueChanged<VaultItem> onItemTap;
  final ValueChanged<VaultNote> onNoteTap;
  final VoidCallback onLockTap;
  final VoidCallback? onCreateNoteTap;
  final FolderFilesPicker? onPickFiles;
  final ExportDirectoryPicker? onPickDirectory;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _buildAppBar(context),
          body: SafeArea(child: _buildBody(context)),
          floatingActionButton: _buildImportFab(context),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    if (viewModel.isSelectionMode) {
      return _buildSelectionAppBar();
    }

    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      title: Text(
        viewModel.folder.name,
        style: FolderDetailStyles.appBarTitleStyle,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        TextButton(
          onPressed: viewModel.toggleSelectionMode,
          child: const Text(
            'Chọn',
            style: FolderDetailStyles.appBarActionTextStyle,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.lock_outline, color: AppColors.textPrimary),
          tooltip: 'Khóa nhanh',
          onPressed: onLockTap,
        ),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.close, color: AppColors.textPrimary),
        tooltip: 'Hủy chọn',
        onPressed: viewModel.toggleSelectionMode,
      ),
      title: Text(
        '${viewModel.selectedIds.length} đã chọn',
        style: FolderDetailStyles.appBarTitleStyle,
      ),
      actions: [
        TextButton(
          onPressed: viewModel.selectAll,
          child: const Text(
            'Chọn tất cả',
            style: FolderDetailStyles.appBarActionTextStyle,
          ),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final isEmpty = viewModel.isNoteFolder
        ? viewModel.notes.isEmpty
        : viewModel.items.isEmpty;

    if (viewModel.isLoading && isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    return Column(
      children: [
        if (viewModel.isBusy) ...[
          LinearProgressIndicator(
            value: viewModel.progress,
            color: AppColors.primary,
            backgroundColor: AppColors.surfaceVariant,
            minHeight: 3,
          ),
          if (viewModel.progressText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      viewModel.progressText!,
                      style: FolderDetailStyles.itemMetaStyle,
                    ),
                  ),
                  TextButton(
                    onPressed:
                        viewModel.isCancelling ? null : viewModel.cancelOperation,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Hủy'),
                  ),
                ],
              ),
            ),
        ],
        if (viewModel.errorMessage != null)
          _buildErrorBanner(viewModel.errorMessage!),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: viewModel.loadContent,
            child: isEmpty ? _buildEmptyState() : _buildContentList(),
          ),
        ),
        if (viewModel.isSelectionMode) _buildSelectionActionBar(context),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: FolderDetailStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: FolderDetailStyles.errorTextStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 120),
        Icon(Icons.folder_open_outlined, size: 48, color: AppColors.textSecondary),
        SizedBox(height: 12),
        Center(
          child: Text('Thư mục trống', style: FolderDetailStyles.emptyTitleStyle),
        ),
        SizedBox(height: 4),
        Center(
          child: Text(
            'Chưa có nội dung nào trong thư mục này.',
            style: FolderDetailStyles.emptySubtitleStyle,
          ),
        ),
      ],
    );
  }

  Widget? _buildImportFab(BuildContext context) {
    if (viewModel.isSelectionMode) {
      return null;
    }
    if (viewModel.isNoteFolder) {
      if (onCreateNoteTap == null) return null;
      return FloatingActionButton(
        onPressed: viewModel.isBusy ? null : onCreateNoteTap,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        tooltip: 'Tạo ghi chú mới',
        child: const Icon(Icons.note_add_outlined),
      );
    }
    return FloatingActionButton(
      onPressed: viewModel.isBusy ? null : () => _handleImport(context),
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      tooltip: 'Nhập tệp',
      child: const Icon(Icons.add),
    );
  }

  Widget _buildContentList() {
    final listPadding = viewModel.isSelectionMode
        ? FolderDetailStyles.screenPadding
        : FolderDetailStyles.contentPaddingWithFab;

    if (viewModel.isNoteFolder) {
      return _buildNotesList(listPadding);
    }
    return _buildItemsGrid(listPadding);
  }

  Widget _buildNotesList(EdgeInsets listPadding) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: listPadding,
      itemCount: viewModel.notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final note = viewModel.notes[index];
        return _NoteCard(
          note: note,
          isSelectionMode: viewModel.isSelectionMode,
          isSelected: viewModel.selectedIds.contains(note.id),
          onTap: () => _handleNoteTap(note),
          onLongPress: () => _startSelectionWith(note.id),
        );
      },
    );
  }

  Widget _buildItemsGrid(EdgeInsets listPadding) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: listPadding,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: FolderDetailStyles.gridSpacing,
        crossAxisSpacing: FolderDetailStyles.gridSpacing,
        childAspectRatio: FolderDetailStyles.gridChildAspectRatio,
      ),
      itemCount: viewModel.items.length,
      itemBuilder: (context, index) {
        final item = viewModel.items[index];
        final supportsThumb =
            item.type == VaultItemType.image ||
            item.type == VaultItemType.video;
        final thumbnailBytes = supportsThumb
            ? viewModel.thumbnailFor(item.id)
            : null;
        if (supportsThumb && thumbnailBytes == null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => viewModel.loadThumbnail(item),
          );
        }
        return _ItemGridCard(
          key: ValueKey(item.id),
          item: item,
          thumbnailBytes: thumbnailBytes,
          isSelectionMode: viewModel.isSelectionMode,
          isSelected: viewModel.selectedIds.contains(item.id),
          onTap: () => _handleItemTap(item),
          onLongPress: () => _startSelectionWith(item.id),
        );
      },
    );
  }

  Widget _buildSelectionActionBar(BuildContext context) {
    final hasSelection = viewModel.selectedIds.isNotEmpty;
    final canExport = hasSelection && !viewModel.isNoteFolder && !viewModel.isBusy;
    final canMove =
        hasSelection && viewModel.moveTargets.isNotEmpty && !viewModel.isBusy;
    final canDelete = hasSelection && !viewModel.isBusy;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: FolderDetailStyles.bottomActionBarDecoration,
      child: Row(
        children: [
          if (canExport || !viewModel.isNoteFolder) ...[
            Expanded(
              child: OutlinedButton(
                onPressed: canExport ? () => _handleUnhide(context) : null,
                style: FolderDetailStyles.secondaryActionStyle,
                child: const Text('Bỏ ẩn', overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: OutlinedButton(
              onPressed: canExport ? () => _handleExport(context) : null,
              style: FolderDetailStyles.secondaryActionStyle,
              child: const Text('Xuất', overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton(
              onPressed: canMove ? () => _showMoveDialog(context) : null,
              style: FolderDetailStyles.secondaryActionStyle,
              child: const Text('Di chuyển', overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: canDelete ? () => _confirmDelete(context) : null,
              style: FolderDetailStyles.deleteActionStyle,
              child: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }

  void _handleItemTap(VaultItem item) {
    if (viewModel.isSelectionMode) {
      viewModel.toggleSelect(item.id);
      return;
    }
    onItemTap(item);
  }

  void _handleNoteTap(VaultNote note) {
    if (viewModel.isSelectionMode) {
      viewModel.toggleSelect(note.id);
      return;
    }
    onNoteTap(note);
  }

  void _startSelectionWith(String id) {
    if (!viewModel.isSelectionMode) {
      viewModel.toggleSelectionMode();
    }
    viewModel.toggleSelect(id);
  }

  Future<void> _handleImport(BuildContext context) async {
    final type = await _resolveImportType(context);
    if (type == null || !context.mounted) return;
    if (onPickFiles != null) {
      final paths = await onPickFiles!(type);
      if (paths == null || paths.isEmpty) return;
      final importedCount = await viewModel.importFiles(paths, type);
      if (importedCount > 0 && context.mounted) {
        await _showImportReminderDialog(context, importedCount);
      }
      return;
    }

    final deps = VaultActionDialogs.maybeDependencies(context);
    if (deps != null && (Platform.isAndroid || Platform.isIOS)) {
      if (type == VaultItemType.document) {
        await _importDocumentsWithSaf(context, deps);
        return;
      }
      await _importFromNativeGallery(context, type, deps);
      return;
    }

    await _fallbackPickAndImport(context, type);
  }

  Future<void> _importFromNativeGallery(
    BuildContext context,
    VaultItemType type,
    dynamic deps,
  ) async {
    final selection = await VaultActionDialogs.pickFromNativeGallery(
      context,
      type,
      nativeMediaService: deps.nativeMediaService,
      onFallbackFilePicker: () => _fallbackPickAndImport(context, type),
    );
    if (selection == null || selection.entries.isEmpty) return;
    final result = await viewModel.hideGalleryEntries(
      selection.entries,
      type,
      deleteOriginals: selection.deleteOriginals,
    );
    if (result != null &&
        (result.importedCount > 0 || result.skippedDuplicateCount > 0) &&
        context.mounted) {
      await VaultActionDialogs.showHideResultDialog(
        context,
        result,
        requestedDelete: selection.deleteOriginals,
      );
    }
  }

  Future<void> _importDocumentsWithSaf(
    BuildContext context,
    dynamic deps,
  ) async {
    final entries = await AutoLockGuard.runWithoutAutoLock(
      () => deps.nativeMediaService.pickDocumentsWithSaf(allowMultiple: true),
    );
    if (entries.isEmpty) return;
    final result = await viewModel.hideSafDocuments(entries);
    if (result != null &&
        (result.importedCount > 0 || result.skippedDuplicateCount > 0) &&
        context.mounted) {
      await VaultActionDialogs.showHideResultDialog(
        context,
        result,
        requestedDelete: true,
      );
    }
  }

  Future<void> _fallbackPickAndImport(
    BuildContext context,
    VaultItemType type,
  ) async {
    final paths = await _defaultPickFiles(type);
    if (paths == null || paths.isEmpty) return;
    var importedCount = 0;
    try {
      importedCount = await viewModel.importFiles(paths, type);
    } finally {
      if (context.mounted) {
        await VaultActionDialogs.clearPickerCache(context, paths);
      }
    }
    if (importedCount > 0 && context.mounted) {
      await _showImportReminderDialog(context, importedCount);
    }
  }

  Future<void> _handleUnhide(BuildContext context) async {
    final count = viewModel.selectedIds.length;
    final choice = await VaultActionDialogs.askUnhideDestination(
      context,
      itemCount: count,
    );
    if (choice == null || !context.mounted) return;

    String? customDir;
    if (choice == UnhideDestinationChoice.customDirectory) {
      customDir = onPickDirectory != null
          ? await onPickDirectory!()
          : (await AutoLockGuard.runWithoutAutoLock(
              () => FilePicker.pickDirectory(),
            ))
              ?.toFilePath();
      if (customDir == null || customDir.isEmpty) return;
    }

    final result = await viewModel.unhideSelected(customDir: customDir);
    if (result != null &&
        result.restoredCount > 0 &&
        result.destinations.isNotEmpty &&
        context.mounted &&
        viewModel.errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã bỏ ẩn ${result.restoredCount} mục về ${result.destinations.first}',
          ),
        ),
      );
    }
  }

  Future<void> _showImportReminderDialog(
    BuildContext context,
    int importedCount,
  ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Đã mã hóa vào két an toàn'),
        content: Text(
          'Đã ẩn $importedCount tệp vào két.\n\n'
          'Lưu ý: Android/iOS không cho phép ứng dụng tự xóa tệp gốc. '
          'Hãy mở Thư viện ảnh (và Thùng rác) để xóa bản gốc nếu muốn ẩn hoàn toàn.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  Future<VaultItemType?> _resolveImportType(BuildContext context) async {
    return switch (viewModel.folder.type) {
      'image' || 'system_image' => VaultItemType.image,
      'video' || 'system_video' => VaultItemType.video,
      'document' || 'system_document' => VaultItemType.document,
      _ => VaultActionDialogs.askImportItemType(context),
    };
  }

  Future<List<String>?> _defaultPickFiles(VaultItemType type) async {
    final fileType = switch (type) {
      VaultItemType.image => FileType.image,
      VaultItemType.video => FileType.video,
      VaultItemType.document => FileType.any,
    };
    final files = await AutoLockGuard.runWithoutAutoLock(
      () => FilePicker.pickFiles(type: fileType),
    );
    return files.map((file) => file.path).whereType<String>().toList();
  }

  Future<void> _handleExport(BuildContext context) async {
    final dir = onPickDirectory != null
        ? await onPickDirectory!()
        : (await AutoLockGuard.runWithoutAutoLock(
            () => FilePicker.pickDirectory(),
          ))?.toFilePath();
    if (dir == null || dir.isEmpty) return;

    await viewModel.exportSelected(dir);
    if (context.mounted && viewModel.errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xuất tệp ra thiết bị')),
      );
    }
  }

  Future<void> _showMoveDialog(BuildContext context) async {
    final target = await showDialog<VaultFolder>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Di chuyển đến'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: viewModel.moveTargets.length,
            itemBuilder: (_, index) {
              final folder = viewModel.moveTargets[index];
              return ListTile(
                leading: const Icon(Icons.folder_outlined, color: AppColors.primary),
                title: Text(folder.name),
                onTap: () => Navigator.of(dialogContext).pop(folder),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
    if (target != null) {
      await viewModel.moveSelected(target.id);
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final count = viewModel.selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Xác nhận xóa'),
        content: Text('Bạn có chắc muốn xóa vĩnh viễn $count mục đã chọn?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FolderDetailStyles.deleteActionStyle,
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await viewModel.deleteSelected();
    }
  }
}

class _ItemGridCard extends StatelessWidget {
  const _ItemGridCard({
    super.key,
    required this.item,
    required this.thumbnailBytes,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final VaultItem item;
  final Uint8List? thumbnailBytes;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final decoration = isSelected
        ? FolderDetailStyles.selectedCardDecoration
        : FolderDetailStyles.itemCardDecoration;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(FolderDetailStyles.cardRadius),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(FolderDetailStyles.cardRadius),
        child: Container(
          decoration: decoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildPreviewArea()),
              Padding(
                padding: FolderDetailStyles.cardInfoPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.originalName,
                      style: FolderDetailStyles.itemTitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatBytes(item.sizeBytes),
                      style: FolderDetailStyles.itemMetaStyle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewArea() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildPreviewContent(),
        if (isSelectionMode)
          Positioned(
            top: 8,
            right: 8,
            child: _buildSelectionBadge(),
          ),
      ],
    );
  }

  Widget _buildPreviewContent() {
    return switch (item.type) {
      VaultItemType.image => _buildImagePreview(),
      VaultItemType.video => _buildVideoPreview(),
      VaultItemType.document => _buildDocumentPreview(),
    };
  }

  Widget _buildImagePreview() {
    if (thumbnailBytes != null) {
      return ClipRRect(
        borderRadius: FolderDetailStyles.thumbnailBorderRadius,
        child: Image.memory(
          thumbnailBytes!,
          fit: BoxFit.cover,
          cacheWidth: 320,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Container(
            decoration: FolderDetailStyles.imagePlaceholderDecoration,
            child: const Center(
              child: Icon(
                Icons.broken_image_outlined,
                size: 32,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: FolderDetailStyles.imagePlaceholderDecoration,
      child: const Center(
        child: Icon(
          Icons.image_outlined,
          size: 32,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildVideoPreview() {
    if (thumbnailBytes != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: FolderDetailStyles.thumbnailBorderRadius,
              child: Image.memory(
                thumbnailBytes!,
                fit: BoxFit.cover,
                cacheWidth: 320,
                gaplessPlayback: true,
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: FolderDetailStyles.videoThumbnailScrimDecoration,
            ),
          ),
          Center(child: _buildVideoPlayButton()),
          Positioned(left: 8, bottom: 8, child: _buildVideoLabelBadge()),
        ],
      );
    }

    return Container(
      decoration: FolderDetailStyles.videoPreviewDecoration,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildVideoPlayButton(),
          const SizedBox(height: 8),
          _buildVideoLabelBadge(),
        ],
      ),
    );
  }

  Widget _buildVideoPlayButton() {
    return Container(
      width: 44,
      height: 44,
      decoration: FolderDetailStyles.videoPlayButtonDecoration,
      child: const Icon(
        Icons.play_arrow_rounded,
        color: AppColors.onPrimary,
        size: 28,
      ),
    );
  }

  Widget _buildVideoLabelBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: FolderDetailStyles.videoLabelBadgeDecoration,
      child: const Text(
        'VIDEO',
        style: FolderDetailStyles.videoLabelTextStyle,
      ),
    );
  }

  Widget _buildDocumentPreview() {
    return Container(
      decoration: FolderDetailStyles.documentPreviewDecoration,
      child: Center(
        child: Container(
          width: 48,
          height: 48,
          decoration: FolderDetailStyles.documentIconBoxDecoration,
          child: const Icon(
            Icons.insert_drive_file_outlined,
            color: AppColors.textPrimary,
            size: 26,
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionBadge() {
    return Container(
      width: 26,
      height: 26,
      decoration: FolderDetailStyles.selectionBadgeDecoration,
      child: Icon(
        isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
        color: isSelected ? AppColors.primary : AppColors.textPrimary,
        size: 20,
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final VaultNote note;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final decoration = isSelected
        ? FolderDetailStyles.selectedCardDecoration
        : FolderDetailStyles.itemCardDecoration;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(FolderDetailStyles.cardRadius),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(FolderDetailStyles.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: decoration,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      style: FolderDetailStyles.noteTitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note.content,
                      style: FolderDetailStyles.notePreviewStyle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isSelectionMode) ...[
                const SizedBox(width: 12),
                Icon(
                  isSelected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color:
                      isSelected ? AppColors.primary : AppColors.textSecondary,
                  size: 22,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
