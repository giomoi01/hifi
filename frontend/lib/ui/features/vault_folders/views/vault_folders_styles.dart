import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles, colors, and custom painters for [VaultFoldersScreen].
abstract final class VaultFoldersStyles {
  static const Color offlineBadgeBg = Color(0xFFECFDF5);
  static const Color offlineBadgeBorder = Color(0xFFA7F3D0);
  static const Color errorBannerBg = Color(0xFFFEF2F2);
  static const Color imageTileBg = Color(0xFFECFDF5);
  static const Color videoTileBg = Color(0xFFFEF3C7);
  static const Color documentTileBg = Color(0xFFF1F5F9);
  static const Color noteTileBg = Color(0xFFFEF3C7);

  static const EdgeInsets screenPadding = EdgeInsets.all(16);
  static const EdgeInsets gridPadding = EdgeInsets.fromLTRB(16, 16, 16, 88);
  static const double gridSpacing = 12;
  static const double cardRadius = 16;

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle offlineBadgeTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle folderNameStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle folderCountStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle createFolderTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle sheetTitleStyle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle sheetOptionTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle sheetOptionSubtitleStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const TextStyle errorTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.error,
  );

  static final BoxDecoration offlineBadgeDecoration = BoxDecoration(
    color: offlineBadgeBg,
    borderRadius: BorderRadius.circular(999),
    border: Border.all(color: offlineBadgeBorder),
  );

  static final BoxDecoration folderCardDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static final ButtonStyle importButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    minimumSize: const Size(0, 34),
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );

  static final ButtonStyle primaryDialogButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );
}

/// Paints a dashed rounded rectangle border for the create-folder card.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({
    this.color = AppColors.primary,
    this.strokeWidth = 1.5,
    this.radius = VaultFoldersStyles.cardRadius,
  });

  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashLength = 6.0;
    const gapLength = 4.0;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.radius != radius;
  }
}
