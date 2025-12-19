import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Utility class for handling Google Fonts throughout the app
class FontUtils {
  /// Get preview text style for a given font name
  static TextStyle getPreviewStyle(
    String fontName, {
    double fontSize = 13,
    Color? textColor,
  }) {
    textColor ??= Colors.grey[700];
    final baseStyle = TextStyle(
      fontSize: fontSize,
      color: textColor,
    );

    if (fontName == 'Default') {
      return baseStyle;
    }

    try {
      return _getFontStyle(fontName, fontSize: fontSize, baseStyle: baseStyle);
    } catch (e) {
      return baseStyle;
    }
  }

  /// Get text style for preview card
  static TextStyle getPreviewCardStyle(
    String fontName, {
    required double fontSize,
    required FontWeight fontWeight,
    required Color textColor,
    bool withShadow = false,
  }) {
    final baseStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: textColor,
      shadows: withShadow
          ? [
              const Shadow(
                offset: Offset(1, 1),
                blurRadius: 3.0,
                color: Colors.black,
              ),
            ]
          : null,
    );

    if (fontName == 'Default') {
      return baseStyle;
    }

    try {
      return _getFontStyle(fontName, baseStyle: baseStyle);
    } catch (e) {
      return baseStyle;
    }
  }

  /// Internal helper to get font style based on font name
  static TextStyle _getFontStyle(
    String fontName, {
    double fontSize = 16,
    TextStyle? baseStyle,
  }) {
    baseStyle ??= TextStyle(fontSize: fontSize);

    switch (fontName) {
      case 'Pacifico':
        return GoogleFonts.pacifico(textStyle: baseStyle);
      case 'Lobster':
        return GoogleFonts.lobster(textStyle: baseStyle);
      case 'Dancing Script':
        return GoogleFonts.dancingScript(textStyle: baseStyle);
      case 'Permanent Marker':
        return GoogleFonts.permanentMarker(textStyle: baseStyle);
      case 'Bonbon':
        return GoogleFonts.bonbon(textStyle: baseStyle);
      case 'Caveat':
        return GoogleFonts.caveat(textStyle: baseStyle);
      case 'Great Vibes':
        return GoogleFonts.greatVibes(textStyle: baseStyle);
      case 'Playfair Display':
        return GoogleFonts.playfairDisplay(textStyle: baseStyle);
      case 'Indie Flower':
        return GoogleFonts.indieFlower(textStyle: baseStyle);
      case 'Fredoka One':
        return GoogleFonts.fredoka(textStyle: baseStyle);
      case 'Honk':
        return GoogleFonts.honk(textStyle: baseStyle);
      case 'Roboto':
        return GoogleFonts.roboto(textStyle: baseStyle);
      case 'Open Sans':
        return GoogleFonts.openSans(textStyle: baseStyle);
      case 'Lato':
        return GoogleFonts.lato(textStyle: baseStyle);
      case 'Raleway':
        return GoogleFonts.raleway(textStyle: baseStyle);
      case 'Montserrat':
        return GoogleFonts.montserrat(textStyle: baseStyle);
      case 'Poppins':
        return GoogleFonts.poppins(textStyle: baseStyle);
      case 'Ubuntu':
        return GoogleFonts.ubuntu(textStyle: baseStyle);
      case 'Quicksand':
        return GoogleFonts.quicksand(textStyle: baseStyle);
      case 'Oswald':
        return GoogleFonts.oswald(textStyle: baseStyle);
      case 'Bebas Neue':
        return GoogleFonts.bebasNeue(textStyle: baseStyle);
      case 'Bitter':
        return GoogleFonts.bitter(textStyle: baseStyle);
      case 'Cormorant Garamond':
        return GoogleFonts.cormorantGaramond(textStyle: baseStyle);
      case 'EB Garamond':
        return GoogleFonts.ebGaramond(textStyle: baseStyle);
      case 'Cinzel':
        return GoogleFonts.cinzel(textStyle: baseStyle);
      case 'Righteous':
        return GoogleFonts.righteous(textStyle: baseStyle);
      case 'Bangers':
        return GoogleFonts.bangers(textStyle: baseStyle);
      case 'Fredoka':
        return GoogleFonts.fredoka(textStyle: baseStyle);
      case 'Varela Round':
        return GoogleFonts.varelaRound(textStyle: baseStyle);
      case 'Allura':
        return GoogleFonts.allura(textStyle: baseStyle);
      case 'Arizonia':
        return GoogleFonts.arizonia(textStyle: baseStyle);
      case 'Cookie':
        return GoogleFonts.cookie(textStyle: baseStyle);
      case 'Damion':
        return GoogleFonts.damion(textStyle: baseStyle);
      case 'Satisfy':
        return GoogleFonts.satisfy(textStyle: baseStyle);
      case 'Parisienne':
        return GoogleFonts.parisienne(textStyle: baseStyle);
      case 'Tangerine':
        return GoogleFonts.tangerine(textStyle: baseStyle);
      case 'Dawning of a New Day':
        return GoogleFonts.dawningOfANewDay(textStyle: baseStyle);
      case 'Gloria Hallelujah':
        return GoogleFonts.gloriaHallelujah(textStyle: baseStyle);
      case 'Handlee':
        return GoogleFonts.handlee(textStyle: baseStyle);
      case 'Chewy':
        return GoogleFonts.chewy(textStyle: baseStyle);
      case 'Kranky':
        return GoogleFonts.kranky(textStyle: baseStyle);
      case 'Comfortaa':
        return GoogleFonts.comfortaa(textStyle: baseStyle);
      case 'Baloo 2':
        return GoogleFonts.baloo2(textStyle: baseStyle);
      case 'Exo':
        return GoogleFonts.exo(textStyle: baseStyle);
      case 'Space Mono':
        return GoogleFonts.spaceMono(textStyle: baseStyle);
      case 'Inconsolata':
        return GoogleFonts.inconsolata(textStyle: baseStyle);
      case 'DM Sans':
        return GoogleFonts.dmSans(textStyle: baseStyle);
      case 'Inter':
        return GoogleFonts.inter(textStyle: baseStyle);
      case 'IBM Plex Sans':
        return GoogleFonts.ibmPlexSans(textStyle: baseStyle);
      case 'Garamond':
        return GoogleFonts.crimsonText(textStyle: baseStyle);
      case 'Lora':
        return GoogleFonts.lora(textStyle: baseStyle);
      case 'Merriweather':
        return GoogleFonts.merriweather(textStyle: baseStyle);
      default:
        return baseStyle;
    }
  }

  /// Search fonts by query
  static List<Map<String, String>> searchFonts(
    List<Map<String, String>> allFonts,
    String query,
  ) {
    if (query.isEmpty) {
      return allFonts;
    }
    return allFonts
        .where(
            (font) => font['name']!.toLowerCase().contains(query.toLowerCase()))
        .toList();
  }
}
