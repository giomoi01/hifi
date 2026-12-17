import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and layout constants for the Calculator screen.
abstract final class CalculatorStyles {
  static const EdgeInsets screenPadding = EdgeInsets.fromLTRB(16, 12, 16, 16);
  static const EdgeInsets landscapePadding =
      EdgeInsets.symmetric(horizontal: 16, vertical: 10);
  static const EdgeInsets compactPadding = EdgeInsets.all(10);
  static const EdgeInsets displayPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 20,
  );
  static const EdgeInsets compactDisplayPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );
  static const double buttonSpacing = 12;
  static const double compactButtonSpacing = 6;
  static const double horizontalKeyPadding = 6;
  static const double compactHorizontalKeyPadding = 4;
  static const double buttonRadius = 16;
  static const double compactButtonRadius = 12;
  static const double landscapeMinWidth = 560;
  static const double shortHeightThreshold = 520;
  static const Duration equalsPulseDuration = Duration(milliseconds: 850);
  static const double equalsPulseMinOpacity = 0.55;
  static const double equalsPulseMaxOpacity = 1.0;
  static const Color equalsPulseGlowColor = Color(0xFF34D399);

  static BoxDecoration equalsPulseDecoration(double t) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(buttonRadius),
      border: Border.all(
        color: equalsPulseGlowColor.withValues(alpha: 0.45 + (0.55 * t)),
        width: 1.5 + (1.0 * t),
      ),
      boxShadow: [
        BoxShadow(
          color: equalsPulseGlowColor.withValues(alpha: 0.20 + (0.25 * t)),
          blurRadius: 8 + (6 * t),
          spreadRadius: 1,
        ),
      ],
    );
  }

  static const TextStyle titleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle expressionStyle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const TextStyle resultStyle = TextStyle(
    fontSize: 48,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    letterSpacing: -1,
  );

  static const TextStyle errorResultStyle = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w600,
    color: AppColors.error,
    letterSpacing: -0.5,
  );

  static const TextStyle digitButtonTextStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static const TextStyle operatorButtonTextStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );

  static const TextStyle functionButtonTextStyle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle equalsButtonTextStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    color: AppColors.onPrimary,
  );

  static BoxDecoration displayDecoration = BoxDecoration(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: AppColors.border),
    boxShadow: const [
      BoxShadow(
        color: Color(0x0A0F172A),
        blurRadius: 12,
        offset: Offset(0, 4),
      ),
    ],
  );
}
