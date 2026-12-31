import 'package:flutter/material.dart';

/// Centralized fintech typography system using bundled offline Inter as primary
/// font and Noto Sans Tamil as fallback for Tamil names and addresses.
class AppTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fontFamilyFallback = ['NotoSansTamil'];
  static const List<FontFeature> tabularFeatures = [FontFeature.tabularFigures()];

  /// Primary hero financial amounts (30-32sp, weight 700, tabular numerals).
  static TextStyle amountHero({
    required Color color,
    FontWeight fontWeight = FontWeight.w700,
    double fontSize = 31,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontFeatures: tabularFeatures,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: -0.45,
      height: 1.15,
    );
  }

  /// Stat card / summary monetary figures (tabular numerals).
  static TextStyle amountCard({
    required Color color,
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w700,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontFeatures: tabularFeatures,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: -0.25,
      height: 1.2,
    );
  }

  /// Right-aligned borrower list / loan row monetary amounts (15-16sp, w600).
  static TextStyle amountList({
    required Color color,
    double fontSize = 15.5,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontFeatures: tabularFeatures,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.25,
    );
  }

  /// Screen titles (20sp, weight 600).
  static TextStyle screenTitle({required Color color}) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      color: color,
      letterSpacing: -0.2,
      height: 1.25,
    );
  }

  /// Section headings (15-17sp, weight 600).
  static TextStyle sectionHeading({
    required Color color,
    double fontSize = 16,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      color: color,
      letterSpacing: -0.1,
      height: 1.3,
    );
  }

  /// Borrower names & primary list text (15-16sp, weight 600, Tamil-safe).
  static TextStyle borrowerName({
    required Color color,
    double fontSize = 15.5,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: 0.0,
      height: 1.35,
    );
  }

  /// Body text (14sp, weight 400-500).
  static TextStyle body({
    required Color color,
    FontWeight fontWeight = FontWeight.w400,
    double fontSize = 14,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.4,
    );
  }

  /// Secondary information such as addresses & subtitles (12-13sp, weight 400).
  static TextStyle secondary({
    required Color color,
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w400,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: 0.0,
      height: 1.35,
    );
  }

  /// Status indicators & badges (12sp, weight 600, tabular numerals).
  static TextStyle status({
    required Color color,
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontFeatures: tabularFeatures,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.25,
    );
  }

  /// Buttons & navigation labels (13-14sp, weight 600).
  static TextStyle label({
    required Color color,
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.25,
    );
  }

  /// Builds the global Material [TextTheme] with Inter + Noto Sans Tamil fallback.
  static TextTheme buildTextTheme({
    required Color primaryColor,
    required Color secondaryColor,
  }) {
    const base = TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );

    return TextTheme(
      displayLarge: base.copyWith(
        color: primaryColor,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        fontFeatures: tabularFeatures,
        letterSpacing: -0.45,
        height: 1.15,
      ),
      displayMedium: base.copyWith(
        color: primaryColor,
        fontSize: 28,
        fontWeight: FontWeight.w600,
        fontFeatures: tabularFeatures,
        letterSpacing: -0.3,
        height: 1.2,
      ),
      headlineMedium: base.copyWith(
        color: primaryColor,
        fontSize: 21,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
      ),
      titleLarge: base.copyWith(
        color: primaryColor,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
      ),
      titleMedium: base.copyWith(
        color: primaryColor,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      titleSmall: base.copyWith(
        color: primaryColor,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      bodyLarge: base.copyWith(
        color: primaryColor,
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.4,
      ),
      bodyMedium: base.copyWith(
        color: secondaryColor,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodySmall: base.copyWith(
        color: secondaryColor,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.35,
      ),
      labelLarge: base.copyWith(
        color: primaryColor,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
      labelMedium: base.copyWith(
        color: secondaryColor,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.25,
      ),
      labelSmall: base.copyWith(
        color: secondaryColor,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        fontFeatures: tabularFeatures,
        height: 1.25,
      ),
    );
  }
}
