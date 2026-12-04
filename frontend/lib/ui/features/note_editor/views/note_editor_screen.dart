import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../view_models/note_editor_view_model.dart';
import 'note_editor_styles.dart';

/// Crisp Light Mode editor screen for creating and editing encrypted notes.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    required this.viewModel,
    required this.onSavedOrDeleted,
    super.key,
  });

  final NoteEditorViewModel viewModel;
  final VoidCallback onSavedOrDeleted;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.viewModel.title);
    _contentController = TextEditingController(text: widget.viewModel.content);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _buildAppBar(context),
          body: SafeArea(child: _buildBody()),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final isSaving = widget.viewModel.isSaving;
    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: const IconThemeData(color: AppColors.textPrimary),
      title: Text(
        widget.viewModel.isNewNote ? 'Ghi chú mới' : 'Chỉnh sửa ghi chú',
        style: NoteEditorStyles.appBarTitleStyle,
      ),
      actions: [
        if (!widget.viewModel.isNewNote)
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
            tooltip: 'Xóa ghi chú',
            onPressed: isSaving ? null : () => _confirmDelete(context),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton(
            onPressed: isSaving ? null : _handleSave,
            style: NoteEditorStyles.saveButtonStyle,
            child: const Text('Lưu'),
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    return Column(
      children: [
        if (widget.viewModel.isSaving)
          const LinearProgressIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.surfaceVariant,
            minHeight: 2,
          ),
        if (widget.viewModel.errorMessage != null)
          _buildErrorBanner(widget.viewModel.errorMessage!),
        Expanded(child: _buildEditorFields()),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: NoteEditorStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: NoteEditorStyles.errorTextStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorFields() {
    return Padding(
      padding: NoteEditorStyles.screenPadding,
      child: Column(
        children: [
          TextField(
            controller: _titleController,
            onChanged: widget.viewModel.setTitle,
            style: NoteEditorStyles.titleInputStyle,
            textInputAction: TextInputAction.next,
            decoration: NoteEditorStyles.inputDecoration('Tiêu đề ghi chú'),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TextField(
              controller: _contentController,
              onChanged: widget.viewModel.setContent,
              style: NoteEditorStyles.contentInputStyle,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration:
                  NoteEditorStyles.inputDecoration('Nội dung ghi chú bí mật...'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSave() async {
    final saved = await widget.viewModel.save();
    if (saved && mounted) {
      widget.onSavedOrDeleted();
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Xác nhận xóa'),
        content: const Text('Bạn có chắc muốn xóa vĩnh viễn ghi chú này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: NoteEditorStyles.deleteButtonStyle,
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final deleted = await widget.viewModel.delete();
    if (deleted && mounted) {
      widget.onSavedOrDeleted();
    }
  }
}
