import 'package:flutter/material.dart';

import '../../../../domain/models/vault_item.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/gallery_picker_view_model.dart';
import 'gallery_picker_styles.dart';

/// Multi-select native Gallery grid screen for hiding photos and videos.
class GalleryPickerScreen extends StatefulWidget {
  const GalleryPickerScreen({
    required this.viewModel,
    this.onFallbackFilePicker,
    super.key,
  });

  final GalleryPickerViewModel viewModel;
  final VoidCallback? onFallbackFilePicker;

  @override
  State<GalleryPickerScreen> createState() => _GalleryPickerScreenState();
}

class _GalleryPickerScreenState extends State<GalleryPickerScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 320) {
      widget.viewModel.loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final label = vm.mediaType == VaultItemType.video ? 'Video' : 'Ảnh';
        return Scaffold(
          backgroundColor: AppColors.surface,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            iconTheme: const IconThemeData(color: AppColors.textPrimary),
            title: Text(
              vm.selectedCount > 0
                  ? 'Đã chọn ${vm.selectedCount} $label'
                  : 'Chọn $label từ Thư viện',
              style: GalleryPickerStyles.titleStyle,
            ),
          ),
          body: SafeArea(child: _buildBody(context, vm)),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, GalleryPickerViewModel vm) {
    if (vm.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (!vm.hasPermission) {
      return _buildPermissionDenied(vm);
    }
    if (vm.errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(vm.errorMessage!, textAlign: TextAlign.center),
        ),
      );
    }
    return Column(
      children: [
        if (vm.albums.isNotEmpty) _buildAlbumBar(vm),
        Expanded(child: _buildGrid(vm)),
        _buildBottomBar(context, vm),
      ],
    );
  }

  Widget _buildPermissionDenied(GalleryPickerViewModel vm) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 12),
            const Text(
              'Cần quyền truy cập Thư viện để hiển thị lưới ảnh/video và xóa bản gốc sau khi ẩn.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: vm.initialize,
              child: const Text('Cấp quyền Thư viện'),
            ),
            if (widget.onFallbackFilePicker != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onFallbackFilePicker?.call();
                },
                child: const Text('Chọn qua trình tệp hệ thống'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumBar(GalleryPickerViewModel vm) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          for (var index = 0; index < vm.albums.length + 1; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            () {
              final isAll = index == 0;
              final album = isAll ? null : vm.albums[index - 1];
              final selected = vm.selectedAlbumId == album?.id;
              final title =
                  isAll ? 'Tất cả' : '${album!.name} (${album.count})';
              return ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(title, style: GalleryPickerStyles.albumChipStyle),
                selected: selected,
                onSelected: (_) => vm.selectAlbum(album?.id),
              );
            }(),
          ],
        ],
      ),
    );
  }

  Widget _buildGrid(GalleryPickerViewModel vm) {
    if (vm.items.isEmpty) {
      return const Center(child: Text('Không có mục nào trong album này.'));
    }
    return GridView.builder(
      controller: _scrollController,
      padding: GalleryPickerStyles.gridPadding,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: GalleryPickerStyles.gridColumns,
        mainAxisSpacing: GalleryPickerStyles.gridSpacing,
        crossAxisSpacing: GalleryPickerStyles.gridSpacing,
      ),
      itemCount: vm.items.length,
      itemBuilder: (context, index) {
        final item = vm.items[index];
        vm.ensureThumbnail(item.uri);
        final thumb = vm.thumbnailFor(item.uri);
        final selected = vm.isSelected(item.uri);
        return _GalleryGridTile(
          thumbnailBytes: thumb,
          durationMs: item.durationMs,
          selected: selected,
          onTap: () => vm.toggleSelection(item.uri),
        );
      },
    );
  }

  Widget _buildBottomBar(BuildContext context, GalleryPickerViewModel vm) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: GalleryPickerStyles.bottomBarDecoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: vm.deleteOriginals,
              onChanged: vm.setDeleteOriginals,
              title: const Text(
                'Xóa bản gốc sau khi ẩn',
                style: GalleryPickerStyles.toggleTitleStyle,
              ),
              subtitle: const Text(
                'Khôi phục lại đúng vị trí cũ khi bấm Bỏ ẩn',
                style: GalleryPickerStyles.toggleSubtitleStyle,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: vm.selectedCount == 0
                  ? null
                  : () => Navigator.of(context).pop(vm.buildSelection()),
              child: Text(
                vm.selectedCount == 0
                    ? 'Chọn mục để ẩn'
                    : 'Ẩn ${vm.selectedCount} mục vào két',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GalleryGridTile extends StatelessWidget {
  const _GalleryGridTile({
    required this.thumbnailBytes,
    required this.durationMs,
    required this.selected,
    required this.onTap,
  });

  final dynamic thumbnailBytes;
  final int? durationMs;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumbnailBytes != null)
            Image.memory(thumbnailBytes, fit: BoxFit.cover, gaplessPlayback: true)
          else
            Container(
              decoration: GalleryPickerStyles.placeholderDecoration,
              child: const Icon(Icons.image_outlined, color: AppColors.textSecondary),
            ),
          if (durationMs != null && durationMs! > 0)
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: GalleryPickerStyles.durationBadgeDecoration,
                child: Text(
                  _formatDuration(durationMs!),
                  style: GalleryPickerStyles.durationTextStyle,
                ),
              ),
            ),
          if (selected)
            Container(decoration: GalleryPickerStyles.selectedOverlayDecoration),
          Positioned(
            top: 6,
            right: 6,
            child: Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? AppColors.primary : Colors.white,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(int ms) {
    final totalSec = (ms / 1000).round();
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }
}
