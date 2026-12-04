import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and decorations for [VideoPlayerScreen].
abstract final class VideoPlayerStyles {
  static const Color playerSurfaceBg = Color(0xFF0F172A);
  static const Color errorBannerBg = Color(0xFFFEF2F2);
  static const Color scrubberBg = Color(0xFFE2E8F0);
  static const Color scrubberBuffered = Color(0xFFCBD5E1);

  static const double actionRadius = 10;
  static const double playerRadius = 16;

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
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

  static const TextStyle mockTitleStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.onPrimary,
  );

  static const TextStyle durationTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static final BoxDecoration playerErrorBoxDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(playerRadius),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static final BoxDecoration playerFrameDecoration = BoxDecoration(
    color: playerSurfaceBg,
    borderRadius: BorderRadius.circular(playerRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration controlsCardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: AppColors.border),
  );

  static const BoxDecoration bottomBarDecoration = BoxDecoration(
    color: AppColors.surface,
    border: Border(top: BorderSide(color: AppColors.border)),
  );

  static const VideoProgressColors progressColors = VideoProgressColors(
    playedColor: AppColors.primary,
    bufferedColor: scrubberBuffered,
    backgroundColor: scrubberBg,
  );

  static final ButtonStyle playButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(actionRadius),
    ),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
