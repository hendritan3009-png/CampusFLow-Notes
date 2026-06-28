import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const background = Color(0xFFF5F6FA);
  static const foreground = Color(0xFF111827);
  static const mutedForeground = Color(0xFF6B7280);
  static const muted = Color(0xFFF0F1F5);
  static const primary = Color(0xFF4F46E5);
  static const primarySoft = Color(0xFFEEF2FF);
  static const border = Color(0x12000000);
  static const blue = Color(0xFF3B82F6);
  static const blueSoft = Color(0xFFEFF6FF);
  static const red = Color(0xFFEF4444);
  static const redSoft = Color(0xFFFEF2F2);
  static const amber = Color(0xFFF59E0B);
  static const amberSoft = Color(0xFFFFFBEB);
  static const green = Color(0xFF10B981);
  static const greenSoft = Color(0xFFECFDF5);
  static const sky = Color(0xFF0EA5E9);
  static const skySoft = Color(0xFFE0F2FE);
  static const violet = Color(0xFF8B5CF6);
  static const violetSoft = Color(0xFFF5F3FF);
}

class AppRadii {
  const AppRadii._();

  static const double card = 16;
  static const double control = 12;
  static const double chip = 8;
}

class AppTheme {
  const AppTheme._();

  static const primaryGradient = LinearGradient(
    colors: [AppColors.primary, AppColors.violet],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const subtleShadow = [
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
  ];

  static const primaryShadow = [
    BoxShadow(
      color: Color(0x594F46E5),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ];

  static const bottomNavShadow = [
    BoxShadow(
      color: Color(0x08000000),
      blurRadius: 16,
      offset: Offset(0, -6),
    ),
  ];

  static BoxDecoration cardDecoration({
    Color color = Colors.white,
    bool withShadow = true,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadii.card),
      border: Border.all(color: AppColors.border),
      boxShadow: withShadow ? subtleShadow : null,
    );
  }

  static BoxDecoration softIconDecoration({Color color = AppColors.muted}) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadii.control),
    );
  }

  static const sectionTitleStyle = TextStyle(
    color: AppColors.foreground,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  static const eyebrowStyle = TextStyle(
    color: AppColors.mutedForeground,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
  );
}
