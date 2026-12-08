import 'package:flutter/material.dart';

class AppColors {
  // Primary Brand Palette
  static const Color espresso = Color(
    0xFF1C1410,
  ); // Primary dark header & buttons
  static const Color matcha = Color(
    0xFF2E6F40,
  ); // In-stock, success & loyalty stamps
  static const Color caramel = Color(
    0xFFD97724,
  ); // Prices, highlights & active badges
  static const Color oat = Color(0xFFFAF7F2); // Warm page background
  static const Color cream = Color(0xFFFFFFFF); // Card & modal surface
  static const Color sand = Color(0xFFEAE2D6); // Subtle borders & dividers
  static const Color terracotta = Color(0xFFDC2626); // Sold-out & error alerts

  // Supporting UI Tokens
  static const Color pinAmberBg = Color(
    0xFFFEF3C7,
  ); // 4-digit Handover PIN card fill
  static const Color textMuted = Color(0xFF78716C); // Stone-500 secondary copy

  // Backward-compatible aliases for teammate widgets
  static const Color primaryBlack = espresso;
  static const Color background = oat;
  static const Color cardWhite = cream;
  static const Color accentOrange = caramel;
  static const Color inStockGreen = matcha;
  static const Color soldOutRed = terracotta;
}
