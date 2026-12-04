import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../domain/models/vault_folder.dart';
import '../../../../domain/models/vault_item.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/vault_folders_view_model.dart';
import 'vault_folders_styles.dart';

/// Callback signature for picking files to import into the vault.
typedef VaultFilesPicker = Future<List<String>?> Function(VaultItemType type);

/// Crisp Light Mode main vault screen displaying encrypted folders in a 2-column grid.
class VaultFoldersScreen extends StatelessWidget {
  const VaultFoldersScreen({
    required this.viewModel,
    required this.onFolderTap,
    required this.onLockTap,
    required this.onSettingsTap,
    this.onPickFiles,
    super.key,
  });

  final VaultFoldersViewModel viewModel;
  final ValueChanged<VaultFolder> onFolderTap;
  final VoidCallback onLockTap;
  final VoidCallback onSettingsTap;
  final VaultFilesPicker? onPickFiles;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _buildAppBar(context),
          body: _UpdateDownloadedListener(
            viewModel: viewModel,
            child: SafeArea(child: _buildBody(context)),
          ),
          floatingActionButton: _buildImportFab(context),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleSpacing: 16,
      title: Row(
        children: [
          const Flexible(
            child: Text(
              'Kho riêng tư',
              style: VaultFoldersStyles.appBarTitleStyle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          _buildOfflineBadge(),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.lock_outline, color: AppColors.textPrimary),
          tooltip: 'Khóa nhanh',
          onPressed: onLockTap,
        ),
        IconButton(
          icon: const Icon(
            Icons.settings_outlined,
            color: AppColors.textPrimary,
          ),
          tooltip: 'Cài đặt',
          onPressed: onSettingsTap,
        ),
      ],
    );
  }

  Widget _buildOfflineBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: VaultFoldersStyles.offlineBadgeDecoration,
      child: const Text(
        '100% Offline',
        style: VaultFoldersStyles.offlineBadgeTextStyle,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (viewModel.isLoading && viewModel.folders.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    return Column(
      children: [
        if (viewModel.isBusy)
          const LinearProgressIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.surfaceVariant,
            minHeight: 2,
          ),
        if (viewModel.errorMessage != null)
          _buildErrorBanner(viewModel.errorMessage!),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: viewModel.loadFolders,
            child: _buildFolderGrid(context),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: VaultFoldersStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: VaultFoldersStyles.errorTextStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildFolderGrid(BuildContext context) {
    final folders = viewModel.folders;
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: VaultFoldersStyles.gridPadding,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: VaultFoldersStyles.gridSpacing,
        crossAxisSpacing: VaultFoldersStyles.gridSpacing,
        childAspectRatio: 1.08,
      ),
      itemCount: folders.length + 1,
      itemBuilder: (context, index) {
        if (index == folders.length) {
          return _CreateFolderCard(
            onTap: () => _showCreateFolderDialog(context),
          );
        }
        final folder = folders[index];
        return _FolderGridCard(
          folder: folder,
          onTap: () => onFolderTap(folder),
          onDeleteTap: folder.isSystem
              ? null
              : () => _confirmDeleteFolder(context, folder),
        );
      },
    );
  }

  Widget _buildImportFab(BuildContext context) {
    return FloatingActionButton(
      onPressed: viewModel.isBusy ? null : () => _showImportSheet(context),
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      tooltip: 'Nhập',
      child: const Icon(Icons.add),
    );
  }

  Future<void> _showImportSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _ImportBottomSheet(
        onPickMedia: () {
          Navigator.of(sheetContext).pop();
          _showMediaTypePicker(context);
        },
        onPickDocument: () {
          Navigator.of(sheetContext).pop();
          _pickAndImport(context, VaultItemType.document);
        },
        onCreateNote: () {
          Navigator.of(sheetContext).pop();
          _showCreateNoteDialog(context);
        },
        onCreateFolder: () {
          Navigator.of(sheetContext).pop();
          _showCreateFolderDialog(context);
        },
      ),
    );
  }

  Future<void> _showMediaTypePicker(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Chọn loại phương tiện'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined, color: AppColors.primary),
              title: const Text('Nhập Ảnh'),
              onTap: () {
                Navigator.of(dialogContext).pop();
                _pickAndImport(context, VaultItemType.image);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined, color: AppColors.warning),
              title: const Text('Nhập Video'),
              onTap: () {
                Navigator.of(dialogContext).pop();
                _pickAndImport(context, VaultItemType.video);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndImport(BuildContext context, VaultItemType type) async {
    final targetFolder = _findFolderForItemType(type);
    if (targetFolder == null) return;

    final usedDefaultPicker = onPickFiles == null;
    final paths = usedDefaultPicker
        ? await _defaultPickFiles(type)
        : await onPickFiles!(type);
    if (paths == null || paths.isEmpty) return;

    final importedCount = await viewModel.importFiles(
      folderId: targetFolder.id,
      paths: paths,
      type: type,
    );
    if (usedDefaultPicker) {
      await _clearPickerCache(paths);
    }
    if (importedCount > 0 && context.mounted) {
      await _showImportReminderDialog(context, importedCount);
    }
  }

  Future<void> _clearPickerCache(List<String> paths) async {
    try {
      for (final path in paths) {
        if (path.contains('file_picker')) {
          final tempFile = File(path);
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        }
      }
      await FilePicker.clearTemporaryFiles();
    } catch (_) {
      // Ignore cache cleanup errors to avoid blocking completed imports.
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

  Future<List<String>?> _defaultPickFiles(VaultItemType type) async {
    final fileType = switch (type) {
      VaultItemType.image => FileType.image,
      VaultItemType.video => FileType.video,
      VaultItemType.document => FileType.any,
    };
    final files = await FilePicker.pickFiles(type: fileType);
    return files.map((file) => file.path).whereType<String>().toList();
  }

  VaultFolder? _findFolderForItemType(VaultItemType type) {
    final targetType = type.name;
    final systemType = 'system_$targetType';
    for (final folder in viewModel.folders) {
      if (folder.type == targetType || folder.type == systemType) {
        return folder;
      }
    }
    return viewModel.folders.isNotEmpty ? viewModel.folders.first : null;
  }

  VaultFolder? _findNoteFolder() {
    for (final folder in viewModel.folders) {
      if (folder.type == 'note' || folder.type == 'system_note') {
        return folder;
      }
    }
    return viewModel.folders.isNotEmpty ? viewModel.folders.first : null;
  }

  Future<void> _showCreateFolderDialog(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateFolderDialog(),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      await viewModel.createFolder(trimmed);
    }
  }

  Future<void> _showCreateNoteDialog(BuildContext context) async {
    final noteFolder = _findNoteFolder();
    if (noteFolder == null) return;

    final result = await showDialog<({String title, String content})>(
      context: context,
      builder: (_) => const _CreateNoteDialog(),
    );
    if (result == null) return;

    final title = result.title.trim();
    final content = result.content.trim();
    if (title.isNotEmpty || content.isNotEmpty) {
      await viewModel.createQuickNote(
        folderId: noteFolder.id,
        title: title.isEmpty ? 'Ghi chú mới' : title,
        content: content,
      );
    }
  }

  Future<void> _confirmDeleteFolder(
    BuildContext context,
    VaultFolder folder,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Xóa thư mục?'),
        content: Text('Bạn có chắc muốn xóa thư mục "${folder.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await viewModel.deleteFolder(folder.id);
    }
  }
}

class _FolderGridCard extends StatelessWidget {
  const _FolderGridCard({
    required this.folder,
    required this.onTap,
    this.onDeleteTap,
  });

  final VaultFolder folder;
  final VoidCallback onTap;
  final VoidCallback? onDeleteTap;

  @override
  Widget build(BuildContext context) {
    final visual = _visualForType(folder.type);
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(VaultFoldersStyles.cardRadius),
      child: InkWell(
        onTap: onTap,
        onLongPress: onDeleteTap,
        borderRadius: BorderRadius.circular(VaultFoldersStyles.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: VaultFoldersStyles.folderCardDecoration.copyWith(
            color: Colors.transparent,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildIconBadge(visual),
                  if (onDeleteTap != null)
                    InkWell(
                      onTap: onDeleteTap,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                folder.name,
                style: VaultFoldersStyles.folderNameStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '${folder.itemCount} mục',
                style: VaultFoldersStyles.folderCountStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconBadge(_FolderVisual visual) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: visual.backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(visual.icon, color: visual.iconColor, size: 24),
    );
  }

  _FolderVisual _visualForType(String type) {
    final normalizedType = type.startsWith('system_')
        ? type.substring('system_'.length)
        : type;
    return switch (normalizedType) {
      'image' => const _FolderVisual(
          icon: Icons.photo_library_outlined,
          iconColor: AppColors.primary,
          backgroundColor: VaultFoldersStyles.imageTileBg,
        ),
      'video' => const _FolderVisual(
          icon: Icons.videocam_outlined,
          iconColor: AppColors.warning,
          backgroundColor: VaultFoldersStyles.videoTileBg,
        ),
      'document' => const _FolderVisual(
          icon: Icons.description_outlined,
          iconColor: AppColors.textPrimary,
          backgroundColor: VaultFoldersStyles.documentTileBg,
        ),
      'note' => const _FolderVisual(
          icon: Icons.sticky_note_2_outlined,
          iconColor: AppColors.warning,
          backgroundColor: VaultFoldersStyles.noteTileBg,
        ),
      _ => const _FolderVisual(
          icon: Icons.folder_outlined,
          iconColor: AppColors.primary,
          backgroundColor: VaultFoldersStyles.imageTileBg,
        ),
    };
  }
}

class _FolderVisual {
  const _FolderVisual({
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
}

class _CreateFolderCard extends StatelessWidget {
  const _CreateFolderCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(VaultFoldersStyles.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(VaultFoldersStyles.cardRadius),
        child: CustomPaint(
          painter: const DashedBorderPainter(),
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.create_new_folder_outlined,
                  size: 32,
                  color: AppColors.primary,
                ),
                SizedBox(height: 8),
                Text(
                  'Tạo thư mục',
                  style: VaultFoldersStyles.createFolderTextStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImportBottomSheet extends StatelessWidget {
  const _ImportBottomSheet({
    required this.onPickMedia,
    required this.onPickDocument,
    required this.onCreateNote,
    required this.onCreateFolder,
  });

  final VoidCallback onPickMedia;
  final VoidCallback onPickDocument;
  final VoidCallback onCreateNote;
  final VoidCallback onCreateFolder;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thêm vào kho', style: VaultFoldersStyles.sheetTitleStyle),
            const SizedBox(height: 12),
            _buildOption(
              icon: Icons.perm_media_outlined,
              color: AppColors.primary,
              title: 'Nhập Ảnh / Video',
              subtitle: 'Mã hóa ảnh hoặc video từ thiết bị',
              onTap: onPickMedia,
            ),
            _buildOption(
              icon: Icons.upload_file_outlined,
              color: AppColors.textPrimary,
              title: 'Nhập Tài liệu',
              subtitle: 'Lưu trữ PDF, văn bản và tệp riêng tư',
              onTap: onPickDocument,
            ),
            _buildOption(
              icon: Icons.note_add_outlined,
              color: AppColors.warning,
              title: 'Tạo Ghi chú mới',
              subtitle: 'Viết ghi chú được mã hóa hoàn toàn',
              onTap: onCreateNote,
            ),
            _buildOption(
              icon: Icons.create_new_folder_outlined,
              color: AppColors.primary,
              title: 'Tạo Thư mục mới',
              subtitle: 'Phân loại tệp theo chủ đề riêng',
              onTap: onCreateFolder,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(title, style: VaultFoldersStyles.sheetOptionTitleStyle),
      subtitle: Text(
        subtitle,
        style: VaultFoldersStyles.sheetOptionSubtitleStyle,
      ),
      onTap: onTap,
    );
  }
}

/// Dialog for creating a new folder, managing its own controller lifecycle.
class _CreateFolderDialog extends StatefulWidget {
  const _CreateFolderDialog();

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      title: const Text('Tạo thư mục mới'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: 'Nhập tên thư mục',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          style: VaultFoldersStyles.primaryDialogButtonStyle,
          child: const Text('Tạo'),
        ),
      ],
    );
  }
}

/// Dialog for creating a quick note, managing its own controller lifecycles.
class _CreateNoteDialog extends StatefulWidget {
  const _CreateNoteDialog();

  @override
  State<_CreateNoteDialog> createState() => _CreateNoteDialogState();
}

class _CreateNoteDialogState extends State<_CreateNoteDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _contentController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      title: const Text('Tạo ghi chú mới'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titleController,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Tiêu đề',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contentController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Nội dung bí mật...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            title: _titleController.text,
            content: _contentController.text,
          )),
          style: VaultFoldersStyles.primaryDialogButtonStyle,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

/// Shows a one-time SnackBar when a background Play update finishes downloading.
class _UpdateDownloadedListener extends StatefulWidget {
  const _UpdateDownloadedListener({
    required this.viewModel,
    required this.child,
  });

  final VaultFoldersViewModel viewModel;
  final Widget child;

  @override
  State<_UpdateDownloadedListener> createState() =>
      _UpdateDownloadedListenerState();
}

class _UpdateDownloadedListenerState extends State<_UpdateDownloadedListener> {
  bool _hasShownPrompt = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_checkAndShowPrompt);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAndShowPrompt());
  }

  @override
  void didUpdateWidget(_UpdateDownloadedListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_checkAndShowPrompt);
      widget.viewModel.addListener(_checkAndShowPrompt);
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_checkAndShowPrompt);
    super.dispose();
  }

  void _checkAndShowPrompt() {
    if (!mounted || _hasShownPrompt || !widget.viewModel.isUpdateDownloaded) {
      return;
    }
    _hasShownPrompt = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Đã tải bản cập nhật mới'),
          action: SnackBarAction(
            label: 'Khởi động lại',
            onPressed: widget.viewModel.completeUpdate,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
