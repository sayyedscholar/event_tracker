import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:http/http.dart' as http;

/// Service for caching images locally so the app and the home-screen widget
/// can always show them, even when the device is offline.
///
/// Design notes (important for the "cached images disappear" bug):
///  * A cache file that already exists is treated as valid. We never delete a
///    good file before a replacement has been fully written. Old code did
///    "delete target -> download -> rename", so any failure (offline, timeout,
///    killed isolate) left the event with NO image at all.
///  * Writes go to a uniquely named temp file and are then renamed into place.
///    The old fixed `'<file>.tmp'` name meant two concurrent downloads of the
///    same image (app + background isolate) clobbered each other's temp file,
///    which also deleted the real image.
///  * Writes to the same path are serialised through an in-process lock.
///  * Metadata is a best-effort side-car only; the existence of the file is
///    the source of truth, so a corrupted/lost metadata file can never make a
///    cached image "disappear".
class ImageCacheService {
  static final ImageCacheService _instance = ImageCacheService._internal();
  factory ImageCacheService() => _instance;
  ImageCacheService._internal();

  static const String _cacheDirName = 'event_images';
  static const String _metadataFile = 'image_metadata.json';

  /// How long a remote image may be reused without re-validating when a
  /// render explicitly asks for a refresh. Normal reads always reuse.
  static const Duration _downloadTimeout = Duration(seconds: 20);

  Directory? _cacheDir;
  Map<String, dynamic> _metadata = {};

  final Map<String, Future<void>> _locks = {};
  int _tempCounter = 0;

  Directory? get cacheDirectory => _cacheDir;

  /// Initialize the cache service
  Future<void> init() async {
    if (_cacheDir != null && _cacheDir!.existsSync()) return;
    final appDir = await getApplicationDocumentsDirectory();
    _cacheDir = Directory(path.join(appDir.path, _cacheDirName));
    if (!_cacheDir!.existsSync()) {
      _cacheDir!.createSync(recursive: true);
    }
    await _loadMetadata();
  }

  /// Serialise work that touches the same file (or the metadata file).
  Future<T> _synchronized<T>(String key, Future<T> Function() action) async {
    final previous = _locks[key] ?? Future<void>.value();
    final completer = Completer<void>();
    final mine = completer.future;
    _locks[key] = mine;
    try {
      // Ignore errors from the previous holder - it is not our problem.
      await previous.catchError((_) {});
      return await action();
    } finally {
      completer.complete();
      if (identical(_locks[key], mine)) {
        _locks.remove(key);
      }
    }
  }

  /// Load metadata about cached images (best effort).
  Future<void> _loadMetadata() async {
    try {
      final metadataFile = File(path.join(_cacheDir!.path, _metadataFile));
      if (metadataFile.existsSync()) {
        final content = await metadataFile.readAsString();
        final decoded = jsonDecode(content);
        _metadata = decoded is Map<String, dynamic> ? decoded : {};
      }
    } catch (e) {
      _metadata = {};
    }
  }

  /// Save metadata about cached images (best effort, atomic).
  Future<void> _saveMetadata() async {
    await _synchronized('__metadata__', () async {
      try {
        final metadataFile = File(path.join(_cacheDir!.path, _metadataFile));
        final tempFile = File('${metadataFile.path}.${_tempCounter++}.tmp');
        await tempFile.writeAsString(jsonEncode(_metadata), flush: true);
        await _replaceAtomically(tempFile, metadataFile);
      } catch (e) {
        // Metadata is optional - never fail a cache operation because of it.
      }
    });
  }

  /// Replace [target] with [source]. On Android/Linux/iOS `rename` is atomic
  /// and replaces the destination in one step. On Windows the destination
  /// must be removed first, so keep that window as short as possible.
  Future<void> _replaceAtomically(File source, File target) async {
    try {
      await source.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) {
        await target.delete();
      }
      await source.rename(target.path);
    }
  }

  /// Write bytes to [finalFile] without ever leaving the target missing or
  /// half written if the process dies mid-write.
  Future<void> _atomicWrite(File finalFile, List<int> bytes) {
    return _synchronized(finalFile.path, () async {
      final tempFile = File(
        '${finalFile.path}.${_tempCounter++}_${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      try {
        await tempFile.writeAsBytes(bytes, flush: true);
        await _replaceAtomically(tempFile, finalFile);
      } catch (e) {
        if (await tempFile.exists()) {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
        rethrow;
      }
    });
  }

  /// Copy [source] to [finalFile] without ever leaving the target missing.
  Future<void> _atomicCopy(File source, File finalFile) {
    return _synchronized(finalFile.path, () async {
      final tempFile = File(
        '${finalFile.path}.${_tempCounter++}_${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      try {
        await source.copy(tempFile.path);
        await _replaceAtomically(tempFile, finalFile);
      } catch (e) {
        if (await tempFile.exists()) {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
        rethrow;
      }
    });
  }

  /// Deterministic 32-bit FNV-1a hash. Used instead of embedding the whole
  /// (sometimes extremely long) URL in the file name - URLs with long query
  /// strings used to produce file names over the 255 byte filesystem limit,
  /// which made caching fail and the image never appear at all.
  static String _stableHash(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Get local cache path for an image URL
  String _getCachePath(String imageUrl, String eventId) {
    final ext = path.extension(Uri.parse(imageUrl).path);
    final extension = ext.isEmpty ? '.jpg' : ext;
    final safeId = eventId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return path.join(_cacheDir!.path, '${safeId}_${_stableHash(imageUrl)}$extension');
  }

  /// Cache an image from URL, base64 data URI or local path for offline use.
  /// Returns the local file path if successful, null otherwise.
  ///
  /// [forceRefresh] re-downloads/decodes even when a cached copy exists, but
  /// the old copy is kept if the refresh fails.
  Future<String?> cacheImage(
    String imageUrl,
    String eventId, {
    int? version,
    bool forceRefresh = false,
  }) async {
    if (_cacheDir == null) await init();

    // Handle base64 encoded images (from Firebase)
    if (imageUrl.startsWith('data:image')) {
      final safeId = eventId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final regex = RegExp(r'^data:image\/(\w+);base64,');
      final match = regex.firstMatch(imageUrl);
      final format = match?.group(1) ?? 'jpg';
      final cachePath = path.join(_cacheDir!.path, '${safeId}_base64.$format');
      final cacheFile = File(cachePath);
      final cacheKey = '${safeId}_base64';
      final cachedVersion = _metadata[cacheKey]?['version'];

      if (cacheFile.existsSync() &&
          !forceRefresh &&
          (cachedVersion == null || cachedVersion == version)) {
        return cacheFile.path;
      }

      try {
        final base64Data = imageUrl.replaceFirst(regex, '');
        final bytes = base64Decode(base64Data);
        await _atomicWrite(cacheFile, bytes);
        _metadata[cacheKey] = {
          'path': cacheFile.path,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'version': version ?? 1,
        };
        await _saveMetadata();
        return cacheFile.path;
      } catch (e) {
        // Decoding failed - keep using the previous copy if there is one.
        if (cacheFile.existsSync()) return cacheFile.path;
        return null;
      }
    }

    if (!imageUrl.startsWith('http')) {
      // Local file path (gallery image) - copy into the app's documents dir so
      // the widget can read it even after Android clears the picker cache.
      final safeId = eventId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final extension =
          path.extension(imageUrl).isNotEmpty ? path.extension(imageUrl) : '.jpg';
      final cachePath = path.join(_cacheDir!.path, '${safeId}_gallery$extension');
      final cacheFile = File(cachePath);
      final cacheKey = '${safeId}_gallery';

      // IMPORTANT: the cached copy is the source of truth. The original
      // image_picker file lives in the app cache directory, which Android can
      // delete at any time. Previous code returned the dead original path
      // once the cache entry was older than 24h, which is exactly how gallery
      // images "disappeared" from the widget.
      if (cacheFile.existsSync() && !forceRefresh) {
        return cacheFile.path;
      }

      final localFile = File(imageUrl);
      if (!localFile.existsSync()) {
        // Original is gone (picker cache cleared). Use what we already have.
        return cacheFile.existsSync() ? cacheFile.path : null;
      }

      try {
        await _atomicCopy(localFile, cacheFile);
        _metadata[cacheKey] = {
          'path': cacheFile.path,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'version': version ?? 1,
        };
        await _saveMetadata();
        return cacheFile.path;
      } catch (e) {
        // If copy fails, keep the previous copy, otherwise fall back to the
        // original path so the app can still display it.
        return cacheFile.existsSync() ? cacheFile.path : imageUrl;
      }
    }

    final cachePath = _getCachePath(imageUrl, eventId);
    final cacheFile = File(cachePath);
    final cacheKey = '${eventId}_$imageUrl';

    // A file on disk is always better than nothing - reuse it unless a caller
    // explicitly asks for a fresh copy.
    if (cacheFile.existsSync() && !forceRefresh) {
      return cachePath;
    }

    try {
      final response = await http
          .get(Uri.parse(imageUrl))
          .timeout(_downloadTimeout);
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await _atomicWrite(cacheFile, response.bodyBytes);
        _metadata[cacheKey] = {
          'path': cachePath,
          'version': version,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };
        await _saveMetadata();
        return cachePath;
      }
    } catch (e) {
      // Network error / timeout - keep the previous copy if we have one.
    }

    return cacheFile.existsSync() ? cachePath : null;
  }

  /// Get cached image path if available, otherwise try to cache now.
  Future<String> getImagePath(
    String imageUrl,
    String eventId, {
    int? version,
    bool forceRefresh = false,
  }) async {
    if (_cacheDir == null) await init();

    if (!imageUrl.startsWith('http')) {
      return imageUrl;
    }

    final cachePath = _getCachePath(imageUrl, eventId);
    if (File(cachePath).existsSync()) {
      return cachePath;
    }

    final newPath = await cacheImage(
      imageUrl,
      eventId,
      version: version,
      forceRefresh: forceRefresh,
    );
    return newPath ?? imageUrl;
  }

  /// Get ImageProvider for an image (handles cached and non-cached images)
  Future<ImageProvider?> getImageProvider(
    String imageUrl,
    String eventId, {
    int? version,
  }) async {
    if (_cacheDir == null) await init();

    // Handle base64 images
    if (imageUrl.startsWith('data:')) {
      try {
        final bytes = base64Decode(imageUrl.split(',').last);
        return MemoryImage(Uint8List.fromList(bytes));
      } catch (e) {
        return null;
      }
    }

    // Handle local file paths
    if (!imageUrl.startsWith('http')) {
      final file = File(imageUrl);
      if (file.existsSync()) {
        return FileImage(file);
      }
      return null;
    }

    // Handle HTTP URLs - try to get cached version
    final path = await getImagePath(imageUrl, eventId, version: version);
    if (path != imageUrl) {
      // We have a cached version
      return FileImage(File(path));
    }

    // Fall back to network image
    return NetworkImage(imageUrl);
  }

  /// Pre-cache images for a list of events (fire and forget; per-file locks
  /// make concurrent downloads safe).
  Future<void> preCacheEvents(List<Map<String, dynamic>> events) async {
    if (_cacheDir == null) await init();

    for (final event in events) {
      final imageUrl = event['backgroundImageUrl'] as String?;
      final eventId = event['id'] as String?;
      final updatedAt = event['updatedAt'];

      if (imageUrl != null &&
          eventId != null &&
          (imageUrl.startsWith('http') || imageUrl.startsWith('data:image'))) {
        final version = updatedAt is int
            ? updatedAt
            : (updatedAt is DateTime ? updatedAt.millisecondsSinceEpoch : null);

        // Don't await - let them download in background.
        unawaited(cacheImage(imageUrl, eventId, version: version));
      }
    }
  }

  /// Delete every cached file/metadata entry belonging to [eventId].
  /// Used when an event's image is removed or replaced, so a stale cached
  /// bitmap can't linger and get served instead of the new one.
  Future<void> clearEventCache(String eventId) async {
    if (_cacheDir == null) await init();

    final safeId = eventId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final prefix = '${safeId}_';

    // Remove metadata entries (also catch older keys that embedded the URL).
    final keysToRemove = _metadata.keys
        .where((key) => key.startsWith(prefix))
        .toList(growable: false);
    for (final key in keysToRemove) {
      _metadata.remove(key);
    }

    // Remove every file that belongs to this event, including orphans that
    // never made it into the metadata file.
    try {
      for (final entity in _cacheDir!.listSync()) {
        if (entity is File &&
            path.basename(entity.path).startsWith(prefix) &&
            !entity.path.endsWith('.tmp')) {
          await _synchronized(entity.path, () async {
            try {
              if (await entity.exists()) await entity.delete();
            } catch (_) {}
          });
        }
      }
    } catch (_) {}

    if (keysToRemove.isNotEmpty) {
      await _saveMetadata();
    }
  }

  /// Remove cached files that belong to events that no longer exist.
  /// Unlike the old age-based `clearOldCache`, this never deletes images that
  /// are still in use, so a widget can't lose its image just because the
  /// device was offline for a while.
  Future<void> pruneOrphans({required Set<String> activeEventIds}) async {
    if (_cacheDir == null) await init();
    if (activeEventIds.isEmpty) return;

    final safeIds = activeEventIds
        .map((id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_'))
        .toSet();

    try {
      for (final entity in _cacheDir!.listSync()) {
        if (entity is! File) continue;
        final name = path.basename(entity.path);

        // Clean up abandoned temp files older than a day.
        if (name.endsWith('.tmp')) {
          try {
            final age = DateTime.now().difference(entity.statSync().modified);
            if (age.inDays >= 1) await entity.delete();
          } catch (_) {}
          continue;
        }
        if (name == _metadataFile) continue;

        final belongsToActiveEvent =
            safeIds.any((id) => name.startsWith('${id}_'));
        if (!belongsToActiveEvent) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}

    // Drop metadata entries whose file no longer exists.
    final staleKeys = <String>[];
    for (final entry in _metadata.entries) {
      final filePath = entry.value is Map ? entry.value['path'] as String? : null;
      if (filePath == null || !File(filePath).existsSync()) {
        staleKeys.add(entry.key);
      }
    }
    for (final key in staleKeys) {
      _metadata.remove(key);
    }
    if (staleKeys.isNotEmpty) {
      await _saveMetadata();
    }
  }

  /// Clear old cached images. Kept for callers that explicitly want an
  /// age-based cleanup, but the app no longer does this automatically on
  /// startup because it silently deleted images the widget still needed.
  Future<void> clearOldCache({int maxAgeDays = 90}) async {
    if (_cacheDir == null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final maxAge = maxAgeDays * 24 * 60 * 60 * 1000;

    final keysToRemove = <String>[];

    for (final entry in _metadata.entries) {
      final timestamp = entry.value is Map
          ? entry.value['timestamp'] as int?
          : null;
      if (timestamp != null && (now - timestamp) > maxAge) {
        final filePath =
            entry.value is Map ? entry.value['path'] as String? : null;
        if (filePath != null) {
          final file = File(filePath);
          if (file.existsSync()) {
            try {
              file.deleteSync();
            } catch (_) {}
          }
        }
        keysToRemove.add(entry.key);
      }
    }

    for (final key in keysToRemove) {
      _metadata.remove(key);
    }

    if (keysToRemove.isNotEmpty) {
      await _saveMetadata();
    }
  }
}
