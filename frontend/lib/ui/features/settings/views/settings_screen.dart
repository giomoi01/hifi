import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/auto_lock_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../view_models/settings_view_model.dart';
import 'settings_styles.dart';

/// Crisp Light Mode screen for vault security preferences and .hifi backups.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.viewModel,
    required this.onChangePinTap,
    required this.onLockTap,
    this.onSetupDecoyPinTap,
    this.onIntruderLogsTap,
    this.onPickDirectory,
    this.onPickBackupFile,
    super.key,
  });

  final SettingsViewModel viewModel;
  final VoidCallback onChangePinTap;
  final VoidCallback onLockTap;
  final VoidCallback? onSetupDecoyPinTap;
  final VoidCallback? onIntruderLogsTap;
  final Future<String?> Function()? onPickDirectory;
  final Future<String?> Function()? onPickBackupFile;

  Future<String?> _pickHifiFile() async {
    final files = await AutoLockGuard.runWithoutAutoLock(
      () => FilePicker.pickFiles(type: FileType.any),
    );
    if (files.isEmpty) return null;
    return files.first.path;
  }

  Future<void> _handleExportBackup(BuildContext context) async {
    final dir = onPickDirectory != null
        ? await onPickDirectory!()
        : (await AutoLockGuard.runWithoutAutoLock(
            () => FilePicker.pickDirectory(),
          ))?.toFilePath();
    if (dir == null || dir.isEmpty || !context.mounted) return;

    final password = await _showPasswordDialog(
      context,
      title: 'Mật khẩu sao lưu',
      label: 'Mật khẩu mã hóa',
      hint: 'Nhập mật khẩu bảo vệ tệp .hifi',
      confirmLabel: 'Xuất sao lưu',
    );
    if (password == null || password.isEmpty) return;

    final exportedPath = await viewModel.exportBackup(
      destDir: dir,
      password: password,
    );
    if (!context.mounted) return;
    if (exportedPath != null) {
      _showSnack(
        context,
        viewModel.statusMessage ?? 'Đã xuất bản sao lưu thành công',
      );
    } else if (viewModel.errorMessage != null) {
      _showSnack(context, viewModel.errorMessage!);
    }
  }

  Future<void> _handleRestoreBackup(BuildContext context) async {
    final usedDefaultPicker = onPickBackupFile == null;
    final filePath = usedDefaultPicker
        ? await _pickHifiFile()
        : await onPickBackupFile!();
    if (filePath == null || filePath.isEmpty) return;

    try {
      if (!context.mounted) return;
      final password = await _showPasswordDialog(
        context,
        title: 'Mật khẩu khôi phục',
        label: 'Mật khẩu giải mã',
        hint: 'Nhập mật khẩu của tệp .hifi',
        confirmLabel: 'Khôi phục',
      );
      if (password == null || password.isEmpty) return;

      final summary = await viewModel.restoreBackup(
        filePath: filePath,
        password: password,
      );
      if (!context.mounted) return;
      if (summary != null) {
        _showSnack(
          context,
          viewModel.statusMessage ?? 'Đã khôi phục dữ liệu thành công',
        );
      } else if (viewModel.errorMessage != null) {
        _showSnack(context, viewModel.errorMessage!);
      }
    } finally {
      if (usedDefaultPicker) {
        await _clearPickerCache(filePath);
      }
    }
  }

  Future<void> _clearPickerCache(String filePath) async {
    try {
      if (filePath.contains('file_picker')) {
        final tempFile = File(filePath);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      }
      await FilePicker.clearTemporaryFiles();
    } catch (_) {
      // Ignore cache cleanup errors after restore completes or cancels.
    }
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<String?> _showPasswordDialog(
    BuildContext context, {
    required String title,
    required String label,
    required String hint,
    required String confirmLabel,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _PasswordDialog(
        title: title,
        label: label,
        hint: hint,
        confirmLabel: confirmLabel,
      ),
    );
  }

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

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      title: const Text(
        'Cài đặt & Bảo mật',
        style: SettingsStyles.appBarTitleStyle,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      children: [
        if (viewModel.isBusy)
          const LinearProgressIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.surfaceVariant,
            minHeight: 2,
          ),
        Expanded(
          child: ListView(
            padding: SettingsStyles.screenPadding,
            children: [
              _buildFeedbackBanner(),
              _buildSectionHeader('TRUY CẬP & BẢO VỆ'),
              const SizedBox(height: 8),
              _buildSecurityCard(context),
              if (!viewModel.isDecoyMode) ...[
                const SizedBox(height: SettingsStyles.sectionSpacing),
                _buildSectionHeader('SAO LƯU & KHÔI PHỤC (.hifi)'),
                const SizedBox(height: 8),
                _buildBackupCard(context),
                const SizedBox(height: SettingsStyles.sectionSpacing),
                _buildSectionHeader('HỆ THỐNG'),
                const SizedBox(height: 8),
                _buildSystemCard(context),
              ],
              const SizedBox(height: 28),
              _buildFooter(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFeedbackBanner() {
    final error = viewModel.errorMessage;
    final status = viewModel.statusMessage;
    if (error == null && status == null) return const SizedBox.shrink();

    final isError = error != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: isError
            ? SettingsStyles.errorBannerDecoration
            : SettingsStyles.statusBannerDecoration,
        child: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              size: 18,
              color: isError ? AppColors.error : AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                error ?? status ?? '',
                style: isError
                    ? SettingsStyles.errorBannerTextStyle
                    : SettingsStyles.statusBannerTextStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(title, style: SettingsStyles.sectionHeaderStyle),
    );
  }

  Widget _buildSecurityCard(BuildContext context) {
    final settings = viewModel.settings;
    return Container(
      decoration: SettingsStyles.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (!viewModel.isDecoyMode) ...[
            ..._buildOwnerOnlySecurityTiles(context),
            const Divider(height: 1, color: AppColors.border),
          ],
          _buildSwitchTile(
            icon: Icons.lock_clock_outlined,
            title: 'Tự khóa khi thoát app',
            value: settings.autoLockOnBackground,
            onChanged: viewModel.toggleAutoLock,
          ),
          const Divider(height: 1, color: AppColors.border),
          _buildSwitchTile(
            icon: Icons.dark_mode_outlined,
            title: 'Mặc định nền tối khi xem ảnh',
            value: settings.darkMediaViewer,
            onChanged: viewModel.toggleDarkMediaViewer,
          ),
          const Divider(height: 1, color: AppColors.border),
          _buildActionTile(
            icon: Icons.lock_outline,
            iconColor: AppColors.error,
            title: 'Khóa ngay',
            titleStyle: SettingsStyles.dangerTitleStyle,
            onTap: onLockTap,
          ),
        ],
      ),
    );
  }

  Widget _buildBackupCard(BuildContext context) {
    final enabled = !viewModel.isBusy;
    return Container(
      decoration: SettingsStyles.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _buildActionTile(
            icon: Icons.upload_file_outlined,
            iconColor: AppColors.primary,
            title: 'Xuất bản sao lưu mã hóa (.hifi)',
            subtitle: 'Đóng gói và mã hóa toàn bộ kho dữ liệu',
            enabled: enabled,
            onTap: () => _handleExportBackup(context),
          ),
          const Divider(height: 1, color: AppColors.border),
          _buildActionTile(
            icon: Icons.restore_page_outlined,
            iconColor: AppColors.warning,
            title: 'Khôi phục từ tệp .hifi',
            subtitle: 'Giải mã và phục hồi dữ liệu từ tệp sao lưu',
            enabled: enabled,
            onTap: () => _handleRestoreBackup(context),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemCard(BuildContext context) {
    final isDownloaded = viewModel.isUpdateDownloaded;
    final isChecking = viewModel.isCheckingUpdate;
    return Container(
      decoration: SettingsStyles.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _buildVersionTile(),
          const Divider(height: 1, color: AppColors.border),
          _buildActionTile(
            icon: isDownloaded
                ? Icons.restart_alt_outlined
                : Icons.system_update_outlined,
            iconColor: isDownloaded ? AppColors.warning : AppColors.primary,
            title: isDownloaded
                ? 'Khởi động lại để cập nhật'
                : 'Kiểm tra cập nhật',
            subtitle: isDownloaded
                ? 'Bản cập nhật mới đã sẵn sàng cài đặt'
                : null,
            trailing: isChecking ? _buildUpdateSpinner() : null,
            enabled: !isChecking,
            onTap: () => _handleUpdateTap(context),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionTile() {
    return Padding(
      padding: SettingsStyles.tilePadding,
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 22, color: AppColors.primary),
          const SizedBox(width: 14),
          const Expanded(
            child: Text(
              'Phiên bản ứng dụng',
              style: SettingsStyles.itemTitleStyle,
            ),
          ),
          Container(
            padding: SettingsStyles.versionBadgePadding,
            decoration: SettingsStyles.versionBadgeDecoration,
            child: Text(
              viewModel.appVersionLabel,
              style: SettingsStyles.versionBadgeTextStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpdateSpinner() {
    return const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: AppColors.primary,
      ),
    );
  }

  Future<void> _handleUpdateTap(BuildContext context) async {
    if (viewModel.isUpdateDownloaded) {
      await viewModel.completeUpdate();
      return;
    }
    final message = await viewModel.checkAndTriggerUpdate();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: viewModel.isUpdateDownloaded
            ? SnackBarAction(
                label: 'Khởi động lại',
                onPressed: viewModel.completeUpdate,
              )
            : null,
      ),
    );
  }

  List<Widget> _buildOwnerOnlySecurityTiles(BuildContext context) {
    final logCount = viewModel.intruderLogCount;
    return [
      _buildActionTile(
        icon: Icons.pin_outlined,
        iconColor: AppColors.primary,
        title: 'Đổi mã PIN bí mật',
        onTap: onChangePinTap,
      ),
      const Divider(height: 1, color: AppColors.border),
      _buildActionTile(
        icon: Icons.phonelink_lock_outlined,
        iconColor: AppColors.warning,
        title: 'Kho giả (Mã PIN phụ)',
        trailing: _buildDecoyBadge(viewModel.hasDecoyPin),
        onTap: onSetupDecoyPinTap,
      ),
      const Divider(height: 1, color: AppColors.border),
      _buildSwitchTile(
        icon: Icons.camera_front_outlined,
        title: 'Chụp kẻ đột nhập (sai 3 lần)',
        value: viewModel.settings.intruderSelfieEnabled,
        onChanged: viewModel.toggleIntruderSelfie,
      ),
      const Divider(height: 1, color: AppColors.border),
      _buildActionTile(
        icon: Icons.gpp_maybe_outlined,
        iconColor: AppColors.error,
        title: 'Nhật ký đột nhập',
        trailing: logCount > 0 ? _buildIntruderCountBadge(logCount) : null,
        onTap: onIntruderLogsTap,
      ),
      const Divider(height: 1, color: AppColors.border),
      _buildAppIconTile(context),
    ];
  }

  Widget _buildAppIconTile(BuildContext context) {
    final currentIcon = viewModel.settings.appIcon;
    return _buildActionTile(
      icon: Icons.apps_outlined,
      iconColor: AppColors.primary,
      title: 'Biểu tượng ứng dụng',
      trailing: _buildAppIconBadge(currentIcon),
      enabled: !viewModel.isBusy,
      onTap: () => _handleAppIconTap(context),
    );
  }

  Widget _buildAppIconBadge(String appIcon) {
    return Container(
      padding: SettingsStyles.appIconBadgePadding,
      decoration: SettingsStyles.appIconBadgeDecoration,
      child: Text(
        _appIconLabel(appIcon),
        style: SettingsStyles.appIconBadgeTextStyle,
      ),
    );
  }

  String _appIconLabel(String appIcon) {
    return appIcon == 'calculator' ? 'Máy tính' : 'Hifi';
  }

  Future<void> _handleAppIconTap(BuildContext context) async {
    final selectedId = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: SettingsStyles.iconSheetShape,
      builder: (_) => _AppIconPickerSheet(
        currentIconId: viewModel.settings.appIcon,
      ),
    );
    if (selectedId == null ||
        selectedId == viewModel.settings.appIcon ||
        !context.mounted) {
      return;
    }

    final success = await viewModel.changeAppIcon(selectedId);
    if (!context.mounted) return;
    final message = success
        ? 'Đã đổi biểu tượng sang ${_appIconLabel(selectedId)}'
        : (viewModel.errorMessage ?? 'Không thể đổi biểu tượng ứng dụng');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildIntruderCountBadge(int count) {
    return Container(
      padding: SettingsStyles.intruderBadgePadding,
      decoration: SettingsStyles.intruderBadgeDecoration,
      child: Text(
        '$count phát hiện',
        style: SettingsStyles.intruderBadgeTextStyle,
      ),
    );
  }

  Widget _buildDecoyBadge(bool isConfigured) {
    return Container(
      padding: SettingsStyles.decoyBadgePadding,
      decoration: SettingsStyles.decoyBadgeDecoration,
      child: Text(
        isConfigured ? 'Đã thiết lập' : 'Chưa thiết lập',
        style: SettingsStyles.decoyBadgeTextStyle,
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required VoidCallback? onTap,
    String? subtitle,
    TextStyle? titleStyle,
    Widget? trailing,
    bool enabled = true,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: SettingsStyles.tilePadding,
          child: Row(
            children: [
              Icon(icon, size: 22, color: iconColor),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: titleStyle ?? SettingsStyles.itemTitleStyle),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: SettingsStyles.itemSubtitleStyle),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing,
              ],
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: SettingsStyles.tilePadding,
      child: Row(
        children: [
          Icon(icon, size: 22, color: AppColors.primary),
          const SizedBox(width: 14),
          Expanded(child: Text(title, style: SettingsStyles.itemTitleStyle)),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.onPrimary,
            activeTrackColor: AppColors.primary,
            inactiveThumbColor: AppColors.textSecondary,
            inactiveTrackColor: AppColors.surfaceVariant,
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Text(
          'Dữ liệu cục bộ AES-256 • com.vn.hifi',
          style: SettingsStyles.footerStyle,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String hint;
  final String confirmLabel;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(widget.title, style: SettingsStyles.appBarTitleStyle),
      content: TextField(
        controller: _controller,
        obscureText: _obscure,
        autofocus: true,
        decoration: SettingsStyles.passwordInputDecoration(
          label: widget.label,
          hint: widget.hint,
        ).copyWith(
          suffixIcon: IconButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(
              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: SettingsStyles.primaryDialogButtonStyle,
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _AppIconPickerSheet extends StatelessWidget {
  const _AppIconPickerSheet({required this.currentIconId});

  final String currentIconId;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: SettingsStyles.iconSheetPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: SettingsStyles.iconSheetHandleDecoration,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Chọn biểu tượng ứng dụng',
              style: SettingsStyles.appBarTitleStyle,
            ),
            const SizedBox(height: 4),
            const Text(
              'Thay đổi tên và biểu tượng hiển thị trên màn hình chính (có thể mất 2–5 giây để cập nhật)',
              style: SettingsStyles.itemSubtitleStyle,
            ),
            const SizedBox(height: 16),
            _buildOptionTile(
              context,
              id: 'hifi',
              icon: Icons.shield_outlined,
              title: 'Hifi (Mặc định)',
              subtitle: 'Hiển thị tên Hifi và biểu tượng kho bảo vệ gốc',
            ),
            const SizedBox(height: 10),
            _buildOptionTile(
              context,
              id: 'calculator',
              icon: Icons.calculate_outlined,
              title: 'Máy tính (Ngụy trang)',
              subtitle: 'Đổi tên thành "Máy tính" và biểu tượng máy tính thuần',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionTile(
    BuildContext context, {
    required String id,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final isSelected = currentIconId == id;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.of(context).pop(id),
      child: Container(
        padding: SettingsStyles.tilePadding,
        decoration: SettingsStyles.iconOptionDecoration(isSelected: isSelected),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: SettingsStyles.iconOptionAvatarDecoration(
                isSelected: isSelected,
              ),
              child: Icon(
                icon,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: SettingsStyles.itemTitleStyle),
                  const SizedBox(height: 2),
                  Text(subtitle, style: SettingsStyles.itemSubtitleStyle),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: AppColors.primary, size: 22),
          ],
        ),
      ),
    );
  }
}
