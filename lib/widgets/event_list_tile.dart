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
      if (mounted) {
        setState(() {
          _imageProvider = null;
        });
      }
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
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _imageProvider = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = _imageProvider != null;
    
    // Determine text colors based on background
    final baseTextStyle = widget.buildTextStyle(
      widget.data,
      defaultFontSize: 18,
      defaultColor: getTextColorForBackground(widget.bgColor, hasImage: hasImage),
    );
    final textColor = baseTextStyle.color ?? Colors.white;
    final secondaryTextColor = textColor.withOpacity(0.7);
    final accentColor = textColor.withOpacity(0.9);
    final secondaryAccentColor = textColor.withOpacity(0.8);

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
                )
              : null,
        ),
        child: Stack(
          children: [
            if (hasImage)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.1),
                      Colors.black.withOpacity(0.5),
                    ],
                  ),
                ),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              title: Text(
                widget.data['title'] ?? '',
                style: baseTextStyle,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('dd-MM-yyyy').format(widget.date),
                    style: baseTextStyle.copyWith(fontSize: 12, color: secondaryTextColor, fontWeight: FontWeight.normal),
                  ),
                  if (widget.data['isCombined'] == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Since: ${DateUtilsHelper.calculateBirthInfo(widget.date)['since']}',
                      style: baseTextStyle.copyWith(fontSize: 13, color: accentColor, fontWeight: FontWeight.normal),
                    ),
                    Text(
                      'Until: ${DateUtilsHelper.calculateBirthInfo(widget.date)['until']}',
                      style: baseTextStyle.copyWith(fontSize: 13, color: secondaryAccentColor, fontWeight: FontWeight.normal),
                    ),
                  ] else ...[
                    Text(
                      DateUtilsHelper.formatTimeDiff(widget.date),
                      style: baseTextStyle.copyWith(
                        fontSize: 14,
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
          ],
        ),
      ),
    );
  }
}
