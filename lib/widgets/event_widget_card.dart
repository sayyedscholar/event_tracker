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
    // Priority: Provider -> URL -> Null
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            color: backgroundColor,
            child: Stack(
              children: [
                if (image != null)
                  Positioned.fill(
                    child: Image(
                      image: image,
                      fit: BoxFit.cover,
                      frameBuilder:
                          (context, child, frame, wasSynchronouslyLoaded) {
                        if (wasSynchronouslyLoaded) return child;
                        return AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                          child: child,
                        );
                      },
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
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FontUtils.getPreviewCardStyle(
                          fontFamily,
                          fontSize: fontSize,
                          fontWeight: FontWeight.bold,
                          textColor: textColor,
                          withShadow: hasBackground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('dd-MM-yyyy').format(date),
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              hasBackground ? Colors.white70 : Colors.black87,
                          shadows: hasBackground
                              ? [
                                  const Shadow(
                                      offset: Offset(1, 1),
                                      blurRadius: 2,
                                      color: Colors.black)
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        timeInfo,
                        maxLines: 2,
                        softWrap: true,
                        overflow: TextOverflow.ellipsis,
                        style: FontUtils.getPreviewCardStyle(
                          fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          textColor: textColor,
                          withShadow: hasBackground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
