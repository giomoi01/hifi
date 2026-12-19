import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/vault_action_dialogs.dart';
import '../view_models/video_player_view_model.dart';
import 'video_player_styles.dart';

/// Callback signature for picking an export destination directory.
typedef VideoExportDirectoryPicker = Future<String?> Function();

/// Crisp Light Mode video player screen streaming decrypted local video.
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    required this.viewModel,
    required this.onDeleted,
    this.onPickDirectory,
    this.useMockPlayer = false,
    super.key,
  });

  final VideoPlayerViewModel viewModel;
  final VoidCallback onDeleted;
  final VideoExportDirectoryPicker? onPickDirectory;
  final bool useMockPlayer;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  Uri? _activeUri;
  String? _playerError;
  bool _mockIsPlaying = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
    _syncController();
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    _syncController();
  }

  Future<void> _syncController({bool force = false}) async {
    if (widget.useMockPlayer) return;
    final uri = widget.viewModel.streamUri;
    if (uri == null || (!force && uri == _activeUri)) return;

    _activeUri = uri;
    if (mounted && _playerError != null) {
      setState(() => _playerError = null);
    } else {
      _playerError = null;
    }

    final previous = _controller;
    _controller = null;
    await previous?.dispose();

    final next = VideoPlayerController.networkUrl(uri);
    try {
      await next.initialize();
      if (!mounted) {
        await next.dispose();
        return;
      }
      _controller = next;
      setState(() {});
    } catch (e) {
      await next.dispose();
      _controller = null;
      _playerError = 'Không thể phát video: $e';
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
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
        widget.viewModel.item.originalName,
        style: VideoPlayerStyles.appBarTitleStyle,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      children: [
        if (widget.viewModel.errorMessage != null)
          _buildErrorBanner(widget.viewModel.errorMessage!),
        Expanded(child: _buildPlayerContent()),
        _buildBottomBar(context),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: VideoPlayerStyles.errorBannerDecoration,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: VideoPlayerStyles.errorTextStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerContent() {
    if (widget.viewModel.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (widget.viewModel.streamUri == null && !widget.useMockPlayer) {
      return const Center(
        child: Text(
          'Không thể phát video',
          style: VideoPlayerStyles.emptyTextStyle,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Expanded(
            child: widget.useMockPlayer
                ? _buildMockVideoFrame()
                : _buildRealVideoFrame(),
          ),
          const SizedBox(height: 16),
          _buildControlsCard(),
        ],
      ),
    );
  }

  Widget _buildMockVideoFrame() {
    return Container(
      width: double.infinity,
      decoration: VideoPlayerStyles.playerFrameDecoration,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _mockIsPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
            color: AppColors.primary,
            size: 56,
          ),
          const SizedBox(height: 10),
          Text(
            widget.viewModel.item.originalName,
            style: VideoPlayerStyles.mockTitleStyle,
          ),
        ],
      ),
    );
  }

  Widget _buildRealVideoFrame() {
    if (_playerError != null) {
      return _buildPlayerErrorBox(_playerError!);
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        width: double.infinity,
        decoration: VideoPlayerStyles.playerFrameDecoration,
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(VideoPlayerStyles.playerRadius),
      child: Container(
        color: VideoPlayerStyles.playerSurfaceBg,
        alignment: Alignment.center,
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }

  Widget _buildPlayerErrorBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: VideoPlayerStyles.playerErrorBoxDecoration,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 44),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: VideoPlayerStyles.errorTextStyle,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _syncController(force: true),
            style: VideoPlayerStyles.playButtonStyle,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsCard() {
    if (widget.useMockPlayer) {
      return _buildMockControls();
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: VideoPlayerStyles.controlsCardDecoration,
          child: Column(
            children: [
              VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: VideoPlayerStyles.progressColors,
              ),
              const SizedBox(height: 10),
              _buildPlayRow(value.isPlaying),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMockControls() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: VideoPlayerStyles.controlsCardDecoration,
      child: Column(
        children: [
          const LinearProgressIndicator(
            value: 0.3,
            color: AppColors.primary,
            backgroundColor: VideoPlayerStyles.scrubberBg,
          ),
          const SizedBox(height: 10),
          _buildPlayRow(_mockIsPlaying),
        ],
      ),
    );
  }

  Widget _buildPlayRow(bool isPlaying) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        FilledButton.icon(
          onPressed: _togglePlayPause,
          style: VideoPlayerStyles.playButtonStyle,
          icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow, size: 20),
          label: Text(isPlaying ? 'Tạm dừng' : 'Phát'),
        ),
        Text(
          _formatDuration(widget.viewModel.item.durationMs),
          style: VideoPlayerStyles.durationTextStyle,
        ),
      ],
    );
  }

  Future<void> _togglePlayPause() async {
    if (widget.useMockPlayer) {
      setState(() => _mockIsPlaying = !_mockIsPlaying);
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  Widget _buildBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: VideoPlayerStyles.bottomBarDecoration,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: widget.viewModel.isLoading
                  ? null
                  : () => _handleUnhide(context),
              style: VideoPlayerStyles.exportButtonStyle,
              icon: const Icon(Icons.lock_open_outlined, size: 18),
              label: const Text('Bỏ ẩn'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: widget.viewModel.isLoading
                  ? null
                  : () => _handleExport(context),
              style: VideoPlayerStyles.exportButtonStyle,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Xuất'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: widget.viewModel.isLoading
                  ? null
                  : () => _confirmDelete(context),
              style: VideoPlayerStyles.deleteButtonStyle,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleUnhide(BuildContext context) async {
    final choice = await VaultActionDialogs.askUnhideDestination(
      context,
      itemCount: 1,
      originalHint: widget.viewModel.item.sourceAlbum ??
          widget.viewModel.item.sourceRelativePath,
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

    final result = await widget.viewModel.unhideItem(customDir: customDir);
    if (result != null &&
        context.mounted &&
        widget.viewModel.errorMessage == null) {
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
          ))?.toFilePath();
    if (dir == null || dir.isEmpty) return;

    await widget.viewModel.exportTo(dir);
    if (context.mounted && widget.viewModel.errorMessage == null) {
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
          'Bạn có chắc muốn xóa vĩnh viễn "${widget.viewModel.item.originalName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: VideoPlayerStyles.deleteButtonStyle,
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await widget.viewModel.deleteItem();
    if (context.mounted && widget.viewModel.errorMessage == null) {
      widget.onDeleted();
    }
  }

  String _formatDuration(int? durationMs) {
    if (durationMs == null || durationMs <= 0) return '--:--';
    final totalSeconds = durationMs ~/ 1000;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
