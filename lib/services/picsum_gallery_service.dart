import 'dart:convert';
import 'package:http/http.dart' as http;

/// Service for fetching image gallery from Picsum API
class PicsumGalleryService {
  static const String _baseUrl = 'https://picsum.photos/v2';
  
  /// Fetch list of images from Picsum API
  /// [page] - page number (starts at 1)
  /// [limit] - number of images per page (max 100)
  static Future<List<PicsumImage>> fetchImages({int page = 1, int limit = 100}) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/list?page=$page&limit=$limit'),
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => PicsumImage.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load images: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching images: $e');
    }
  }
  
  /// Get image URL with specific dimensions
  static String getImageUrl(String id, {int width = 400, int height = 600}) {
    return 'https://picsum.photos/id/$id/$width/$height';
  }
}

/// Model for Picsum image data
class PicsumImage {
  final String id;
  final String author;
  final int width;
  final int height;
  final String url;
  final String downloadUrl;
  
  PicsumImage({
    required this.id,
    required this.author,
    required this.width,
    required this.height,
    required this.url,
    required this.downloadUrl,
  });
  
  factory PicsumImage.fromJson(Map<String, dynamic> json) {
    return PicsumImage(
      id: json['id'] as String,
      author: json['author'] as String,
      width: json['width'] as int,
      height: json['height'] as int,
      url: json['url'] as String,
      downloadUrl: json['download_url'] as String,
    );
  }
  
  /// Get thumbnail URL with specific dimensions
  String getThumbnailUrl({int width = 400, int height = 600}) {
    return 'https://picsum.photos/id/$id/$width/$height';
  }
}
