import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/vault_action_dialogs.dart';
import '../view_models/document_viewer_view_model.dart';
import 'document_viewer_styles.dart';

/// Callback signature for picking an export destination directory.
typedef DocumentExportDirectoryPicker = Future<String?> Function();

/// Crisp Light Mode viewer screen for encrypted TXT, PDF, DOCX, and XLSX documents.
class DocumentViewerScreen extends StatefulWidget {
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
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  final TransformationController _pdfTransformController =
      TransformationController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _editController = TextEditingController();

  DocumentViewerViewModel get viewModel => widget.viewModel;

  @override
  void dispose() {
    _pdfTransformController.dispose();
    _searchController.dispose();
    _editController.dispose();
    super.dispose();
  }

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

  PreferredSizeWidget _buildAppBar(BuildContext context) {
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
      actions: _buildTextEditActions(context),
    );
  }

  List<Widget> _buildTextEditActions(BuildContext context) {
    if (!viewModel.isEditableText) return const [];
    if (viewModel.isEditingText) {
      return [
        IconButton(
          onPressed: viewModel.isSavingText
              ? null
              : () => viewModel.setEditingText(false),
          tooltip: 'Hủy sửa',
          icon: const Icon(Icons.close),
        ),
        IconButton(
          onPressed:
              viewModel.isSavingText ? null : () => _handleSaveText(context),
          tooltip: 'Lưu thay đổi',
          icon: const Icon(Icons.check, color: AppColors.primary),
        ),
      ];
    }
    return [
      IconButton(
        onPressed: viewModel.isLoading ? null : _startEditingText,
        tooltip: 'Chỉnh sửa văn bản',
        icon: const Icon(Icons.edit_outlined),
      ),
    ];
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      children: [
        if (viewModel.isSavingText)
          const LinearProgressIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.surfaceVariant,
            minHeight: 2,
          ),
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
    if (viewModel.pdfPageBytes != null) {
      return _buildPdfPreviewCard();
    }
    if (viewModel.docxContent != null) {
      return _buildDocxPreviewCard();
    }
    if (viewModel.xlsxContent != null) {
      return _buildXlsxPreviewCard();
    }
    final text = viewModel.textPreview;
    if (text == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: DocumentViewerStyles.cardDecoration,
        child: const Text(
          'Tệp nhị phân không hỗ trợ xem trước văn bản trực tiếp. '
          'Vui lòng nhấn "Bỏ ẩn" hoặc "Xuất" để mở bằng ứng dụng ngoài.',
          style: DocumentViewerStyles.metaTextStyle,
        ),
      );
    }
    return _buildTextPreviewCard(text);
  }

  Widget _buildTextPreviewCard(String text) {
    if (viewModel.isEditingText) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: DocumentViewerStyles.cardDecoration,
        child: TextField(
          controller: _editController,
          maxLines: null,
          minLines: 10,
          style: DocumentViewerStyles.previewTextStyle,
          decoration: const InputDecoration(
            border: InputBorder.none,
            hintText: 'Nhập nội dung văn bản...',
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: DocumentViewerStyles.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchController,
            onChanged: viewModel.setSearchQuery,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tìm kiếm trong văn bản...',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: viewModel.searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        viewModel.setSearchQuery('');
                      },
                      icon: const Icon(Icons.clear, size: 18),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SelectableText.rich(
            _buildHighlightedSpan(text, viewModel.searchQuery),
            style: DocumentViewerStyles.previewTextStyle,
          ),
        ],
      ),
    );
  }

  TextSpan _buildHighlightedSpan(String text, String query) {
    if (query.isEmpty) return TextSpan(text: text);
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: const TextStyle(
            backgroundColor: Color(0xFFFEF08A),
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return TextSpan(children: spans);
  }

  void _goToPdfPage(int pageIndex) {
    _pdfTransformController.value = Matrix4.identity();
    viewModel.loadPdfPage(pageIndex);
  }

  Widget _buildPdfPreviewCard() {
    final current = viewModel.pdfCurrentPage + 1;
    final total = viewModel.pdfPageCount;
    final busy = viewModel.isPdfPageLoading;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: DocumentViewerStyles.cardDecoration,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: !busy && viewModel.pdfCurrentPage > 0
                    ? () => _goToPdfPage(viewModel.pdfCurrentPage - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                'Trang $current / $total',
                style: DocumentViewerStyles.metaTextStyle,
              ),
              IconButton(
                onPressed: !busy && viewModel.pdfCurrentPage + 1 < total
                    ? () => _goToPdfPage(viewModel.pdfCurrentPage + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (busy)
            const LinearProgressIndicator(
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              minHeight: 2,
            ),
          const SizedBox(height: 8),
          InteractiveViewer(
            transformationController: _pdfTransformController,
            minScale: 0.8,
            maxScale: 4.0,
            child: Image.memory(
              viewModel.pdfPageBytes!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocxPreviewCard() {
    final paragraphs = viewModel.docxContent!.paragraphs;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: DocumentViewerStyles.cardDecoration,
      child: paragraphs.isEmpty
          ? const Text(
              'Tài liệu Word trống.',
              style: DocumentViewerStyles.metaTextStyle,
            )
          : SelectableText(
              paragraphs.join('\n\n'),
              style: DocumentViewerStyles.previewTextStyle,
            ),
    );
  }

  Widget _buildXlsxPreviewCard() {
    final sheets = viewModel.xlsxContent!.sheets;
    final active = sheets[viewModel.selectedSheetIndex];
    final maxCols = active.rows.fold<int>(
      0,
      (m, r) => r.length > m ? r.length : m,
    );
    const colWidth = 128.0;
    final tableWidth = (maxCols * colWidth).clamp(280.0, 8000.0);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: DocumentViewerStyles.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sheets.length > 1) _buildSheetTabs(sheets),
          if (active.rows.isEmpty)
            const Text(
              'Trang tính trống.',
              style: DocumentViewerStyles.metaTextStyle,
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: tableWidth,
                child: Column(
                  children: [
                    _buildXlsxRow(
                      active.rows.first,
                      maxCols,
                      colWidth,
                      isHeader: true,
                    ),
                    const Divider(height: 1),
                    SizedBox(
                      height: ((active.rows.length - 1) * 38.0).clamp(60.0, 420.0),
                      child: ListView.builder(
                        itemCount: active.rows.length - 1,
                        itemExtent: 38,
                        itemBuilder: (_, idx) => _buildXlsxRow(
                          active.rows[idx + 1],
                          maxCols,
                          colWidth,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSheetTabs(List<dynamic> sheets) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < sheets.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 10),
              child: ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(sheets[i].name as String),
                selected: i == viewModel.selectedSheetIndex,
                onSelected: (_) => viewModel.selectXlsxSheet(i),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildXlsxRow(
    List<String> row,
    int maxCols,
    double colWidth, {
    bool isHeader = false,
  }) {
    return Container(
      height: 38,
      color: isHeader ? AppColors.surfaceVariant : null,
      child: Row(
        children: List.generate(
          maxCols,
          (c) => Container(
            width: colWidth,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Text(
              c < row.length ? row[c] : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: isHeader
                  ? const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)
                  : const TextStyle(fontSize: 13),
            ),
          ),
        ),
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
              onPressed: (viewModel.isLoading || viewModel.isSavingText)
                  ? null
                  : () => _handleUnhide(context),
              style: DocumentViewerStyles.exportButtonStyle,
              icon: const Icon(Icons.lock_open_outlined, size: 18),
              label: const Text('Bỏ ẩn'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: (viewModel.isLoading || viewModel.isSavingText)
                  ? null
                  : () => _handleExport(context),
              style: DocumentViewerStyles.exportButtonStyle,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Xuất'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: (viewModel.isLoading || viewModel.isSavingText)
                  ? null
                  : () => _confirmDelete(context),
              style: DocumentViewerStyles.deleteButtonStyle,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }

  void _startEditingText() {
    _editController.text = viewModel.textPreview ?? '';
    viewModel.setEditingText(true);
  }

  Future<void> _handleSaveText(BuildContext context) async {
    final saved = await viewModel.saveTextContent(_editController.text);
    if (saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu thay đổi vào két')),
      );
    }
  }

  Future<void> _handleUnhide(BuildContext context) async {
    final choice = await VaultActionDialogs.askUnhideDestination(
      context,
      itemCount: 1,
      originalHint: viewModel.item.sourceRelativePath,
    );
    if (choice == null || !context.mounted) return;

    String? customDir;
    if (choice == UnhideDestinationChoice.customDirectory) {
      customDir = widget.onPickDirectory != null
          ? await widget.onPickDirectory!()
          : (await AutoLockGuard.runWithoutAutoLock(
              () => FilePicker.pickDirectory(),
            ))
              ?.toFilePath();
      if (customDir == null || customDir.isEmpty) return;
    }

    final result = await viewModel.unhideItem(customDir: customDir);
    if (result != null && context.mounted && viewModel.errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã bỏ ẩn về ${result.destinations.first}'),
        ),
      );
      widget.onDeleted();
    }
  }

  Future<void> _handleExport(BuildContext context) async {
    final dir = widget.onPickDirectory != null
        ? await widget.onPickDirectory!()
        : (await AutoLockGuard.runWithoutAutoLock(
            () => FilePicker.pickDirectory(),
          ))
            ?.toFilePath();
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
      widget.onDeleted();
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
