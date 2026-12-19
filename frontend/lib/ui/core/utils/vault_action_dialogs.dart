import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app_dependencies.dart';
import '../../../data/repositories/media_repository.dart';
import '../../../data/services/native_media_service.dart';
import '../../../domain/models/vault_item.dart';
import '../../features/gallery_picker/view_models/gallery_picker_view_model.dart';
import '../../features/gallery_picker/views/gallery_picker_screen.dart';
import '../theme/app_colors.dart';

/// User-selected destination mode when unhiding items out of the vault.
enum UnhideDestinationChoice {
  originalLocation,
  customDirectory,
}

/// Shared UI helpers for native gallery picking, hide confirmations, and unhide dialogs.
abstract final class VaultActionDialogs {
  /// Safely reads [AppDependencies] if available in [context].
  static AppDependencies? maybeDependencies(BuildContext context) {
    try {
      return Provider.of<AppDependencies>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  /// Clears temporary picker copies using [StorageService.clearPickerTempCache] when available.
  static Future<void> clearPickerCache(
    BuildContext context,
    List<String> paths,
  ) async {
    final deps = maybeDependencies(context);
    if (deps != null) {
      await deps.storageService.clearPickerTempCache(paths);
      return;
    }
    try {
      await FilePicker.clearTemporaryFiles();
    } on Object {
      // Ignore cleanup errors in unit/widget tests.
    }
  }

  /// Opens [GalleryPickerScreen] for [type] and returns user selection.
  static Future<GalleryPickerSelection?> pickFromNativeGallery(
    BuildContext context,
    VaultItemType type, {
    required NativeMediaPort nativeMediaService,
    VoidCallback? onFallbackFilePicker,
  }) {
    final pickerVm = GalleryPickerViewModel(
      nativeMediaService: nativeMediaService,
      mediaType: type,
    )..initialize();

    return Navigator.of(context).push<GalleryPickerSelection>(
      MaterialPageRoute<GalleryPickerSelection>(
        builder: (_) => GalleryPickerScreen(
          viewModel: pickerVm,
          onFallbackFilePicker: onFallbackFilePicker,
        ),
      ),
    );
  }

  /// Shows truthful status after hiding files and requesting original deletion.
  static Future<void> showHideResultDialog(
    BuildContext context,
    HideBatchResult result, {
    required bool requestedDelete,
  }) {
    final message = _buildHideResultMessage(result, requestedDelete);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Đã ẩn vào két an toàn'),
        content: Text(message),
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

  /// Opens a bottom sheet letting the user pick whether to import images, videos, or documents.
  static Future<VaultItemType?> askImportItemType(BuildContext context) {
    return showModalBottomSheet<VaultItemType>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildImportOption(
                sheetCtx,
                icon: Icons.photo_library_rounded,
                label: 'Nhập Ảnh',
                type: VaultItemType.image,
              ),
              _buildImportOption(
                sheetCtx,
                icon: Icons.videocam_rounded,
                label: 'Nhập Video',
                type: VaultItemType.video,
              ),
              _buildImportOption(
                sheetCtx,
                icon: Icons.description_rounded,
                label: 'Nhập Tài liệu',
                type: VaultItemType.document,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildImportOption(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VaultItemType type,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(label),
      onTap: () => Navigator.of(context).pop(type),
    );
  }

  /// Asks where to restore items before unhiding and removing them from the vault.
  static Future<UnhideDestinationChoice?> askUnhideDestination(
    BuildContext context, {
    required int itemCount,
    String? originalHint,
  }) {
    final targetLabel = originalHint != null && originalHint.isNotEmpty
        ? 'Vị trí ban đầu ($originalHint)'
        : 'Thư viện / Thư mục mặc định';
    return showDialog<UnhideDestinationChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Bỏ ẩn & khôi phục tệp'),
        content: Text(
          'Khôi phục $itemCount mục ra ngoài thiết bị và xóa bản mã hóa khỏi két?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Hủy'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              UnhideDestinationChoice.customDirectory,
            ),
            child: const Text('Chọn thư mục khác'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              UnhideDestinationChoice.originalLocation,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: Text(targetLabel),
          ),
        ],
      ),
    );
  }

  static String _buildHideResultMessage(
    HideBatchResult result,
    bool requestedDelete,
  ) {
    if (result.importedCount == 0 && result.skippedDuplicateCount > 0) {
      return 'Tất cả ${result.skippedDuplicateCount} tệp đã có sẵn trong thư mục (đã bỏ qua để tránh trùng lặp).';
    }
    final dupNote = result.skippedDuplicateCount > 0
        ? '\n\n(Đã bỏ qua ${result.skippedDuplicateCount} tệp trùng lặp đã có sẵn trong thư mục).'
        : '';
    if (!requestedDelete) {
      return 'Đã mã hóa bản sao ${result.importedCount} tệp vào két.\n\n'
          'Bản gốc vẫn được giữ lại trên thiết bị theo lựa chọn của bạn.$dupNote';
    }
    if (result.deleteStatus == OriginalDeleteStatus.deleted) {
      return 'Đã mã hóa ${result.importedCount} tệp vào két và xóa bản gốc khỏi thiết bị.\n\n'
          'Lưu ý: Nếu thiết bị bật sao lưu đám mây (Google Photos, iCloud) hoặc Thùng rác "Đã xóa gần đây", hãy kiểm tra xóa thêm ở đó.$dupNote';
    }
    return 'Đã mã hóa ${result.importedCount} tệp vào két an toàn.\n\n'
        'Bản gốc vẫn còn trên thiết bị do chưa cấp quyền xóa hoặc nguồn tệp không hỗ trợ xóa tự động. Hãy xóa thủ công nếu cần.$dupNote';
  }
}
