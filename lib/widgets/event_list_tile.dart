import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../utils/date_utils.dart';
import '../utils/image_cache_service.dart';

/// Calculates the appropriate text color (black or white) based on background color luminance
Color getContrastTextColor(Color backgroundColor) {
  // Calculate relative luminance using WCAG formula
  final double luminance = backgroundColor.computeLuminance();
  // Use white text on dark backgrounds, black text on light backgrounds
  return luminance > 0.5 ? Colors.black : Colors.white;
}

/// Gets appropriate text color for background - handles both solid colors and images
Color getTextColorForBackground(Color backgroundColor, {bool hasImage = false}) {
  if (hasImage) {
    // Always use white text on images (with dark overlay)
    return Colors.white;
  }
  return getContrastTextColor(backgroundColor);
}

class EventListTile extends StatefulWidget {
  final String id;
  final Map<String, dynamic> data;
  final String? bgUrl;
  final DateTime date;
  final Color bgColor;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final TextStyle Function(Map<String, dynamic>, {double defaultFontSize, Color defaultColor}) buildTextStyle;

  const EventListTile({
    super.key,
    required this.id,
    required this.data,
    this.bgUrl,
    required this.date,
    required this.bgColor,
    required this.onEdit,
    required this.onDelete,
    required this.buildTextStyle,
  });

  @override
  State<EventListTile> createState() => _EventListTileState();
}

class _EventListTileState extends State<EventListTile> {
  ImageProvider? _imageProvider;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(EventListTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bgUrl != widget.bgUrl) {
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    if (widget.bgUrl == null) {
      setState(() {
        _imageProvider = null;
        _isLoading = false;
      });
      return;
    }

    try {
      // Calculate version from updatedAt timestamp
      final dynamic updatedAt = widget.data['updatedAt'];
      final dynamic createdAt = widget.data['createdAt'];
      final int? version = (updatedAt is Timestamp)
          ? updatedAt.millisecondsSinceEpoch
          : (updatedAt == null
              ? (createdAt is Timestamp ? createdAt.millisecondsSinceEpoch : null)
              : null);

      final provider = await ImageCacheService().getImageProvider(
        widget.bgUrl!,
        widget.id,
        version: version,
      );

      if (mounted) {
        setState(() {
          _imageProvider = provider;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _imageProvider = null;
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = _imageProvider != null;
    
    // Determine text colors based on background
    final textColor = getTextColorForBackground(widget.bgColor, hasImage: hasImage);
    final secondaryTextColor = hasImage ? Colors.white70 : (textColor == Colors.black ? Colors.black54 : Colors.white70);
    final accentColor = hasImage ? Colors.greenAccent : (textColor == Colors.black ? Colors.green.shade700 : Colors.greenAccent);
    final secondaryAccentColor = hasImage ? Colors.blueAccent : (textColor == Colors.black ? Colors.blue.shade700 : Colors.blueAccent);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: widget.bgColor,
          image: hasImage
              ? DecorationImage(
                  image: _imageProvider!,
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(
                    Colors.black.withOpacity(0.3),
                    BlendMode.darken,
                  ),
                )
              : null,
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          title: Text(
            widget.data['title'] ?? '',
            style: widget.buildTextStyle(
              widget.data,
              defaultFontSize: 18,
              defaultColor: textColor,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('dd-MM-yyyy').format(widget.date),
                style: TextStyle(color: secondaryTextColor, fontSize: 12),
              ),
              if (widget.data['isCombined'] == true) ...[
                const SizedBox(height: 4),
                Text(
                  'Since: ${DateUtilsHelper.calculateBirthInfo(widget.date)['since']}',
                  style: TextStyle(color: accentColor, fontSize: 13),
                ),
                Text(
                  'Until: ${DateUtilsHelper.calculateBirthInfo(widget.date)['until']}',
                  style: TextStyle(color: secondaryAccentColor, fontSize: 13),
                ),
              ] else ...[
                Text(
                  DateUtilsHelper.formatTimeDiff(widget.date),
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
          trailing: PopupMenuButton(
            icon: Icon(Icons.more_vert, color: textColor),
            itemBuilder: (c) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              const PopupMenuItem(value: 'del', child: Text('Delete')),
            ],
            onSelected: (v) {
              if (v == 'edit') {
                widget.onEdit();
              } else if (v == 'del') {
                widget.onDelete();
              }
            },
          ),
          onTap: widget.onEdit,
        ),
      ),
    );
  }
}
