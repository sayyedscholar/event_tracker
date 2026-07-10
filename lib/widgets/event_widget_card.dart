import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:ui' as ui;

class EventWidgetCard extends StatelessWidget {
  final String title;
  final String timeInfo;
  final Color backgroundColor;
  final Color? fontColor;
  final ImageProvider? backgroundImageProvider;
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;

  const EventWidgetCard({
    super.key,
    required this.title,
    required this.timeInfo,
    required this.backgroundColor,
    this.fontColor,
    this.backgroundImageProvider,
    this.fontFamily = 'Default',
    this.fontSize = 22.0,
    this.fontWeight = FontWeight.bold,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasBackground = backgroundImageProvider != null;
    
    // Choose text color: custom if provided, otherwise based on background luminance
    final Color textColor = fontColor ?? (hasBackground 
        ? Colors.white 
        : (backgroundColor.computeLuminance() > 0.5 ? Colors.black : Colors.white));

    TextStyle style = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: textColor,
      shadows: hasBackground ? [
        const Shadow(
          offset: Offset(1, 1),
          blurRadius: 4.0,
          color: Colors.black,
        ),
      ] : null,
    );

    if (fontFamily != 'Default') {
      try {
        style = GoogleFonts.getFont(fontFamily, textStyle: style);
      } catch (_) {
        // Fallback to default
      }
    }

    return Directionality(
      textDirection: ui.TextDirection.ltr,
      child: Container(
        width: 400,
        height: 200,
        decoration: BoxDecoration(
          color: backgroundColor,
          image: hasBackground
              ? DecorationImage(
                  image: backgroundImageProvider!,
                  fit: BoxFit.cover,
                )
              : null,
        ),
        child: Stack(
          children: [
            if (hasBackground)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.2),
                      Colors.black.withOpacity(0.6),
                    ],
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: style,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (timeInfo.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        timeInfo,
                        style: style.copyWith(
                          fontSize: fontSize * 0.75,
                          fontWeight: FontWeight.normal,
                          color: textColor.withOpacity(hasBackground ? 0.9 : 0.8),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
