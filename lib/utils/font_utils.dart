import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class FontUtils {
  static TextStyle getPreviewStyle(String fontName, {double fontSize = 13, Color? textColor}) {
    textColor ??= Colors.grey[700];
    final baseStyle = TextStyle(fontSize: fontSize, color: textColor);
    if (fontName == 'Default') return baseStyle;
    return _getFontStyle(fontName, baseStyle: baseStyle);
  }

  static TextStyle getPreviewCardStyle(String fontName, {required double fontSize, required FontWeight fontWeight, required Color textColor, bool withShadow = false}) {
    final baseStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: textColor,
      shadows: withShadow ? [const Shadow(offset: Offset(1, 1), blurRadius: 3.0, color: Colors.black)] : null,
    );
    if (fontName == 'Default') return baseStyle;
    return _getFontStyle(fontName, baseStyle: baseStyle);
  }

  static TextStyle _getFontStyle(String fontName, {TextStyle? baseStyle}) {
    try {
      // DYNAMIC LOADING: This allows any Google Font name to work automatically!
      return GoogleFonts.getFont(fontName, textStyle: baseStyle);
    } catch (e) {
      // If the name is invalid, fallback to Default
      return baseStyle ?? const TextStyle();
    }
  }

  static List<Map<String, String>> searchFonts(List<Map<String, String>> allFonts, String query) {
    if (query.isEmpty) return allFonts;
    return allFonts.where((font) => font['name']!.toLowerCase().contains(query.toLowerCase())).toList();
  }
}
