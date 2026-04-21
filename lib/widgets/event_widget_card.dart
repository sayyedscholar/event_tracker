import 'package:flutter/material.dart';
import 'dart:ui' as ui;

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
    final bool hasBackground = backgroundImageProvider != null;

    // Flutter renders ONLY background - text is handled by Android native views
    return Directionality(
      textDirection: ui.TextDirection.ltr,
      child: Container(
        width: 400,
        height: 200,
        color: backgroundColor,
        child: hasBackground
            ? Image(
                image: backgroundImageProvider!,
                fit: BoxFit.cover,
                width: 400,
                height: 200,
              )
            : null,
      ),
    );
  }
}
