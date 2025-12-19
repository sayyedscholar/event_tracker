import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/notification_service.dart';
import 'package:home_widget/home_widget.dart';

import '../constants.dart';
import '../utils/font_utils.dart';

import '../utils/widget_renderer.dart';

/// Unified form for creating and editing events
/// Handles both modes with same rich UI and customization options

enum FormMode { create, edit }

class EventFormPage extends StatefulWidget {
  final FormMode mode;
  final Color Function(String) generateColor;
  final VoidCallback onEventSaved;

  // For edit mode only
  final String? eventId;
  final Map<String, dynamic>? eventData;

  // For deep link background
  final String? globalBackgroundImageUrl;

  const EventFormPage({
    super.key,
    required this.mode,
    required this.generateColor,
    required this.onEventSaved,
    this.eventId,
    this.eventData,
    this.globalBackgroundImageUrl,
  }) : assert(
          mode == FormMode.create || (eventId != null && eventData != null),
          'Edit mode requires eventId and eventData',
        );

  @override
  State<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends State<EventFormPage> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _imageUrlController;
  late TextEditingController _fontUrlController;
  late DateTime _selectedDate;
  bool _isLoading = false;

  // Customization options
  Color _selectedColor = Colors.blue;
  String _selectedFontFamily = 'Default';
  String? _customFontUrl;
  String? _backgroundImageUrl;
  double _fontSize = 16.0;
  FontWeight _fontWeight = FontWeight.normal;

  @override
  void initState() {
    super.initState();

    if (widget.mode == FormMode.create) {
      _initializeCreateMode();
    } else {
      _initializeEditMode();
    }
  }

  void _initializeCreateMode() {
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _imageUrlController = TextEditingController();
    _fontUrlController = TextEditingController();
    _selectedDate = DateTime.now();
    _selectedColor = widget.generateColor('Event');

    // Apply deep-link background if available
    if (widget.globalBackgroundImageUrl != null &&
        widget.globalBackgroundImageUrl!.isNotEmpty) {
      _backgroundImageUrl = widget.globalBackgroundImageUrl;
      _imageUrlController.text = widget.globalBackgroundImageUrl!;
    }
  }

  void _initializeEditMode() {
    final data = widget.eventData!;

    _titleController = TextEditingController(text: data['title'] ?? '');
    _descriptionController =
        TextEditingController(text: data['description'] ?? '');
    _imageUrlController = TextEditingController();
    _fontUrlController =
        TextEditingController(text: data['customFontUrl'] ?? '');
    _selectedDate =
        DateTime.parse(data['date'] ?? DateTime.now().toIso8601String());
    _selectedColor = Color(data['backgroundColor'] ?? 0xFF2196F3);

    // Load custom font data
    _customFontUrl = data['customFontUrl'] as String?;
    _selectedFontFamily = data['selectedFontFamily'] as String? ?? 'Default';
    _fontSize = (data['fontSize'] as num?)?.toDouble() ?? 16.0;

    // Load font weight safely
    final fontWeightIndex = data['fontWeight'] as int?;
    if (fontWeightIndex != null && fontWeightIndex < FontWeight.values.length) {
      _fontWeight = FontWeight.values[fontWeightIndex];
    } else {
      _fontWeight = FontWeight.normal;
    }

    // Load background image
    _backgroundImageUrl = data['backgroundImageUrl'] as String?;

    // Apply deep-link background if available
    if (widget.globalBackgroundImageUrl != null &&
        widget.globalBackgroundImageUrl!.isNotEmpty) {
      _backgroundImageUrl = widget.globalBackgroundImageUrl;
      _imageUrlController.text = widget.globalBackgroundImageUrl!;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _imageUrlController.dispose();
    _fontUrlController.dispose();
    super.dispose();
  }

  Future<void> _saveEvent() async {
    if (_titleController.text.isEmpty) return;

    setState(() => _isLoading = true);

    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    try {
      final eventData = {
        'title': _titleController.text,
        'date': _selectedDate.toIso8601String(),
        'description': _descriptionController.text.isEmpty
            ? null
            : _descriptionController.text,
        'backgroundColor': _selectedColor.toARGB32(),
        'selectedFontFamily': _selectedFontFamily,
        'customFontUrl': _customFontUrl,
        'backgroundImageUrl': _backgroundImageUrl,
        'fontSize': _fontSize,
        'fontWeight': _fontWeight.index,
      };

      int notificationId;

      if (widget.mode == FormMode.create) {
        // For create mode, automatically set since/until dates
        final sinceDate = _selectedDate;
        final untilDate = _selectedDate.add(const Duration(days: 1));

        final docRef = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('events')
            .add({
          ...eventData,
          'sinceDate': sinceDate.toIso8601String(),
          'untilDate': untilDate.toIso8601String(),
          'isFromCalendar': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
        notificationId = docRef.id.hashCode;
      } else {
        // For edit mode, update existing event
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('events')
            .doc(widget.eventId)
            .update(eventData);
        notificationId = widget.eventId!.hashCode;
      }

      // Schedule notification
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      DateTime scheduledDate = _selectedDate;

      // Compute next annual occurrence if date is in past
      // (Simple logic: if date is before today, move to this year. If that is also before today, move to next year)
      final targetThisYear =
          DateTime(now.year, _selectedDate.month, _selectedDate.day);

      if (today.isAfter(targetThisYear)) {
        scheduledDate =
            DateTime(now.year + 1, _selectedDate.month, _selectedDate.day);
      } else if (_selectedDate.isBefore(today)) {
        scheduledDate = targetThisYear;
      }

      await NotificationService().scheduleNotification(
        id: notificationId,
        title: 'Event Reminder',
        body: 'Today is ${_titleController.text}!',
        scheduledDate: scheduledDate,
      );

      widget.onEventSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving event: $e')),
        );
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  /// Build preview text style
  TextStyle _buildPreviewTextStyle() {
    Color textColor = _backgroundImageUrl != null ? Colors.white : Colors.black;

    return FontUtils.getPreviewCardStyle(
      _selectedFontFamily,
      fontSize: _fontSize,
      fontWeight: _fontWeight,
      textColor: textColor,
      withShadow: _backgroundImageUrl != null,
    );
  }

  /// Show font picker dialog
  void _showFontPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Font'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Custom Google Font URL:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextField(
                  controller: _fontUrlController,
                  decoration: InputDecoration(
                    hintText: 'Paste Google Font URL here...',
                    helperText: 'e.g. https://fonts.googleapis.com/...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.check),
                      onPressed: () {
                        final url = _fontUrlController.text.trim();
                        if (url.isNotEmpty) {
                          final fontName = _parseFontNameFromUrl(url);
                          if (fontName != null) {
                            setState(() {
                              _customFontUrl = url;
                              _selectedFontFamily = fontName;
                            });
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Custom font "$fontName" applied')),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Invalid Google Font URL')),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () =>
                      _launchURL(AppConstants.googleFontsDirectoryUrl),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Browse Google Fonts Directory'),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                  ),
                ),
                const Divider(height: 24),
                const Text('Quick Access:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...AppConstants.googleFonts.map((font) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      elevation: 2,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _customFontUrl = font['url'];
                            _selectedFontFamily = font['name']!;
                          });
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Font "${font['name']}" selected')),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                font['name']!,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Preview: The quick brown fox',
                                style: FontUtils.getPreviewStyle(font['name']!),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _showFontBrowser();
                  },
                  icon: const Icon(Icons.search),
                  label: const Text('Browse App Fonts'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String? _parseFontNameFromUrl(String url) {
    // Example: https://fonts.googleapis.com/css2?family=Raleway&display=swap
    try {
      final uri = Uri.parse(url);
      final family = uri.queryParameters['family'];
      if (family != null) {
        // Handle cases like "family=Open+Sans:ital,wght@0,300..."
        // We just want "Open Sans"
        String name = family.split(':')[0];
        return name.replaceAll('+', ' ');
      }
    } catch (e) {
      if (kDebugMode) print('Error parsing font URL: $e');
    }
    return null;
  }

  Future<void> _launchURL(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (!await launchUrl(url)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch $urlString')),
        );
      }
    }
  }

  /// Show font browser with search
  void _showFontBrowser() {
    String searchQuery = '';
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final filteredFonts =
              FontUtils.searchFonts(AppConstants.allGoogleFonts, searchQuery);
          return AlertDialog(
            title: const Text('Browse All Google Fonts'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Search fonts...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                    onChanged: (value) {
                      setDialogState(() {
                        searchQuery = value;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Found ${filteredFonts.length} fonts',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filteredFonts.length,
                      itemBuilder: (context, index) {
                        final font = filteredFonts[index];
                        final isQuickAccess = AppConstants.googleFonts
                            .any((f) => f['name'] == font['name']);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            elevation: 1,
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _customFontUrl = font['url'];
                                  _selectedFontFamily = font['name']!;
                                });
                                Navigator.pop(dialogContext);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('Font "${font['name']}" selected'),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            font['name']!,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (isQuickAccess)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.blue[100],
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              'Favorite',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.blue[700],
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Preview: The quick brown fox',
                                      style: FontUtils.getPreviewStyle(
                                          font['name']!),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Show background picker dialog
  void _showBackgroundPicker() {
    String? customUrl = _backgroundImageUrl;
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Choose Background'),
          contentPadding: const EdgeInsets.all(16),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Sample Backgrounds:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int index = 0;
                          index < AppConstants.sampleBackgrounds.length;
                          index++)
                        _buildBackgroundThumbnail(
                            AppConstants.sampleBackgrounds[index]),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Divider(),
                  const SizedBox(height: 12),
                  const Text('Custom Background URL:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _imageUrlController,
                    decoration: InputDecoration(
                      hintText: 'Enter image URL',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      prefixIcon: const Icon(Icons.link),
                      suffixIcon: _imageUrlController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _imageUrlController.clear();
                                setDialogState(() {
                                  customUrl = null;
                                });
                              },
                            )
                          : null,
                    ),
                    onChanged: (value) {
                      setDialogState(() {
                        customUrl = value.isEmpty ? null : value;
                      });
                    },
                  ),
                  if (customUrl != null && customUrl!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _backgroundImageUrl = customUrl;
                        });
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('Custom background image applied!')),
                        );
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Apply Custom Background'),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 100,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Image.network(
                        customUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.grey[300],
                            child: const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.broken_image, size: 32),
                                  SizedBox(height: 8),
                                  Text('Failed to load image',
                                      style: TextStyle(fontSize: 12)),
                                ],
                              ),
                            ),
                          );
                        },
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            color: Colors.grey[300],
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (_backgroundImageUrl != null)
              TextButton(
                onPressed: () {
                  setState(() {
                    _backgroundImageUrl = null;
                    _imageUrlController.clear();
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Background removed')),
                  );
                },
                child:
                    const Text('Remove', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  /// Build background thumbnail widget
  Widget _buildBackgroundThumbnail(String url) {
    final isSelected = _backgroundImageUrl == url;
    return SizedBox(
      width: 100,
      height: 100,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _backgroundImageUrl = url;
          });
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Background image applied!')),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? Colors.blue : Colors.grey,
              width: isSelected ? 3 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.broken_image, size: 20),
                    );
                  },
                ),
                if (isSelected)
                  Container(
                    color: const Color(0x66000000),
                    child: const Center(
                      child: Icon(Icons.check_circle,
                          color: Colors.white, size: 32),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCreateMode = widget.mode == FormMode.create;
    final title = isCreateMode ? 'Create Event' : 'Edit Event';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check),
              onPressed: _saveEvent,
              tooltip: 'Save',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Preview Card
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 120),
              decoration: BoxDecoration(
                color: _selectedColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                children: [
                  if (_backgroundImageUrl != null &&
                      _backgroundImageUrl!.isNotEmpty)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          _backgroundImageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: _selectedColor,
                              child: const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.broken_image,
                                        color: Colors.grey, size: 32),
                                    SizedBox(height: 8),
                                    Text('Failed to load image',
                                        style: TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  if (_backgroundImageUrl != null &&
                      _backgroundImageUrl!.isNotEmpty)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: const Color(0x66000000),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Preview',
                          style: TextStyle(
                            fontSize: 12,
                            color: _backgroundImageUrl != null
                                ? Colors.white70
                                : Colors.grey[600],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _titleController.text.isEmpty
                              ? 'Event Title'
                              : _titleController.text,
                          style: _buildPreviewTextStyle(),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('dd-MM-yyyy').format(_selectedDate),
                          style: TextStyle(
                            fontSize: 12,
                            color: _backgroundImageUrl != null
                                ? Colors.white70
                                : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Event Details Section
            const Text('Event Details',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),

            // Title Input
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Event Title',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() {}),
            ),
            const SizedBox(height: 16),

            // Description Input
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 16),

            // Date Picker
            ListTile(
              title: const Text('Event Date'),
              subtitle: Text(DateFormat('dd-MM-yyyy').format(_selectedDate)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                );
                if (date != null) {
                  setState(() => _selectedDate = date);
                }
              },
            ),

            const Divider(height: 32),

            // Customization Section
            const Text('Customization',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),

            // Font and Color Button Row
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showFontPicker,
                    icon: const Icon(Icons.text_format),
                    label: Text(_selectedFontFamily == 'Default'
                        ? 'Font'
                        : _selectedFontFamily),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _showColorPicker(),
                    icon: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: _selectedColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    label: const Text('Color'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Font Size and Background Button Row
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showFontSizeSelector,
                    icon: const Icon(Icons.text_fields),
                    label: Text('Size: ${_fontSize.toStringAsFixed(0)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showBackgroundPicker,
                    icon: const Icon(Icons.image),
                    label: Text(_backgroundImageUrl != null
                        ? 'Change Background'
                        : 'Add Background Image'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (widget.mode == FormMode.edit) ...[
              const Divider(),
              const SizedBox(height: 16),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 250),
                  child: OutlinedButton.icon(
                    onPressed: () => _pinCurrentEventToWidget(requestPin: true),
                    icon: const Icon(Icons.push_pin),
                    label: const Text('Pin to Home Screen'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 16),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _pinCurrentEventToWidget(
      {bool forceUpdate = false, bool requestPin = false}) async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) return;
      final eventId = widget.eventId!;
      const prefsKeyList = 'pinned_event_ids';
      final existingCsv = await HomeWidget.getWidgetData<String>(prefsKeyList,
              defaultValue: '') ??
          '';
      final existing = existingCsv.isEmpty
          ? <String>{}
          : existingCsv.split(',').where((e) => e.isNotEmpty).toSet();

      if (!forceUpdate && existing.contains(eventId) && !requestPin) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Already pinned to home')),
          );
        }
        return;
      }

      if (requestPin) {
        await HomeWidget.saveWidgetData<String>(
            'last_requested_event_id', eventId);
        await HomeWidget.requestPinWidget(androidName: 'EventWidgetProvider');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Requesting to pin...')),
          );
        }
      }

      existing.add(eventId);
      await HomeWidget.saveWidgetData<String>(prefsKeyList, existing.join(','));

      final eventData = {
        'title': _titleController.text.isNotEmpty
            ? _titleController.text
            : 'Untitled',
        'date': _selectedDate.toIso8601String(),
        'backgroundColor': _selectedColor.value,
        'backgroundImageUrl': _backgroundImageUrl,
        'selectedFontFamily': _selectedFontFamily,
        'fontSize': _fontSize,
        'fontWeight': _fontWeight.index,
        'isCombined': widget.eventData?['isCombined'] ?? false,
      };

      await WidgetRenderer.renderAndSaveWidget(
        context,
        eventData,
        eventId: eventId,
        globalBackgroundImageUrl: widget.globalBackgroundImageUrl,
        clearCache: forceUpdate,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error pinning: $e')));
      }
    }
  }

  /// Show color picker dialog
  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Color'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AppConstants.colorOptions.map((color) {
              final isSelected = _selectedColor.toARGB32() == color.toARGB32();
              return GestureDetector(
                onTap: () {
                  setState(() => _selectedColor = color);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Color changed!')),
                  );
                },
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: color,
                    border: Border.all(
                      color: isSelected ? Colors.black : Colors.grey,
                      width: isSelected ? 3 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, color: Colors.white)
                      : null,
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Show font size selector
  void _showFontSizeSelector() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Font Size'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Slider(
              value: _fontSize,
              min: 12.0,
              max: 32.0,
              divisions: 20,
              label: _fontSize.toStringAsFixed(0),
              onChanged: (value) {
                setState(() {
                  _fontSize = value;
                });
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Preview Text Size',
              style: TextStyle(fontSize: _fontSize),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}
