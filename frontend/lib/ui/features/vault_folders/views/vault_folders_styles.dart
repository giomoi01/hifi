import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Immutable visual tokens for a vault folder card and its icon badge.
class FolderCardVisual {
  const FolderCardVisual({
    required this.icon,
    required this.gradientColors,
    required this.shadowColor,
    required this.pillBgColor,
    required this.pillTextColor,
  });

  final IconData icon;
  final List<Color> gradientColors;
  final Color shadowColor;
  final Color pillBgColor;
  final Color pillTextColor;
}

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
  static const EdgeInsets gridPadding = EdgeInsets.fromLTRB(16, 12, 16, 96);
  static const double gridSpacing = 14;
  static const double cardRadius = 20;
  static const double iconBadgeSize = 62;
  static const double iconSize = 32;
  static const double createIconBadgeSize = 56;
  static const double createIconSize = 28;

  static const TextStyle appBarTitleStyle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  static const TextStyle offlineBadgeTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle summaryTitleStyle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle summarySubtitleStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle folderNameStyle = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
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

  static const TextStyle createFolderSubtitleStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static TextStyle countPillTextStyle(Color color) {
    return TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: color,
    );
  }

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

  static const TextStyle updateBannerTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static final BoxDecoration offlineBadgeDecoration = BoxDecoration(
    color: offlineBadgeBg,
    borderRadius: BorderRadius.circular(999),
    border: Border.all(color: offlineBadgeBorder),
  );

  static final BoxDecoration folderCardDecoration = BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
    ),
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: AppColors.border),
    boxShadow: const [
      BoxShadow(
        color: Color(0x0E0F172A),
        blurRadius: 14,
        offset: Offset(0, 6),
      ),
    ],
  );

  static BoxDecoration iconBadgeDecoration(FolderCardVisual visual) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: visual.gradientColors,
      ),
      borderRadius: BorderRadius.circular(18),
      boxShadow: [
        BoxShadow(
          color: visual.shadowColor,
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
    );
  }

  static BoxDecoration countPillDecoration(Color bgColor) {
    return BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(999),
    );
  }

  static final BoxDecoration summaryCardDecoration = BoxDecoration(
    color: const Color(0xFFF8FAFC),
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: AppColors.border),
  );

  static final BoxDecoration summaryShieldDecoration = BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF10B981), Color(0xFF047857)],
    ),
    borderRadius: BorderRadius.circular(12),
  );

  static final BoxDecoration appBarActionDecoration = BoxDecoration(
    color: const Color(0xFFF1F5F9),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: const Color(0xFFE2E8F0)),
  );

  static final BoxDecoration createCardIconDecoration = BoxDecoration(
    color: offlineBadgeBg,
    borderRadius: BorderRadius.circular(16),
  );

  static final BoxDecoration sheetHandleDecoration = BoxDecoration(
    color: const Color(0xFFCBD5E1),
    borderRadius: BorderRadius.circular(999),
  );

  static BoxDecoration sheetIconBadgeDecoration(
    List<Color> colors,
    Color shadow,
  ) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: shadow,
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }

  static FolderCardVisual visualForType(String type) {
    final normalizedType = type.startsWith('system_')
        ? type.substring('system_'.length)
        : type;
    return switch (normalizedType) {
      'image' => const FolderCardVisual(
          icon: Icons.photo_library_rounded,
          gradientColors: [Color(0xFF10B981), Color(0xFF047857)],
          shadowColor: Color(0x33059669),
          pillBgColor: Color(0xFFECFDF5),
          pillTextColor: Color(0xFF047857),
        ),
      'video' => const FolderCardVisual(
          icon: Icons.videocam_rounded,
          gradientColors: [Color(0xFF2563EB), Color(0xFF1E3A8A)],
          shadowColor: Color(0x331D4ED8),
          pillBgColor: Color(0xFFEFF6FF),
          pillTextColor: Color(0xFF1D4ED8),
        ),
      'document' => const FolderCardVisual(
          icon: Icons.description_rounded,
          gradientColors: [Color(0xFF475569), Color(0xFF0F172A)],
          shadowColor: Color(0x2E0F172A),
          pillBgColor: Color(0xFFF1F5F9),
          pillTextColor: Color(0xFF334155),
        ),
      'note' => const FolderCardVisual(
          icon: Icons.sticky_note_2_rounded,
          gradientColors: [Color(0xFFF59E0B), Color(0xFFB45309)],
          shadowColor: Color(0x33B45309),
          pillBgColor: Color(0xFFFFFBEB),
          pillTextColor: Color(0xFFB45309),
        ),
      _ => const FolderCardVisual(
          icon: Icons.folder_rounded,
          gradientColors: [Color(0xFF14B8A6), Color(0xFF0F766E)],
          shadowColor: Color(0x330D9488),
          pillBgColor: Color(0xFFF0FDFA),
          pillTextColor: Color(0xFF0F766E),
        ),
    };
  }

  static final BoxDecoration errorBannerDecoration = BoxDecoration(
    color: errorBannerBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
  );

  static final BoxDecoration updateBannerDecoration = BoxDecoration(
    color: offlineBadgeBg,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: offlineBadgeBorder),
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

  static final ButtonStyle updateBannerButtonStyle = TextButton.styleFrom(
    foregroundColor: AppColors.primary,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    minimumSize: const Size(0, 32),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );
}

/// Paints a dashed rounded rectangle border for the create-folder card.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({
    this.color = const Color(0x80059669),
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
