import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:home_widget/home_widget.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../utils/font_utils.dart';
import '../utils/date_utils.dart';
import '../widgets/event_widget_card.dart';

class WidgetRenderer {
  static Future<void> renderAndSaveWidget(
    BuildContext context,
    Map<String, dynamic> eventData, {
    String? eventId,
    String? globalBackgroundImageUrl,
    bool clearCache = false,
  }) async {
    try {
      final title = eventData['title'] as String? ?? 'No Title';
      final dateStr = eventData['date'] as String?;
      final date = dateStr != null ? DateTime.parse(dateStr) : null;
      final backgroundColor =
          eventData['backgroundColor'] as int? ?? 0xFF2196F3;
      final selectedFontFamily =
          eventData['selectedFontFamily'] as String? ?? 'Default';
      final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? 16.0;
      final fontWeight = eventData['fontWeight'] as int? ?? 3; // Normal
      final backgroundImageUrl = eventData['backgroundImageUrl'] as String?;
      final timeInfoOverride = eventData['timeInfo'] as String?;

      String timeInfo;
      if (timeInfoOverride == null && date != null) {
        if (eventData['isCombined'] == true) {
          final info = DateUtilsHelper.calculateBirthInfo(date);
          final since = info['since'];
          final until = info['until'];
          timeInfo = 'Since: $since\nUntil: $until';
        } else {
          timeInfo = DateUtilsHelper.formatTimeDiff(date);
        }
      } else {
        timeInfo = timeInfoOverride ?? '';
      }

      final suffix = eventId != null ? '_$eventId' : '';

      await HomeWidget.saveWidgetData<String>('event_title$suffix', title);
      await HomeWidget.saveWidgetData<String>('event_time$suffix', timeInfo);
      await HomeWidget.saveWidgetData<String>('event_date$suffix',
          date != null ? DateFormat('dd-MM-yyyy').format(date) : '');
      await HomeWidget.saveWidgetData<int>(
          'background_color$suffix', backgroundColor);

      // Support custom background image URL from deep link parameter
      final customBgImage = globalBackgroundImageUrl;
      final finalBackgroundImageUrl = customBgImage ?? backgroundImageUrl;

      if (clearCache &&
          finalBackgroundImageUrl != null &&
          finalBackgroundImageUrl.isNotEmpty) {
        try {
          await DefaultCacheManager().removeFile(finalBackgroundImageUrl);
        } catch (_) {}
      }

      await HomeWidget.saveWidgetData<String>(
          'background_image_url$suffix', finalBackgroundImageUrl ?? '');
      await HomeWidget.saveWidgetData<String>(
          'font_family$suffix', selectedFontFamily);
      await HomeWidget.saveWidgetData<double>('font_size$suffix', fontSize);

      // Render the widget to an image
      ImageProvider? bgImageProvider;
      // Only use the URL if we can successfully convert it to a MemoryImage loaded from cache.
      // Otherwise, the widget might render blank (transparent) because NetworkImage isn't ready in time.
      String? effectiveImageUrl;

      // Ensure the font is loaded before rendering
      if (selectedFontFamily != 'Default') {
        try {
          // Trigger font loading
          FontUtils.getPreviewCardStyle(
            selectedFontFamily,
            fontSize: 16,
            fontWeight: FontWeight.normal,
            textColor: Colors.black,
          );
          // Wait for pending fonts to load
          await GoogleFonts.pendingFonts();
        } catch (e) {
          if (kDebugMode) print('Error loading font for widget: $e');
        }
      }

      if (finalBackgroundImageUrl != null &&
          finalBackgroundImageUrl.isNotEmpty) {
        try {
          final file = await DefaultCacheManager()
              .getSingleFile(finalBackgroundImageUrl);
          final bytes = await file.readAsBytes();
          bgImageProvider = MemoryImage(bytes);
          effectiveImageUrl = finalBackgroundImageUrl;
        } catch (e) {
          if (kDebugMode) print('Error downloading widget background: $e');
          // If download fails, we fallback to NULL for effectiveImageUrl.
          // This ensures EventWidgetCard renders the solid backgroundColor instead of an empty container.
          // Try direct HTTP fetch as a fallback
          try {
            final uri = Uri.parse(finalBackgroundImageUrl);
            final httpClient = HttpClient();
            final request = await httpClient.getUrl(uri);
            final response = await request.close();
            if (response.statusCode == 200) {
              final bytes = await consolidateHttpClientResponseBytes(response);
              bgImageProvider = MemoryImage(bytes);
              effectiveImageUrl = finalBackgroundImageUrl;
            }
          } catch (e2) {
            if (kDebugMode) print('Secondary fetch failed: $e2');
          }
        }
      }

      final renderPath = await HomeWidget.renderFlutterWidget(
        SizedBox(
          width: 330,
          height: 160,
          child: EventWidgetCard(
            title: title,
            date: date ?? DateTime.now(),
            timeInfo: timeInfo,
            backgroundColor: Color(backgroundColor),
            backgroundImageUrl: effectiveImageUrl,
            backgroundImageProvider: bgImageProvider,
            fontFamily: selectedFontFamily,
            fontSize: fontSize,
            fontWeight: FontWeight
                .values[fontWeight < FontWeight.values.length ? fontWeight : 4],
          ),
        ),
        key: 'widget_image$suffix',
        logicalSize: const Size(330, 160),
        pixelRatio:
            MediaQuery.of(context).devicePixelRatio, // Use device pixel ratio
      );

      // Save the path to the rendered image so Native code can pick it up
      await HomeWidget.saveWidgetData<String>(
          'widget_image$suffix', renderPath);

      await HomeWidget.updateWidget(
        androidName: 'EventWidgetProvider',
        iOSName: 'EventWidget',
      );
    } catch (e) {
      if (kDebugMode) print('Error updating widget: $e');
    }
  }
}
