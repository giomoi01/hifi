import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and decorations for [DocumentViewerScreen].
abstract final class DocumentViewerStyles {
  static const Color badgeBg = Color(0xFFECFDF5);
  static const Color errorBannerBg = Color(0xFFFEF2F2);

  static const EdgeInsets screenPadding = EdgeInsets.all(16);
  static const double cardRadius = 14;
  static const double actionRadius = 10;

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle fileNameStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle metaTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle badgeTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle previewTextStyle = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  static const TextStyle errorTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static final BoxDecoration cardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration badgeDecoration = BoxDecoration(
    color: badgeBg,
    borderRadius: BorderRadius.circular(8),
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static const BoxDecoration bottomBarDecoration = BoxDecoration(
    color: AppColors.surface,
    border: Border(top: BorderSide(color: AppColors.border)),
  );

  static final ButtonStyle exportButtonStyle = OutlinedButton.styleFrom(
    foregroundColor: AppColors.textPrimary,
    side: const BorderSide(color: AppColors.border),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(actionRadius),
    ),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
  );

  static final ButtonStyle deleteButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.error,
    foregroundColor: AppColors.onPrimary,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(actionRadius),
    ),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
  );
}
