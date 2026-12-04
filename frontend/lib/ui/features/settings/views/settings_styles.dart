import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and layout constants for the Settings screen (Crisp Light Mode).
abstract final class SettingsStyles {
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );

  static const EdgeInsets tilePadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );

  static const double cardRadius = 16;
  static const double sectionSpacing = 20;

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle sectionHeaderStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    color: AppColors.textSecondary,
  );

  static const TextStyle itemTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle itemSubtitleStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const TextStyle dangerTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.error,
  );

  static const TextStyle footerStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle statusBannerTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static const TextStyle errorBannerTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static const EdgeInsets decoyBadgePadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 3,
  );

  static const TextStyle decoyBadgeTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.warning,
  );

  static final BoxDecoration decoyBadgeDecoration = BoxDecoration(
    color: AppColors.warning.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.warning),
  );

  static const Color intruderBadgeBackground = Color(0xFFFEF2F2);

  static const EdgeInsets intruderBadgePadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 3,
  );

  static const TextStyle intruderBadgeTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.error,
  );

  static final BoxDecoration intruderBadgeDecoration = BoxDecoration(
    color: intruderBadgeBackground,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
  );

  static final BoxDecoration cardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration statusBannerDecoration = BoxDecoration(
    color: AppColors.primary.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.primary),
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: AppColors.error.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error),
  );

  static final ButtonStyle primaryDialogButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );

  static const EdgeInsets appIconBadgePadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 3,
  );

  static const TextStyle appIconBadgeTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static final BoxDecoration appIconBadgeDecoration = BoxDecoration(
    color: AppColors.primary.withValues(alpha: 0.1),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
  );

  static const EdgeInsets versionBadgePadding = EdgeInsets.symmetric(
    horizontal: 10,
    vertical: 4,
  );

  static const TextStyle versionBadgeTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static final BoxDecoration versionBadgeDecoration = BoxDecoration(
    color: AppColors.surfaceVariant,
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: AppColors.border),
  );

  static const RoundedRectangleBorder iconSheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  );

  static const EdgeInsets iconSheetPadding = EdgeInsets.fromLTRB(
    20,
    12,
    20,
    24,
  );

  static final BoxDecoration iconSheetHandleDecoration = BoxDecoration(
    color: AppColors.border,
    borderRadius: BorderRadius.circular(2),
  );

  static BoxDecoration iconOptionDecoration({required bool isSelected}) {
    return BoxDecoration(
      color: isSelected
          ? AppColors.primary.withValues(alpha: 0.06)
          : AppColors.background,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: isSelected ? AppColors.primary : AppColors.border,
        width: isSelected ? 1.5 : 1,
      ),
    );
  }

  static BoxDecoration iconOptionAvatarDecoration({required bool isSelected}) {
    return BoxDecoration(
      color: isSelected
          ? AppColors.primary.withValues(alpha: 0.12)
          : AppColors.surfaceVariant,
      borderRadius: BorderRadius.circular(12),
    );
  }

  static InputDecoration passwordInputDecoration({
    required String label,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppColors.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }
}
