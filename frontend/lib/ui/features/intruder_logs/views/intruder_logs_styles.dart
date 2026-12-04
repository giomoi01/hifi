import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and layout constants for the Intruder Logs screen (Crisp Light Mode).
abstract final class IntruderLogsStyles {
  static const EdgeInsets listPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );

  static const EdgeInsets cardPadding = EdgeInsets.all(12);
  static const double cardSpacing = 12;
  static const double cardRadius = 16;
  static const double thumbnailWidth = 76;
  static const double thumbnailHeight = 92;
  static const double thumbnailRadius = 12;

  static const Color pinBadgeBackground = Color(0xFFFEF2F2);

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle clearAllButtonStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.error,
  );

  static const TextStyle timestampStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle pinLabelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle pinValueStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    color: AppColors.error,
  );

  static const TextStyle emptyTitleStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle emptySubtitleStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.45,
  );

  static const TextStyle errorBannerTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static final BoxDecoration cardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration thumbnailPlaceholderDecoration = BoxDecoration(
    color: AppColors.surfaceVariant,
    borderRadius: BorderRadius.circular(thumbnailRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration pinBadgeDecoration = BoxDecoration(
    color: pinBadgeBackground,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static final BoxDecoration emptyIconDecoration = BoxDecoration(
    color: AppColors.primary.withValues(alpha: 0.1),
    shape: BoxShape.circle,
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: AppColors.error.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error),
  );

  static final ButtonStyle dangerDialogButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.error,
    foregroundColor: AppColors.onPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );
}
