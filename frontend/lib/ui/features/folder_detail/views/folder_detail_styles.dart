import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and decorations for [FolderDetailScreen].
abstract final class FolderDetailStyles {
  static const Color selectedCardBg = Color(0xFFECFDF5);
  static const Color errorBannerBg = Color(0xFFFEF2F2);
  static const Color imageBadgeBg = Color(0xFFECFDF5);
  static const Color videoBadgeBg = Color(0xFFFEF3C7);
  static const Color documentBadgeBg = Color(0xFFF1F5F9);

  static const EdgeInsets screenPadding = EdgeInsets.all(16);
  static const EdgeInsets contentPaddingWithFab = EdgeInsets.fromLTRB(
    16,
    16,
    16,
    88,
  );
  static const double gridSpacing = 12;
  static const double gridChildAspectRatio = 0.85;
  static const double cardRadius = 14;
  static const EdgeInsets cardInfoPadding = EdgeInsets.fromLTRB(10, 8, 10, 10);
  static const BorderRadius thumbnailBorderRadius = BorderRadius.vertical(
    top: Radius.circular(cardRadius - 1.5),
  );

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle appBarActionTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle itemTitleStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle itemMetaStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle noteTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle notePreviewStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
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
  );

  static const TextStyle errorTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static const TextStyle videoLabelTextStyle = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    color: AppColors.onPrimary,
  );

  static final BoxDecoration itemCardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration selectedCardDecoration = BoxDecoration(
    color: selectedCardBg,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.primary, width: 1.5),
  );

  static const BoxDecoration imagePlaceholderDecoration = BoxDecoration(
    color: AppColors.surfaceVariant,
    borderRadius: thumbnailBorderRadius,
  );

  static const BoxDecoration videoPreviewDecoration = BoxDecoration(
    color: AppColors.surfaceVariant,
    borderRadius: thumbnailBorderRadius,
  );

  static const BoxDecoration videoThumbnailScrimDecoration = BoxDecoration(
    color: Colors.black26,
    borderRadius: thumbnailBorderRadius,
  );

  static const BoxDecoration videoPlayButtonDecoration = BoxDecoration(
    color: AppColors.textPrimary,
    shape: BoxShape.circle,
  );

  static final BoxDecoration videoLabelBadgeDecoration = BoxDecoration(
    color: AppColors.textPrimary,
    borderRadius: BorderRadius.circular(6),
  );

  static const BoxDecoration documentPreviewDecoration = BoxDecoration(
    color: AppColors.surfaceVariant,
    borderRadius: thumbnailBorderRadius,
  );

  static final BoxDecoration documentIconBoxDecoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration selectionBadgeDecoration = BoxDecoration(
    color: AppColors.surface.withValues(alpha: 0.92),
    shape: BoxShape.circle,
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static const BoxDecoration bottomActionBarDecoration = BoxDecoration(
    color: AppColors.surface,
    border: Border(top: BorderSide(color: AppColors.border)),
  );

  static final ButtonStyle secondaryActionStyle = OutlinedButton.styleFrom(
    foregroundColor: AppColors.textPrimary,
    side: const BorderSide(color: AppColors.border),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );

  static final ButtonStyle deleteActionStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.error,
    foregroundColor: AppColors.onPrimary,
    disabledBackgroundColor: AppColors.surfaceVariant,
    disabledForegroundColor: AppColors.textSecondary,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );
}
