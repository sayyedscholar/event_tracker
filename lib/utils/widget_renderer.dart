import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../utils/date_utils.dart';
import '../utils/image_cache_service.dart';
import '../widgets/event_widget_card.dart';

class WidgetRenderer {
  static const String _renderSubdir = 'home_widget';

  /// Serialises renders for the same event so two callers (app + background
  /// worker) can never write the widget PNG at the same time. Overlapping
  /// writes used to truncate the PNG, which made BitmapFactory return null
  /// and the widget fall back to a picture-less card.
  static final Map<String, Future<void>> _renderChains = {};

  static Future<void> renderAndSaveWidget(
    Map<String, dynamic> eventData, {
    String? eventId,
    String? globalBackgroundImageUrl,
    bool clearCache = false,
  }) {
    final key = eventId ?? 'default';
    final previous = _renderChains[key] ?? Future<void>.value();
    final next = previous
        .catchError((_) {})
        .then((_) => _renderAndSaveWidget(
              eventData,
              eventId: eventId,
              globalBackgroundImageUrl: globalBackgroundImageUrl,
              clearCache: clearCache,
            ));
    _renderChains[key] = next;
    // Drop the chain once this render finishes so the map does not grow.
    next.whenComplete(() {
      if (identical(_renderChains[key], next)) {
        _renderChains.remove(key);
      }
    });
    return next;
  }

  static Future<void> _renderAndSaveWidget(
    Map<String, dynamic> eventData, {
    String? eventId,
    String? globalBackgroundImageUrl,
    bool clearCache = false,
  }) async {
    try {
      final title = eventData['title'] as String? ?? 'No Title';
      final dateStr = eventData['date'] as String?;
      final date = dateStr != null ? DateTime.tryParse(dateStr) : null;

      int colorValue = 0xFF2196F3;
      final rawColor = eventData['backgroundColor'];
      if (rawColor is int) {
        colorValue = rawColor;
      } else if (rawColor is String) {
        colorValue =
            int.tryParse(rawColor.replaceFirst('#', ''), radix: 16) ??
                0xFF2196F3;
      }

      final backgroundImageUrl = eventData['backgroundImageUrl'] as String?;
      final fontFamily = eventData['selectedFontFamily'] as String? ??
          eventData['fontFamily'] as String? ??
          'Default';
      final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? 22.0;
      final fontWeightIndex = eventData['fontWeight'] as int? ?? 7;
      final fontWeight = FontWeight.values[
          fontWeightIndex < FontWeight.values.length ? fontWeightIndex : 7];

      Color? fontColor;
      final rawFontColor = eventData['fontColor'];
      if (rawFontColor is int) {
        fontColor = Color(rawFontColor);
      } else if (rawFontColor is String) {
        fontColor =
            Color(int.tryParse(rawFontColor.replaceFirst('#', ''), radix: 16) ??
                0xFFFFFFFF);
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
      final eventKey = eventId ?? 'default';

      final dynamic updatedAt = eventData['updatedAt'];
      final int? version =
          (updatedAt is Timestamp) ? updatedAt.millisecondsSinceEpoch : null;

      // Save text data for Android to display (as fallback or for simple widgets)
      await HomeWidget.saveWidgetData<String>('event_title$suffix', title);
      await HomeWidget.saveWidgetData<String>('event_time$suffix', timeInfo);
      final hexColor = '#${colorValue.toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>('event_color$suffix', hexColor);

      final String fontColorHex =
          '#${(fontColor?.value ?? 0xFFFFFFFF).toRadixString(16).padLeft(8, '0')}';
      await HomeWidget.saveWidgetData<String>(
          'event_font_color$suffix', fontColorHex);

      await HomeWidget.saveWidgetData<String>(
          'widget_font_family$suffix', fontFamily);
      await HomeWidget.saveWidgetData<String>(
          'event_updated_at$suffix', (version ?? 0).toString());

      // Cache the background image
      final finalBgUrl = globalBackgroundImageUrl ?? backgroundImageUrl;
      String? localImagePath;
      ImageProvider? imageProvider;

      if (finalBgUrl != null && finalBgUrl.isNotEmpty) {
        localImagePath = await ImageCacheService().cacheImage(
          finalBgUrl,
          eventKey,
          version: version,
          // `clearCache` means "the user just saved this event", so refresh
          // the bitmap - but cacheImage keeps the old copy if the refresh
          // fails (e.g. offline). Previously this path deleted the cached
          // image first, so a failed download left the widget with nothing.
          forceRefresh: clearCache,
        );
        if (localImagePath != null) {
          imageProvider = FileImage(File(localImagePath));
          // Save the local image path for Android
          await HomeWidget.saveWidgetData<String>(
              'widget_bg_image$suffix', localImagePath);
        } else if (clearCache) {
          // No image at all (couldn't be fetched and nothing was cached).
          await HomeWidget.saveWidgetData<String>('widget_bg_image$suffix', '');
        }
      } else {
        // The user removed the image / selected a solid colour.
        await HomeWidget.saveWidgetData<String>('widget_bg_image$suffix', '');
        if (clearCache && eventId != null) {
          await ImageCacheService().clearEventCache(eventId);
        }
      }

      // The full-render PNG lives in a stable, predictable location.
      final stablePath = await _stableRenderPath(suffix);
      final stableFile = File(stablePath);

      final int? imageMtime = _fileModifiedMs(localImagePath);
      final signature = _renderSignature(
        title: title,
        timeInfo: timeInfo,
        colorValue: colorValue,
        fontColor: fontColorHex,
        fontFamily: fontFamily,
        fontSize: fontSize,
        fontWeightIndex: fontWeightIndex,
        imagePath: localImagePath,
        imageMtime: imageMtime,
      );
      final previousSignature =
          await HomeWidget.getWidgetData<String>('widget_render_signature$suffix');

      // Nothing changed since the last successful render - skip the expensive
      // Flutter render (and the write that could race another render). The
      // widget is still refreshed so the launcher redraws what is on disk.
      if (!clearCache &&
          previousSignature == signature &&
          stableFile.existsSync() &&
          stableFile.lengthSync() > 0) {
        debugPrint('Widget render skipped (unchanged): $eventKey');
        await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');
        return;
      }

      // Render the full widget with Google Fonts and overlay in Flutter.
      // NOTE: renderFlutterWidget can be flaky in headless background tasks.
      try {
        // PRE-LOAD FONT. Bound every font wait with a timeout and always fall
        // through to rendering (with the system font) instead of hanging.
        if (fontFamily != 'Default') {
          try {
            final fontStyle = GoogleFonts.getFont(fontFamily);
            final _ = fontStyle.fontFamily; // triggers internal download
            await GoogleFonts.pendingFonts().timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                debugPrint(
                    'Font "$fontFamily" download timed out, using system font for this render');
                return <Future<void>>[];
              },
            );
          } catch (e) {
            debugPrint('Font loading failed for $fontFamily: $e');
          }
        }

        // PRE-LOAD THE BACKGROUND IMAGE.
        // This is the key fix for disappearing images: the widget image is
        // produced by painting the card ONCE. Image widgets (FileImage /
        // NetworkImage) decode asynchronously, so without precaching the
        // single captured frame frequently contained only the gradient/colour
        // and no photo. The next widget refresh would overwrite a perfectly
        // good render with an image-less one.
        if (imageProvider != null) {
          try {
            await _precacheImage(imageProvider).timeout(
              const Duration(seconds: 10),
              onTimeout: () {
                debugPrint('Background image precache timed out for $eventKey');
              },
            );
          } catch (e) {
            debugPrint('Background image precache failed for $eventKey: $e');
          }
        }

        // Render under a unique key first, then move the PNG into the stable
        // path atomically. renderFlutterWidget writes with a plain
        // File.writeAsBytes, so two concurrent renders sharing one key could
        // truncate each other's output.
        final tempKey =
            'render_tmp_${DateTime.now().microsecondsSinceEpoch}$suffix';
        final tempPath = await HomeWidget.renderFlutterWidget(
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
          key: tempKey,
          logicalSize: const Size(400, 200),
          pixelRatio: 2.0,
        );

        final tempFile = File(tempPath);
        await stableFile.parent.create(recursive: true);
        await _replaceFileAtomically(tempFile, stableFile);
        await _cleanupTempRenders(stableFile.parent);

        // renderFlutterWidget also saved the throwaway key -> path. Remove it
        // so the widget preferences don't grow a new entry on every render.
        await HomeWidget.saveWidgetData<String>(tempKey, null);

        await HomeWidget.saveWidgetData<String>(
            'widget_image$suffix', stablePath);
        await HomeWidget.saveWidgetData<String>(
            'widget_image_version$suffix', (version ?? 0).toString());
        await HomeWidget.saveWidgetData<String>(
            'widget_render_signature$suffix', signature);
        debugPrint('Successfully rendered widget image with font: $fontFamily');
      } catch (e) {
        debugPrint('Flutter widget render failed: $e');
        // We DO NOT clear anything here. If rendering fails (e.g. background
        // task issues), it's better to show the last successful render or the
        // native fallback than to explicitly set it to empty and break the UI.
      }

      debugPrint(
          'Widget saved and rendered: eventId=$eventId, title=$title, font=$fontFamily');

      await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');
    } catch (e) {
      debugPrint('Widget render error: $e');
    }
  }

  static int? _fileModifiedMs(String? filePath) {
    if (filePath == null) return null;
    try {
      final file = File(filePath);
      if (!file.existsSync()) return null;
      return file.statSync().modified.millisecondsSinceEpoch;
    } catch (_) {
      return null;
    }
  }

  /// Deterministic signature of everything that affects the rendered PNG.
  static String _renderSignature({
    required String title,
    required String timeInfo,
    required int colorValue,
    required String fontColor,
    required String fontFamily,
    required double fontSize,
    required int fontWeightIndex,
    required String? imagePath,
    required int? imageMtime,
  }) {
    final raw = [
      'v1',
      title,
      timeInfo,
      colorValue,
      fontColor,
      fontFamily,
      fontSize.toStringAsFixed(2),
      fontWeightIndex,
      imagePath ?? '',
      imageMtime ?? 0,
    ].join('|');
    var hash = 0x811C9DC5;
    for (final unit in raw.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static Future<String> _stableRenderPath(String suffix) async {
    final dir = await getApplicationSupportDirectory();
    return path.join(dir.path, _renderSubdir, 'widget_image$suffix.png');
  }

  /// Resolve [provider] once so its decoded image is in Flutter's image cache
  /// before renderFlutterWidget captures the frame.
  static Future<void> _precacheImage(ImageProvider provider) {
    final completer = Completer<void>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    void finish() {
      if (!completer.isCompleted) completer.complete();
      stream.removeListener(listener);
    }

    listener = ImageStreamListener(
      (image, synchronousCall) => finish(),
      onError: (error, stackTrace) => finish(),
    );
    stream.addListener(listener);
    return completer.future;
  }

  /// Move [source] over [target] in one step on Android. On platforms where
  /// rename cannot overwrite, fall back to a shortest-possible delete + rename.
  static Future<void> _replaceFileAtomically(File source, File target) async {
    try {
      await source.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) {
        await target.delete();
      }
      await source.rename(target.path);
    }
  }

  /// Delete abandoned temp renders so they don't pile up in storage.
  static Future<void> _cleanupTempRenders(Directory dir) async {
    try {
      final cutoff = DateTime.now().subtract(const Duration(hours: 1));
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = path.basename(entity.path);
        if (!name.startsWith('render_tmp_') || !name.endsWith('.png')) continue;
        try {
          if (entity.statSync().modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {}
      }
    } catch (_) {}
  }
}
