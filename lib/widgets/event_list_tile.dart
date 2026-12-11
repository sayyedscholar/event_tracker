import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../utils/date_utils.dart';
import '../utils/image_cache_service.dart';

/// Calculates the appropriate text color (black or white) based on background color luminance
Color getContrastTextColor(Color backgroundColor) {
  final double luminance = backgroundColor.computeLuminance();
  return luminance > 0.5 ? Colors.black : Colors.white;
}

/// Gets appropriate text color for background - handles both solid colors and images
Color getTextColorForBackground(Color backgroundColor, {bool hasImage = false}) {
  if (hasImage) {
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
  final VoidCallback? onToggleFavorite;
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
    this.onToggleFavorite,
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
    final isFavorite = widget.data['isFavorite'] == true;

    final baseTextStyle = widget.buildTextStyle(
      widget.data,
      defaultFontSize: 18,
      defaultColor: getTextColorForBackground(widget.bgColor, hasImage: hasImage),
    );
    final textColor = baseTextStyle.color ?? Colors.white;
    final secondaryTextColor = textColor.withOpacity(0.75);
    final mutedTextColor = textColor.withOpacity(0.65);

    final description = (widget.data['description'] as String?)?.trim() ?? '';
    final location = (widget.data['location'] as String?)?.trim() ?? '';
    final tags = ((widget.data['tags'] as List?) ?? const [])
        .map((tag) => tag.toString())
        .where((tag) => tag.isNotEmpty)
        .toList();
    final recurrence = RecurrenceType.fromName(widget.data['recurrence']);
    final calendarType = CalendarType.fromName(widget.data['calendarType']);
    final hijri = DateUtilsHelper.hijriParts(widget.date);

    final nextOccurrence = DateUtilsHelper.nextOccurrence(
      eventDate: widget.date,
      recurrence: recurrence,
      calendarType: calendarType,
      hijriMonth: (widget.data['hijriMonth'] as num?)?.toInt(),
      hijriDay: (widget.data['hijriDay'] as num?)?.toInt(),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 120),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: widget.onEdit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(widget.data['title'] ?? '', style: baseTextStyle),
                            const SizedBox(height: 4),
                            Text(
                              '${DateFormat('dd-MM-yyyy').format(widget.date)}  ·  ${hijri.day} ${hijri.monthName} ${hijri.year} AH',
                              style: baseTextStyle.copyWith(
                                fontSize: 12,
                                color: secondaryTextColor,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                            if (description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: baseTextStyle.copyWith(
                                  fontSize: 13,
                                  color: secondaryTextColor,
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                            ],
                            if (tags.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                tags.map((tag) => '#$tag').join('  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: baseTextStyle.copyWith(
                                  fontSize: 12,
                                  color: mutedTextColor,
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                            ],
                            if (location.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.place_outlined, size: 13, color: mutedTextColor),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      location,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: baseTextStyle.copyWith(
                                        fontSize: 12,
                                        color: mutedTextColor,
                                        fontWeight: FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              _scheduleSummary(recurrence, nextOccurrence),
                              style: baseTextStyle.copyWith(
                                fontSize: 13,
                                color: textColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onToggleFavorite != null)
                        IconButton(
                          tooltip: isFavorite ? 'Remove favorite' : 'Favorite',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            isFavorite ? Icons.star : Icons.star_border,
                            color: isFavorite ? Colors.amber : textColor,
                          ),
                          onPressed: widget.onToggleFavorite,
                        ),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, color: textColor),
                        itemBuilder: (c) => [
                          const PopupMenuItem(value: 'edit', child: Text('Edit')),
                          const PopupMenuItem(value: 'del', child: Text('Delete')),
                        ],
                        onSelected: (value) {
                          if (value == 'edit') {
                            widget.onEdit();
                          } else if (value == 'del') {
                            widget.onDelete();
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _scheduleSummary(RecurrenceType recurrence, DateTime? next) {
    if (widget.data['isCombined'] == true && recurrence == RecurrenceType.yearly) {
      final info = DateUtilsHelper.calculateBirthInfo(widget.date);
      return 'Since ${info['since']}  ·  In ${info['until']}';
    }
    if (recurrence == RecurrenceType.none) {
      return DateUtilsHelper.formatTimeDiff(widget.date);
    }
    final nextText = next == null ? 'No upcoming date' : 'Next ${DateFormat('dd MMM yyyy').format(next)}';
    return '${recurrence.label}  ·  $nextText';
  }
}
