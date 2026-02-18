import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import '../utils/font_utils.dart';

class EventWidgetCard extends StatelessWidget {
  final String title;
  final DateTime date;
  final String timeInfo;
  final Color backgroundColor;
  final String? backgroundImageUrl;
  final ImageProvider? backgroundImageProvider;
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;

  const EventWidgetCard({
    super.key,
    required this.title,
    required this.date,
    required this.timeInfo,
    required this.backgroundColor,
    this.backgroundImageUrl,
    this.backgroundImageProvider,
    this.fontFamily = 'Default',
    this.fontSize = 16.0,
    this.fontWeight = FontWeight.normal,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasBackground =
        backgroundImageProvider != null || backgroundImageUrl != null;
    final textColor = hasBackground ? Colors.white : Colors.black;

    ImageProvider? image;
    if (backgroundImageProvider != null) {
      image = backgroundImageProvider;
    } else if (backgroundImageUrl != null) {
      image = NetworkImage(backgroundImageUrl!);
    }

    return Directionality(
      textDirection: ui.TextDirection.ltr,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 400,
          height: 200,
          color: backgroundColor,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (image != null)
                Positioned.fill(
                  child: Image(
                    image: image,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(color: backgroundColor);
                    },
                  ),
                ),
              if (hasBackground)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.4),
                  ),
                ),
              // Main content container
              Positioned.fill(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: FontUtils.getPreviewCardStyle(
                            fontFamily,
                            fontSize: fontSize.clamp(16.0, 24.0), 
                            fontWeight: FontWeight.bold,
                            textColor: textColor,
                            withShadow: hasBackground,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('dd-MM-yyyy').format(date),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: hasBackground ? Colors.white70 : Colors.black87,
                            shadows: hasBackground
                                ? [const Shadow(offset: Offset(1, 1), blurRadius: 2, color: Colors.black)]
                                : null,
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Separator line
                        Container(
                          width: 60,
                          height: 1.5,
                          decoration: BoxDecoration(
                            color: hasBackground ? Colors.white38 : Colors.black26,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          timeInfo,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: FontUtils.getPreviewCardStyle(
                            fontFamily,
                            fontSize: (fontSize * 0.85).clamp(12.0, 18.0),
                            fontWeight: FontWeight.w600,
                            textColor: textColor,
                            withShadow: hasBackground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
