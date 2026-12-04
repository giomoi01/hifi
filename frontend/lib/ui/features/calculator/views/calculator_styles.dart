import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Styles and layout constants for the Calculator screen.
abstract final class CalculatorStyles {
  static const EdgeInsets screenPadding = EdgeInsets.all(16);
  static const EdgeInsets displayPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 24,
  );
  static const double buttonSpacing = 12;
  static const double buttonRadius = 16;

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
  );
}
