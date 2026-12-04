import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and decorations for [MediaViewerScreen].
abstract final class MediaViewerStyles {
  static const Color oledCanvas = Color(0xFF000000);
  static const Color oledText = Color(0xFFFFFFFF);
  static const Color oledBorder = Color(0xFF1E293B);
  static const Color errorBannerBg = Color(0xFFFEF2F2);

  static const EdgeInsets screenPadding = EdgeInsets.all(16);
  static const double actionRadius = 10;

  static const TextStyle appBarTitleLight = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle appBarTitleDark = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: oledText,
  );

  static const TextStyle errorTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static const TextStyle emptyTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static const BoxDecoration bottomBarLight = BoxDecoration(
    color: AppColors.surface,
    border: Border(top: BorderSide(color: AppColors.border)),
  );

  static const BoxDecoration bottomBarDark = BoxDecoration(
    color: oledCanvas,
    border: Border(top: BorderSide(color: oledBorder)),
  );

  static ButtonStyle exportButtonStyle(bool isDark) {
    return OutlinedButton.styleFrom(
      foregroundColor: isDark ? oledText : AppColors.textPrimary,
      side: BorderSide(color: isDark ? oledBorder : AppColors.border),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(actionRadius),
      ),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    );
  }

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
