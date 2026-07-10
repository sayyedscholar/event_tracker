import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:http/http.dart' as http;

/// Service for caching images locally to support offline viewing
/// and faster loading on subsequent app opens
class ImageCacheService {
  static final ImageCacheService _instance = ImageCacheService._internal();
  factory ImageCacheService() => _instance;
  ImageCacheService._internal();

  static const String _cacheDirName = 'event_images';
  static const String _metadataFile = 'image_metadata.json';
  
  Directory? _cacheDir;
  Map<String, dynamic> _metadata = {};

  /// Initialize the cache service
  Future<void> init() async {
    final appDir = await getApplicationDocumentsDirectory();
    _cacheDir = Directory(path.join(appDir.path, _cacheDirName));
    if (!_cacheDir!.existsSync()) {
      _cacheDir!.createSync(recursive: true);
    }
    await _loadMetadata();
  }

  /// Load metadata about cached images
  Future<void> _loadMetadata() async {
    try {
      final metadataFile = File(path.join(_cacheDir!.path, _metadataFile));
      if (metadataFile.existsSync()) {
        final content = await metadataFile.readAsString();
        _metadata = jsonDecode(content);
      }
    } catch (e) {
      _metadata = {};
    }
  }

  /// Save metadata about cached images
  Future<void> _saveMetadata() async {
    try {
      final metadataFile = File(path.join(_cacheDir!.path, _metadataFile));
      await metadataFile.writeAsString(jsonEncode(_metadata));
    } catch (e) {
      // Ignore save errors
    }
  }

  /// Write bytes to [finalFile] atomically: write to a temp file first,
  /// then rename over the target. Prevents a half-written or missing file
  /// if the process is killed mid-write (common in background isolates).
  Future<void> _atomicWrite(File finalFile, List<int> bytes) async {
    final tempFile = File('${finalFile.path}.tmp');
    await tempFile.writeAsBytes(bytes, flush: true);
    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await tempFile.rename(finalFile.path);
  }

  /// Copy [source] to [finalFile] atomically via a temp file + rename.
  Future<void> _atomicCopy(File source, File finalFile) async {
    final tempFile = File('${finalFile.path}.tmp');
    await source.copy(tempFile.path);
    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await tempFile.rename(finalFile.path);
  }

  /// Get local cache path for an image URL
  String _getCachePath(String imageUrl, String eventId) {
    final ext = path.extension(Uri.parse(imageUrl).path);
    final extension = ext.isEmpty ? '.jpg' : ext;
    final sanitizedUrl = imageUrl.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return path.join(_cacheDir!.path, '${eventId}_$sanitizedUrl$extension');
  }

  /// Cache an image from URL or local path for offline use
  /// Returns the local file path if successful, null otherwise
  Future<String?> cacheImage(String imageUrl, String eventId, {int? version}) async {
    if (_cacheDir == null) await init();
    
    // Handle base64 encoded images (from Firebase)
    if (imageUrl.startsWith('data:image')) {
      try {
        // Extract format and base64 data
        final regex = RegExp(r'^data:image\/(\w+);base64,');
        final match = regex.firstMatch(imageUrl);
        final format = match?.group(1) ?? 'jpg';
        final base64Data = imageUrl.replaceFirst(regex, '');
        
        final cachePath = path.join(_cacheDir!.path, '${eventId}_base64.$format');
        final cacheFile = File(cachePath);
        
        // Check if already cached
        final cacheKey = '${eventId}_base64';
        final cacheExists = cacheFile.existsSync();
        final cached = _metadata[cacheKey];
        final isRecent = cached != null && 
          (DateTime.now().millisecondsSinceEpoch - (cached['timestamp'] as int)) < 86400000;
        
        if (cacheExists && isRecent) {
          return cacheFile.path;
        }
        
        // Decode and save base64 image (atomic: temp file + rename)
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
        return null;
      }
    }
    
    if (!imageUrl.startsWith('http')) {
      // Local file path (gallery image) - copy to app cache
      final localFile = File(imageUrl);
      if (localFile.existsSync()) {
        final extension = path.extension(imageUrl).isNotEmpty ? path.extension(imageUrl) : '.jpg';
        final cachePath = path.join(_cacheDir!.path, '${eventId}_gallery$extension');
        final cacheFile = File(cachePath);
        try {
          // Check if already cached (file exists and is recent)
          final cacheKey = '${eventId}_$imageUrl';
          final cached = _metadata[cacheKey];
          final cacheExists = cacheFile.existsSync();
          final isRecent = cached != null && 
            (DateTime.now().millisecondsSinceEpoch - (cached['timestamp'] as int)) < 86400000; // 24 hours
          
          if (cacheExists && isRecent) {
            return cacheFile.path;
          }
          
          // Copy to app cache directory so widget can access it (atomic)
          await _atomicCopy(localFile, cacheFile);
          // Save metadata
          _metadata[cacheKey] = {
            'path': cacheFile.path,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'version': version ?? 1,
          };
          await _saveMetadata();
          return cacheFile.path;
        } catch (e) {
          // If copy fails, return original path as fallback
          return imageUrl;
        }
      }
      return imageUrl;
    }

    final cachePath = _getCachePath(imageUrl, eventId);
    final cacheFile = File(cachePath);

    try {
      // Check if we have a valid cached version
      final cacheKey = '${eventId}_$imageUrl';
      final cachedVersion = _metadata[cacheKey]?['version'];
      
      if (cacheFile.existsSync() && cachedVersion == version) {
        // Cache is up to date
        return cachePath;
      }

      // Download and cache the image (atomic write — never leaves a
      // half-written or deleted file if the isolate is killed mid-download)
      final response = await http.get(Uri.parse(imageUrl));
      if (response.statusCode == 200) {
        await _atomicWrite(cacheFile, response.bodyBytes);
        
        // Update metadata
        _metadata[cacheKey] = {
          'path': cachePath,
          'version': version,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };
        await _saveMetadata();
        
        return cachePath;
      }
    } catch (e) {
      // If download fails but we have a cached version, return it
      if (cacheFile.existsSync()) {
        return cachePath;
      }
    }
    
    return null;
  }

  /// Get cached image path if available
  /// Returns the local path if cached, otherwise returns original URL
  Future<String> getImagePath(String imageUrl, String eventId, {int? version}) async {
    if (_cacheDir == null) await init();
    
    if (!imageUrl.startsWith('http')) {
      return imageUrl;
    }

    final cachePath = _getCachePath(imageUrl, eventId);
    final cacheFile = File(cachePath);

    // Check if cached version exists
    final cacheKey = '${eventId}_$imageUrl';
    final cachedVersion = _metadata[cacheKey]?['version'];

    if (cacheFile.existsSync()) {
      // If versions match, return cached path
      if (cachedVersion == version) {
        return cachePath;
      }
      // Version mismatch - need to re-download
      final newPath = await cacheImage(imageUrl, eventId, version: version);
      if (newPath != null) return newPath;
      // If download fails, return old cached version
      return cachePath;
    }

    // Not cached, try to cache now
    final newPath = await cacheImage(imageUrl, eventId, version: version);
    return newPath ?? imageUrl;
  }

  /// Get ImageProvider for an image (handles cached and non-cached images)
  Future<ImageProvider?> getImageProvider(String imageUrl, String eventId, {int? version}) async {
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

  /// Pre-cache images for a list of events
  Future<void> preCacheEvents(List<Map<String, dynamic>> events) async {
    if (_cacheDir == null) await init();

    for (final event in events) {
      final imageUrl = event['backgroundImageUrl'] as String?;
      final eventId = event['id'] as String?;
      final updatedAt = event['updatedAt'];
      
      if (imageUrl != null && eventId != null && imageUrl.startsWith('http')) {
        final version = updatedAt is int 
            ? updatedAt 
            : (updatedAt is DateTime ? updatedAt.millisecondsSinceEpoch : null);
        
        // Don't await - let them download in background
        cacheImage(imageUrl, eventId, version: version);
      }
    }
  }

  /// Delete every cached file/metadata entry belonging to [eventId].
  /// Used when an event's image is edited, so the stale cached bitmap can't
  /// linger and get served instead of the new one.
  Future<void> clearEventCache(String eventId) async {
    if (_cacheDir == null) await init();
    final keysToRemove = <String>[];
    for (final entry in _metadata.entries) {
      if (entry.key.startsWith('${eventId}_')) {
        final filePath = entry.value['path'] as String?;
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

  /// Clear old cached images (optional cleanup)
  Future<void> clearOldCache({int maxAgeDays = 30}) async {
    if (_cacheDir == null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final maxAge = maxAgeDays * 24 * 60 * 60 * 1000;

    final keysToRemove = <String>[];
    
    for (final entry in _metadata.entries) {
      final timestamp = entry.value['timestamp'] as int?;
      if (timestamp != null && (now - timestamp) > maxAge) {
        final filePath = entry.value['path'] as String?;
        if (filePath != null) {
          final file = File(filePath);
          if (file.existsSync()) {
            file.deleteSync();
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
