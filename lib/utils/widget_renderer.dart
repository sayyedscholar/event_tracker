import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:home_widget/home_widget.dart';
import '../utils/date_utils.dart';
import '../utils/image_cache_service.dart';
import '../widgets/event_widget_card.dart';

class WidgetRenderer {
  // BUG FIX / CLEANUP: `context` was accepted but never referenced anywhere
  // in this function — dead parameter carried through every call site for
  // no reason. Removed.
  static Future<void> renderAndSaveWidget(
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
      final fontFamily = eventData['selectedFontFamily'] as String? ?? 'Default';
      final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? 22.0;
      final fontWeightIndex = eventData['fontWeight'] as int? ?? 7; // Default to bold
      final fontWeight = FontWeight.values[fontWeightIndex < FontWeight.values.length ? fontWeightIndex : 7];

      Color? fontColor;
      final rawFontColor = eventData['fontColor'];
      if (rawFontColor is int) {
        fontColor = Color(rawFontColor);
      } else if (rawFontColor is String) {
        fontColor = Color(int.tryParse(rawFontColor.replaceFirst('#', ''), radix: 16) ?? 0xFFFFFFFF);
      }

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
      
      // Save text data for Android to display (as fallback or for simple widgets)
      await HomeWidget.saveWidgetData<String>('event_title$suffix', title);
      await HomeWidget.saveWidgetData<String>('event_time$suffix', timeInfo);
      final hexColor = '#${colorValue.toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>('event_color$suffix', hexColor);
      
      final String fontColorHex = '#${(fontColor?.value ?? 0xFFFFFFFF).toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>('event_font_color$suffix', fontColorHex);

      await HomeWidget.saveWidgetData<String>('widget_font_family$suffix', fontFamily);

      final dynamic updatedAt = eventData['updatedAt'];
      final int? version = (updatedAt is Timestamp) ? updatedAt.millisecondsSinceEpoch : null;
      // BUG FIX: written so EventWidgetProvider/WidgetConfigActivity can
      // detect a stale cached render (see widget_image_version$suffix below).
      await HomeWidget.saveWidgetData<String>('event_updated_at$suffix', (version ?? 0).toString());

      // Cache the background image
      final finalBgUrl = globalBackgroundImageUrl ?? backgroundImageUrl;
      String? localImagePath;
      ImageProvider? imageProvider;

      // BUG FIX / CLEANUP: `clearCache` was accepted but never used anywhere
      // — event_form_page.dart passes clearCache: true on every save and it
      // silently did nothing. Wired it up for real: force-purge this event's
      // cached image before re-caching, so an edited image can't get stuck
      // behind a stale cache entry.
      if (clearCache && eventId != null) {
        await ImageCacheService().clearEventCache(eventId);
      }

      if (finalBgUrl != null && finalBgUrl.isNotEmpty) {
        localImagePath = await ImageCacheService().cacheImage(
          finalBgUrl,
          eventId ?? 'default',
          version: version,
        );
        if (localImagePath != null) {
          imageProvider = FileImage(File(localImagePath));
          // Save the local image path for Android
          await HomeWidget.saveWidgetData<String>('widget_bg_image$suffix', localImagePath);
        }
      }

      // Render the full widget with Google Fonts and overlay in Flutter
      // NOTE: renderFlutterWidget can be flaky in headless background tasks
      try {
        // PRE-LOAD FONT.
        // BUG FIX: GoogleFonts.pendingFonts() has no timeout of its own. In a
        // background isolate (Workmanager/AlarmManager callback) the network
        // can stall or the isolate can be throttled mid-download. Previously
        // this await could hang indefinitely, which meant the ENTIRE render
        // (including the background image + text) never completed — not just
        // the font. That is the actual cause of renders silently going stale:
        // one slow font download blocked everything downstream.
        // Fix: bound every font wait with a timeout and always fall through to
        // rendering (with system font) instead of hanging.
        if (fontFamily != 'Default') {
          try {
            final fontStyle = GoogleFonts.getFont(fontFamily);
            final _ = fontStyle.fontFamily; // triggers internal download
            await GoogleFonts.pendingFonts().timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                debugPrint('Font "$fontFamily" download timed out, using system font for this render');
                return <Future<void>>[];
              },
            );
          } catch (e) {
            debugPrint('Font loading failed for $fontFamily: $e');
          }
        }

        await HomeWidget.renderFlutterWidget(
          EventWidgetCard(
            title: title,
            timeInfo: timeInfo,
            backgroundColor: Color(colorValue),
            fontColor: fontColor,
            backgroundImageProvider: imageProvider,
            fontFamily: fontFamily,
            fontSize: fontSize,
            fontWeight: fontWeight,
          ),
          key: 'widget_image$suffix',
          logicalSize: const Size(400, 200),
          pixelRatio: 2.0,
        );
        // BUG FIX: stamp the render with the event's updatedAt version so
        // native code (WidgetConfigActivity, EventWidgetProvider) can detect
        // a stale cached render instead of trusting it forever.
        await HomeWidget.saveWidgetData<String>('widget_image_version$suffix', (version ?? 0).toString());
        debugPrint('Successfully rendered widget image with font: $fontFamily');
      } catch (e) {
        debugPrint('Flutter widget render failed: $e');
        // We DO NOT clear the image here. If rendering fails (e.g. background task issues),
        // it's better to show the last successful render or the native fallback
        // than to explicitly set it to empty and break the UI.
      }
      
      debugPrint('Widget saved and rendered: eventId=$eventId, title=$title, font=$fontFamily');
      
      await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');
    } catch (e) {
      debugPrint('Widget render error: $e');
    }
  }
}
