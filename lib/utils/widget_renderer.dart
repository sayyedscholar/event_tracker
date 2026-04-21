import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../utils/date_utils.dart';
import '../utils/image_cache_service.dart';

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
      
      // Save text data for Android to display
      await HomeWidget.saveWidgetData<String>('event_title$suffix', title);
      await HomeWidget.saveWidgetData<String>('event_time$suffix', timeInfo);
      final hexColor = '#${colorValue.toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>('event_color$suffix', hexColor);

      // Cache the background image (both HTTP URLs and local gallery files)
      final finalBgUrl = globalBackgroundImageUrl ?? backgroundImageUrl;
      String? localImagePath;

      if (finalBgUrl != null && finalBgUrl.isNotEmpty) {
        // Use cacheImage for all images - it handles both HTTP and local files
        localImagePath = await ImageCacheService().cacheImage(
          finalBgUrl,
          eventId ?? 'default',
        );
        // Ensure image is fully written to disk
        if (localImagePath != null) {
          await Future.delayed(const Duration(milliseconds: 200));
        }
      }

      // Save the local image path for Android to load
      await HomeWidget.saveWidgetData<String>('widget_bg_image$suffix', localImagePath ?? '');
      // Also save original URL as fallback
      if (finalBgUrl != null && finalBgUrl.isNotEmpty) {
        await HomeWidget.saveWidgetData<String>('widget_image_url$suffix', finalBgUrl);
      }
      
      // Clear any old Flutter-rendered widget images to prevent text duplication
      // Old images have text baked in which would cause double text with native text views
      await HomeWidget.saveWidgetData<String>('widget_image$suffix', '');
      await HomeWidget.saveWidgetData<String>('widget_image_path$suffix', '');
      
      // Also clear any old metadata that might reference rendered images
      if (eventId != null) {
        await HomeWidget.saveWidgetData<String>('rendered_widget_$eventId', '');
      }
      
      debugPrint('Widget saved: eventId=$eventId, title=$title, image=$localImagePath');
      
      await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');
    } catch (e) {
      debugPrint('Widget render error: $e');
    }
  }
}
