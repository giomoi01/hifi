import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles for [GalleryPickerScreen].
abstract final class GalleryPickerStyles {
  static const EdgeInsets gridPadding = EdgeInsets.all(6);
  static const double gridSpacing = 4;
  static const int gridColumns = 3;

  static const TextStyle titleStyle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle albumChipStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle durationTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  static const TextStyle toggleTitleStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle toggleSubtitleStyle = TextStyle(
    fontSize: 11,
    color: AppColors.textSecondary,
  );

  static const BoxDecoration placeholderDecoration = BoxDecoration(
    color: AppColors.background,
  );

  static final BoxDecoration durationBadgeDecoration = BoxDecoration(
    color: Colors.black.withValues(alpha: 0.65),
    borderRadius: BorderRadius.circular(4),
  );

  static final BoxDecoration selectedOverlayDecoration = BoxDecoration(
    color: AppColors.primary.withValues(alpha: 0.25),
    border: Border.all(color: AppColors.primary, width: 2.5),
  );

  static const BoxDecoration bottomBarDecoration = BoxDecoration(
    color: AppColors.surface,
    border: Border(top: BorderSide(color: AppColors.border)),
  );
}
