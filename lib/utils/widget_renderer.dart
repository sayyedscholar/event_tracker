import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../utils/date_utils.dart';
import '../widgets/event_widget_card.dart';

class WidgetRenderer {
  static Future<void> renderAndSaveWidget(
    BuildContext? context,
    Map<String, dynamic> eventData, {
    String? eventId,
    String? globalBackgroundImageUrl,
    bool clearCache = false,
  }) async {
    try {
      final title = eventData['title'] as String? ?? 'No Title';
      final dateStr = eventData['date'] as String?;
      final date = dateStr != null ? DateTime.parse(dateStr) : null;
      
      int colorValue = 0xFF2196F3;
      final rawColor = eventData['backgroundColor'];
      if (rawColor is int) {
        colorValue = rawColor;
      } else if (rawColor is String) {
        colorValue = int.tryParse(rawColor.replaceFirst('#', ''), radix: 16) ?? 0xFF2196F3;
      }
      
      final selectedFontFamily = eventData['selectedFontFamily'] as String? ?? 'Default';
      final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? 22.0;
      final fontWeightIndex = eventData['fontWeight'] as int? ?? 4;
      final backgroundImageUrl = eventData['backgroundImageUrl'] as String?;

      String timeInfo = '';
      if (date != null) {
        if (eventData['isCombined'] == true) {
          final info = DateUtilsHelper.calculateBirthInfo(date);
          timeInfo = 'Since: ${info['since']}\nUntil: ${info['until']}';
        } else {
          timeInfo = DateUtilsHelper.formatTimeDiff(date);
        }
      }

      final suffix = eventId != null ? '_$eventId' : '';
      await HomeWidget.saveWidgetData<String>('event_title$suffix', title);
      await HomeWidget.saveWidgetData<String>('event_time$suffix', timeInfo);
      
      final hexColor = '#${colorValue.toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>('event_color$suffix', hexColor);

      final finalBgUrl = globalBackgroundImageUrl ?? backgroundImageUrl;
      ImageProvider? bgImageProvider;

      if (finalBgUrl != null && finalBgUrl.isNotEmpty) {
        if (finalBgUrl.startsWith('http')) {
          try {
            // ROBUST: Force download and wait for cache
            final file = await DefaultCacheManager().getSingleFile(finalBgUrl);
            bgImageProvider = FileImage(file);
          } catch (_) {}
        } else if (File(finalBgUrl).existsSync()) {
          bgImageProvider = FileImage(File(finalBgUrl));
        }
      }

      // Ensure fonts are loaded before render
      if (selectedFontFamily != 'Default') {
        try { await GoogleFonts.pendingFonts(); } catch (_) {}
      }

      // DELAYED RENDER: Give the system a moment to settle
      await Future.delayed(const Duration(milliseconds: 500));

      final renderPath = await HomeWidget.renderFlutterWidget(
        SizedBox(
          width: 400, height: 200,
          child: EventWidgetCard(
            title: title,
            date: date ?? DateTime.now(),
            timeInfo: timeInfo,
            backgroundColor: Color(colorValue),
            backgroundImageUrl: finalBgUrl,
            backgroundImageProvider: bgImageProvider,
            fontFamily: selectedFontFamily,
            fontSize: fontSize,
            fontWeight: FontWeight.values[fontWeightIndex.clamp(0, 8)],
          ),
        ),
        key: 'widget_image$suffix',
        logicalSize: const Size(400, 200),
        pixelRatio: 2.0,
      );

      if (renderPath != null) {
        await HomeWidget.saveWidgetData<String>('widget_image$suffix', renderPath);
        await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');
      }
    } catch (_) {}
  }
}
