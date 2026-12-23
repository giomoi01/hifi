import 'package:flutter/material.dart';

import '../../../../domain/models/vault_folder.dart';
import '../../../core/theme/app_colors.dart';
import 'vault_folders_styles.dart';

/// Bottom sheet presenting quick import and creation actions for the vault.
class VaultImportBottomSheet extends StatelessWidget {
  const VaultImportBottomSheet({
    required this.onPickMedia,
    required this.onPickDocument,
    required this.onCreateNote,
    required this.onCreateFolder,
    super.key,
  });

  final VoidCallback onPickMedia;
  final VoidCallback onPickDocument;
  final VoidCallback onCreateNote;
  final VoidCallback onCreateFolder;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDragHandle(),
            const SizedBox(height: 14),
            const Text('Thêm vào kho', style: VaultFoldersStyles.sheetTitleStyle),
            const SizedBox(height: 12),
            _buildOption(
              icon: Icons.perm_media_rounded,
              visual: VaultFoldersStyles.visualForType('image'),
              title: 'Nhập Ảnh / Video',
              subtitle: 'Mã hóa ảnh hoặc video từ thiết bị',
              onTap: onPickMedia,
            ),
            _buildOption(
              icon: Icons.upload_file_rounded,
              visual: VaultFoldersStyles.visualForType('document'),
              title: 'Nhập Tài liệu',
              subtitle: 'Lưu trữ PDF, văn bản và tệp riêng tư',
              onTap: onPickDocument,
            ),
            _buildOption(
              icon: Icons.note_add_rounded,
              visual: VaultFoldersStyles.visualForType('note'),
              title: 'Tạo Ghi chú mới',
              subtitle: 'Viết ghi chú được mã hóa hoàn toàn',
              onTap: onCreateNote,
            ),
            _buildOption(
              icon: Icons.create_new_folder_rounded,
              visual: VaultFoldersStyles.visualForType('custom'),
              title: 'Tạo Thư mục mới',
              subtitle: 'Phân loại tệp theo chủ đề riêng',
              onTap: onCreateFolder,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle() {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: VaultFoldersStyles.sheetHandleDecoration,
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required FolderCardVisual visual,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 44,
        height: 44,
        decoration: VaultFoldersStyles.sheetIconBadgeDecoration(
          visual.gradientColors,
          visual.shadowColor,
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
      title: Text(title, style: VaultFoldersStyles.sheetOptionTitleStyle),
      subtitle: Text(subtitle, style: VaultFoldersStyles.sheetOptionSubtitleStyle),
      onTap: onTap,
    );
  }
}

/// Dialog for creating a new custom vault folder.
class CreateFolderDialog extends StatefulWidget {
  const CreateFolderDialog({super.key});

  @override
  State<CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<CreateFolderDialog> {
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

/// Dialog for creating a quick encrypted note from the main vault screen.
class CreateNoteDialog extends StatefulWidget {
  const CreateNoteDialog({super.key});

  @override
  State<CreateNoteDialog> createState() => _CreateNoteDialogState();
}

class _CreateNoteDialogState extends State<CreateNoteDialog> {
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

/// Dialog letting the user choose which folder receives incoming shared files.
class ShareTargetFolderDialog extends StatelessWidget {
  const ShareTargetFolderDialog({
    required this.folders,
    required this.fileCount,
    super.key,
  });

  final List<VaultFolder> folders;
  final int fileCount;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text('Chọn thư mục lưu ($fileCount tệp)'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: folders.length,
          itemBuilder: (context, index) {
            final folder = folders[index];
            final visual = VaultFoldersStyles.visualForType(folder.type);
            return ListTile(
              leading: Icon(visual.icon, color: AppColors.primary),
              title: Text(folder.name),
              subtitle: Text('${folder.itemCount} mục'),
              onTap: () => Navigator.of(context).pop(folder),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Hủy'),
        ),
      ],
    );
  }
}
