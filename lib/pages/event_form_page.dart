import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';

import '../constants.dart';
import '../services/picsum_gallery_service.dart';
import '../utils/date_utils.dart';
import '../utils/font_utils.dart';
import '../utils/notification_service.dart';
import '../utils/widget_renderer.dart';

enum FormMode { create, edit }

class EventFormPage extends StatefulWidget {
  final FormMode mode;
  final Color Function(String) generateColor;
  final void Function(String? lastBackgroundImageUrl) onEventSaved;
  final String? eventId;
  final Map<String, dynamic>? eventData;
  final String? globalBackgroundImageUrl;

  const EventFormPage({
    super.key,
    required this.mode,
    required this.generateColor,
    required this.onEventSaved,
    this.eventId,
    this.eventData,
    this.globalBackgroundImageUrl,
  });

  @override
  State<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends State<EventFormPage> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _imageUrlController;
  late TextEditingController _fontUrlController;
  late TextEditingController _tagsController;
  late TextEditingController _locationController;
  late DateTime _selectedDate;
  bool _isLoading = false;

  Color _selectedColor = Colors.blue;
  Color _selectedFontColor = Colors.white;
  String _selectedFontFamily = 'Default';
  String? _customFontUrl;
  String? _backgroundImageUrl;
  double _fontSize = 22.0;
  final FontWeight _fontWeight = FontWeight.bold;

  RecurrenceType _recurrence = RecurrenceType.yearly;
  CalendarType _calendarType = CalendarType.gregorian;
  bool _remindersEnabled = true;
  Set<int> _reminderOffsets = {0};
  TimeOfDay _reminderTime = const TimeOfDay(hour: 9, minute: 0);

  File? _localImageFile;
  final ImagePicker _picker = ImagePicker();

  List<PicsumImage> _galleryImages = [];
  bool _isLoadingGallery = true;
  String? _galleryError;
  int _galleryPage = 1;
  int _galleryLimit = 20;

  @override
  void initState() {
    super.initState();
    if (widget.mode == FormMode.create) {
      _initializeCreateMode();
    } else {
      _initializeEditMode();
    }
    _loadGalleryImages();
  }

  Future<void> _loadGalleryImages() async {
    setState(() => _isLoadingGallery = true);
    try {
      final images = await PicsumGalleryService.fetchImages(page: _galleryPage, limit: _galleryLimit);
      if (mounted) {
        setState(() {
          _galleryImages = images;
          _isLoadingGallery = false;
          _galleryError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _galleryError = e.toString();
          _isLoadingGallery = false;
        });
      }
    }
  }

  void _nextPage() {
    setState(() {
      _galleryPage++;
    });
    _loadGalleryImages();
  }

  void _prevPage() {
    if (_galleryPage > 1) {
      setState(() {
        _galleryPage--;
      });
      _loadGalleryImages();
    }
  }

  void _setLimit(int limit) {
    setState(() {
      _galleryLimit = limit;
      _galleryPage = 1;
    });
    _loadGalleryImages();
  }

  void _initializeCreateMode() {
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _imageUrlController = TextEditingController();
    _fontUrlController = TextEditingController();
    _tagsController = TextEditingController();
    _locationController = TextEditingController();
    _selectedDate = DateTime.now();
    _selectedColor = widget.generateColor('Event');
    _selectedFontColor = Colors.white;
    if (widget.globalBackgroundImageUrl != null && widget.globalBackgroundImageUrl!.isNotEmpty) {
      _backgroundImageUrl = widget.globalBackgroundImageUrl;
      _imageUrlController.text = widget.globalBackgroundImageUrl!;
    }
  }

  void _initializeEditMode() {
    final data = widget.eventData!;
    _titleController = TextEditingController(text: data['title'] ?? '');
    _descriptionController = TextEditingController(text: data['description'] ?? '');
    _tagsController = TextEditingController(
      text: ((data['tags'] as List?) ?? const []).join(', '),
    );
    _locationController = TextEditingController(text: data['location'] ?? '');
    
    _backgroundImageUrl = data['backgroundImageUrl'] as String?;
    _imageUrlController = TextEditingController(text: (_backgroundImageUrl?.startsWith('http') ?? false) ? _backgroundImageUrl : '');
    
    _customFontUrl = data['customFontUrl'] as String?;
    _fontUrlController = TextEditingController(text: _customFontUrl ?? '');
    
    _selectedDate = DateTime.parse(data['date'] ?? DateTime.now().toIso8601String());
    _selectedColor = Color(data['backgroundColor'] ?? 0xFF2196F3);
    _selectedFontColor = Color(data['fontColor'] ?? 0xFFFFFFFF);
    _selectedFontFamily = data['selectedFontFamily'] as String? ?? 'Default';
    _fontSize = (data['fontSize'] as num?)?.toDouble() ?? 22.0;

    _recurrence = RecurrenceType.fromName(data['recurrence']);
    _calendarType = CalendarType.fromName(data['calendarType']);
    _remindersEnabled = data['reminderEnabled'] as bool? ?? true;
    final storedOffsets = ((data['reminderOffsets'] as List?) ?? const [])
        .whereType<num>()
        .map((e) => e.toInt())
        .toSet();
    _reminderOffsets = storedOffsets.isEmpty ? {0} : storedOffsets;
    _reminderTime = TimeOfDay(
      hour: (data['reminderHour'] as num?)?.toInt() ?? 9,
      minute: (data['reminderMinute'] as num?)?.toInt() ?? 0,
    );

    if (_backgroundImageUrl != null && !_backgroundImageUrl!.startsWith('http') && !_backgroundImageUrl!.startsWith('data:')) {
      final file = File(_backgroundImageUrl!);
      if (file.existsSync()) {
        _localImageFile = file;
      }
    }
  }

  List<String> get _parsedTags => _tagsController.text
      .split(RegExp(r'[,;]'))
      .map((tag) => tag.trim())
      .where((tag) => tag.isNotEmpty)
      .toSet()
      .toList();

  void _handleFontUrlChange(String url) {
    if (url.contains('family=')) {
      try {
        final uri = Uri.parse(url);
        final familyParam = uri.queryParameters['family'];
        if (familyParam != null) {
          String familyName = familyParam.split(':')[0].replaceAll('+', ' ');
          setState(() {
            _selectedFontFamily = familyName;
            _customFontUrl = url;
          });
        }
      } catch (_) {}
    } else if (url.isEmpty) {
      setState(() {
        _selectedFontFamily = 'Default';
        _customFontUrl = null;
      });
    }
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 70,
    );
    if (image != null) {
      setState(() {
        _localImageFile = File(image.path);
        _backgroundImageUrl = image.path;
        _imageUrlController.clear();
      });
    }
  }

  Future<String?> _processImage() async {
    if (_localImageFile == null) {
      if (_backgroundImageUrl?.startsWith('data:') == true || _backgroundImageUrl?.startsWith('http') == true) {
        return _backgroundImageUrl;
      }
      return null;
    }

    try {
      final bytes = await _localImageFile!.readAsBytes();
      return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    } catch (e) {
      debugPrint('Image processing failed: $e');
      return null;
    }
  }

  Future<void> _saveEvent() async {
    if (_titleController.text.isEmpty) return;
    
    setState(() => _isLoading = true);
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final docId = widget.eventId ?? FirebaseFirestore.instance.collection('users').doc(userId).collection('events').doc().id;
      final docRef = FirebaseFirestore.instance.collection('users').doc(userId).collection('events').doc(docId);

      final String? finalImage = await _processImage();
      // One source of truth for the image reference. Previously Firestore and
      // the widget could receive different values (e.g. URL typed over a picked
      // gallery image), so the widget showed a different picture than the app.
      final String? resolvedBackgroundImage = _imageUrlController.text.isNotEmpty
          ? _imageUrlController.text
          : finalImage;
      
      final eventData = {
        'title': _titleController.text,
        'date': _selectedDate.toIso8601String(),
        'description': _descriptionController.text.isEmpty ? null : _descriptionController.text,
        'location': _locationController.text.trim().isEmpty ? null : _locationController.text.trim(),
        'tags': _parsedTags,
        'backgroundColor': _selectedColor.toARGB32(),
        'fontColor': _selectedFontColor.toARGB32(),
        'selectedFontFamily': _selectedFontFamily,
        'customFontUrl': _fontUrlController.text.isNotEmpty ? _fontUrlController.text : _customFontUrl,
        'backgroundImageUrl': resolvedBackgroundImage,
        'fontSize': _fontSize,
        'fontWeight': _fontWeight.index,
        'actualDate': _selectedDate.toIso8601String(),
        'isCombined': true,
        'recurrence': _recurrence.storageName,
        'calendarType': _calendarType.storageName,
        'hijriYear': _calendarType == CalendarType.hijri ? DateUtilsHelper.hijriParts(_selectedDate).year : null,
        'hijriMonth': _calendarType == CalendarType.hijri ? DateUtilsHelper.hijriParts(_selectedDate).month : null,
        'hijriDay': _calendarType == CalendarType.hijri ? DateUtilsHelper.hijriParts(_selectedDate).day : null,
        'reminderEnabled': _remindersEnabled,
        'reminderOffsets': (_reminderOffsets.toList()..sort()),
        'reminderHour': _reminderTime.hour,
        'reminderMinute': _reminderTime.minute,
        'isFavorite': widget.eventData?['isFavorite'] ?? false,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // BUG FIX: "keeps loading forever, but the value did update" when
      // offline. This is documented Firestore behavior, not a fluke: local
      // cache is written synchronously as part of calling set()/update(), so
      // your snapshot listener sees the new value immediately (that's why
      // values update). But the *Future* that set()/update() returns does
      // not resolve until the write is acknowledged by the backend — which
      // never happens while offline. The old code awaited that Future before
      // clearing _isLoading, so the spinner ran forever offline even though
      // the save had already succeeded locally and will sync automatically.
      // Fix: don't block the UI on the network round trip. Fire the write,
      // log/report failures in the background, and proceed immediately —
      // Firestore's offline queue handles the retry/sync on its own.
      final Future<void> writeFuture = widget.mode == FormMode.create
          ? docRef.set({
              ...eventData,
              'isFromCalendar': false,
              'createdAt': FieldValue.serverTimestamp(),
            })
          : docRef.update(eventData);
      writeFuture.catchError((e) {
        debugPrint('Firestore write failed (will retry when online): $e');
      });

      int scheduledCount;
      if (_remindersEnabled) {
        final notificationService = NotificationService();
        // The user just asked for reminders, so this is a natural moment to
        // request the Android 13+ notification permission.
        if (!await notificationService.areNotificationsEnabled()) {
          await notificationService.requestPermissions();
        }
        scheduledCount = await notificationService.scheduleEventReminders(
          eventId: docRef.id,
          title: _titleController.text,
          eventDate: _selectedDate,
          recurrence: _recurrence,
          calendarType: _calendarType,
          hijriMonth: _calendarType == CalendarType.hijri
              ? DateUtilsHelper.hijriParts(_selectedDate).month
              : null,
          hijriDay: _calendarType == CalendarType.hijri
              ? DateUtilsHelper.hijriParts(_selectedDate).day
              : null,
          offsets: _reminderOffsets.toList(),
          hour: _reminderTime.hour,
          minute: _reminderTime.minute,
        );
      } else {
        await NotificationService().cancelEventReminders(docRef.id);
        scheduledCount = 0;
      }

      if (_remindersEnabled && scheduledCount == 0 && mounted) {
        final occurrence = DateUtilsHelper.nextOccurrence(
          eventDate: _selectedDate,
          recurrence: _recurrence,
          calendarType: _calendarType,
        );
        if (occurrence != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Event saved. The selected reminder times already passed for this occurrence.',
              ),
            ),
          );
        }
      }

      // Update widget data so existing widgets show new image/color
      final widgetEventData = {
        'title': _titleController.text,
        'date': _selectedDate.toIso8601String(),
        'backgroundColor': _selectedColor.toARGB32(),
        'fontColor': _selectedFontColor.toARGB32(),
        'backgroundImageUrl': resolvedBackgroundImage,
        'isCombined': true,
        'fontFamily': _selectedFontFamily,
        'fontSize': _fontSize,
        'fontWeight': _fontWeight.index,
        'updatedAt': Timestamp.now(),
      };
      
      await WidgetRenderer.renderAndSaveWidget(
        widgetEventData,
        eventId: docRef.id,
        globalBackgroundImageUrl: resolvedBackgroundImage,
        clearCache: true,
      );

      widget.onEventSaved(resolvedBackgroundImage);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? previewImage;
    final String? imageUrl = _imageUrlController.text.isNotEmpty ? _imageUrlController.text : _backgroundImageUrl;
    
    if (_localImageFile != null) {
      previewImage = FileImage(_localImageFile!);
    } else if (imageUrl != null && imageUrl.isNotEmpty) {
      if (imageUrl.startsWith('http')) {
        previewImage = NetworkImage(imageUrl);
      } else if (imageUrl.startsWith('data:')) {
        previewImage = MemoryImage(base64Decode(imageUrl.split(',').last));
      } else if (File(imageUrl).existsSync()) {
        previewImage = FileImage(File(imageUrl));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode == FormMode.create ? 'New Event' : 'Edit Event'),
        actions: [
          if (_isLoading) 
            const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())
          else 
            IconButton(icon: const Icon(Icons.check), onPressed: _saveEvent),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                color: _selectedColor,
                borderRadius: BorderRadius.circular(24),
                image: previewImage != null
                    ? DecorationImage(
                        image: previewImage,
                        fit: BoxFit.cover,
                        colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.3), BlendMode.darken),
                      )
                    : null,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_titleController.text.isEmpty ? 'Happy Birthday' : _titleController.text, 
                        textAlign: TextAlign.center,
                        style: FontUtils.getPreviewCardStyle(_selectedFontFamily, fontSize: _fontSize, fontWeight: _fontWeight, textColor: _selectedFontColor, withShadow: true)),
                      const SizedBox(height: 8),
                      Text(DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate), style: TextStyle(color: _selectedFontColor.withOpacity(0.7), fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(DateUtilsHelper.formatHijri(_selectedDate), style: TextStyle(color: _selectedFontColor.withOpacity(0.6), fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Event Title', border: OutlineInputBorder()), onChanged: (_) => setState(() {})),
            const SizedBox(height: 16),
            TextField(
              controller: _descriptionController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Gift ideas, plans, anything to remember',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Event Date'),
              subtitle: Text(
                '${DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate)}\nHijri: ${DateUtilsHelper.formatHijri(_selectedDate)}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final date = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(1900), lastDate: DateTime(2100));
                if (date != null) setState(() => _selectedDate = date);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<RecurrenceType>(
              initialValue: _recurrence,
              decoration: const InputDecoration(
                labelText: 'Repeats',
                border: OutlineInputBorder(),
              ),
              items: RecurrenceType.values
                  .map((type) => DropdownMenuItem(value: type, child: Text(type.label)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _recurrence = value);
              },
            ),
            if (_recurrence == RecurrenceType.yearly) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<CalendarType>(
                initialValue: _calendarType,
                decoration: const InputDecoration(
                  labelText: 'Anniversary follows',
                  border: OutlineInputBorder(),
                  helperText: 'Hijri dates move about 11 days earlier each Gregorian year.',
                ),
                items: CalendarType.values
                    .map((type) => DropdownMenuItem(value: type, child: Text(type.label)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _calendarType = value);
                },
              ),
            ],
            const Divider(height: 32),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reminders'),
              subtitle: Text(
                _remindersEnabled
                    ? 'At ${_reminderTime.format(context)} on the selected days'
                    : 'Off',
              ),
              value: _remindersEnabled,
              onChanged: (value) => setState(() => _remindersEnabled = value),
            ),
            if (_remindersEnabled) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final entry in const {
                    30: '1 month before',
                    14: '2 weeks before',
                    7: '1 week before',
                    3: '3 days before',
                    1: '1 day before',
                    0: 'On the day',
                  }.entries)
                    FilterChip(
                      label: Text(entry.value),
                      selected: _reminderOffsets.contains(entry.key),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _reminderOffsets.add(entry.key);
                          } else {
                            _reminderOffsets.remove(entry.key);
                          }
                        });
                      },
                    ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reminder time'),
                trailing: Text(
                  _reminderTime.format(context),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: _reminderTime,
                  );
                  if (time != null) setState(() => _reminderTime = time);
                },
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _tagsController,
              decoration: const InputDecoration(
                labelText: 'Tags (optional)',
                hintText: 'Birthday, Family, Islamic',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.sell_outlined),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _locationController,
              decoration: const InputDecoration(
                labelText: 'Location (optional)',
                hintText: 'City, venue, or address',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const Divider(height: 40),
            const Text('Font Style (Swipe for 50+ Fonts)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Font Color:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: _showFontColorPicker,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _selectedFontColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey.shade300, width: 2),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4, offset: const Offset(0, 2)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: _showFontColorPicker, child: const Text('Change Color')),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: AppConstants.allGoogleFonts.length,
                itemBuilder: (context, index) {
                  final font = AppConstants.allGoogleFonts[index];
                  final isSelected = _selectedFontFamily == font['name'];
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedFontFamily = font['name']!;
                        _customFontUrl = font['url'];
                        _fontUrlController.text = font['url'] ?? '';
                      });
                    },
                    child: Container(
                      width: 110,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.blue.withOpacity(0.1) : Colors.transparent,
                        border: Border.all(color: isSelected ? Colors.blue : Colors.grey.shade300, width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Abc', style: FontUtils.getPreviewStyle(font['name']!).copyWith(fontSize: 22)),
                          const SizedBox(height: 4),
                          Text(font['name']!, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _fontUrlController,
              decoration: const InputDecoration(labelText: 'Custom Google Font URL', hintText: 'https://fonts.googleapis.com/...', border: OutlineInputBorder(), suffixIcon: Icon(Icons.link)),
              onChanged: _handleFontUrlChange,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Text('Text Size', style: TextStyle(fontWeight: FontWeight.bold)),
                Expanded(child: Slider(value: _fontSize, min: 12, max: 40, onChanged: (v) => setState(() => _fontSize = v))),
                Text('${_fontSize.toInt()}'),
              ],
            ),
            const Divider(height: 40),
            const Text('Background & Color', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: OutlinedButton.icon(onPressed: _pickImage, icon: const Icon(Icons.photo_library), label: const Text('From Gallery'))),
                const SizedBox(width: 12),
                Expanded(child: OutlinedButton.icon(onPressed: _showColorPicker, icon: Icon(Icons.circle, color: _selectedColor), label: const Text('Solid Color'))),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _imageUrlController,
              decoration: const InputDecoration(labelText: 'Custom Background Image URL', hintText: 'https://...', border: OutlineInputBorder(), suffixIcon: Icon(Icons.image_search)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            
            // Online Image Gallery - Dynamic from API
            const Text('Image Gallery', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_isLoadingGallery)
              const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_galleryError != null)
              SizedBox(
                height: 120,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: AppConstants.sampleBackgrounds.length,
                  itemBuilder: (context, index) {
                    final url = AppConstants.sampleBackgrounds[index];
                    final isSelected = _imageUrlController.text == url;
                    return _buildGalleryItem(url, isSelected);
                  },
                ),
              )
            else
              SizedBox(
                height: 120,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _galleryImages.length,
                  itemBuilder: (context, index) {
                    final image = _galleryImages[index];
                    final url = image.getThumbnailUrl(width: 400, height: 600);
                    final isSelected = _imageUrlController.text == url;
                    return _buildGalleryItem(url, isSelected, author: image.author);
                  },
                ),
              ),
            const SizedBox(height: 8),
            // Pagination Controls
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: _galleryPage > 1 ? _prevPage : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                // Page number input field
                SizedBox(
                  width: 60,
                  child: TextField(
                    controller: TextEditingController(text: _galleryPage.toString()),
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (value) {
                      final page = int.tryParse(value);
                      if (page != null && page > 0) {
                        setState(() => _galleryPage = page);
                        _loadGalleryImages();
                      }
                    },
                  ),
                ),
                IconButton(
                  onPressed: _nextPage,
                  icon: const Icon(Icons.chevron_right),
                ),
                const SizedBox(width: 16),
                DropdownButton<int>(
                  value: _galleryLimit,
                  items: [10, 20, 50, 100].map((limit) => DropdownMenuItem(
                    value: limit,
                    child: Text('$limit per page'),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) _setLimit(value);
                  },
                ),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildGalleryItem(String url, bool isSelected, {String? author}) {
    return GestureDetector(
      onTap: () {
        setState(() {
          _imageUrlController.text = url;
          _backgroundImageUrl = url;
          _localImageFile = null;
        });
      },
      child: Container(
        width: 100,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.blue : Colors.grey.shade300,
            width: isSelected ? 3 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Container(
                color: Colors.grey.shade200,
                child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                color: Colors.grey.shade200,
                child: const Icon(Icons.broken_image, color: Colors.grey),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showFontColorPicker() {
    HSVColor hsvColor = HSVColor.fromColor(_selectedFontColor);
    final hexController = TextEditingController(
      text: '#${_selectedFontColor.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
    );
    
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Choose Font Color'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    height: 60,
                    decoration: BoxDecoration(
                      color: hsvColor.toColor(),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Text('Hue:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.hue,
                          min: 0,
                          max: 360,
                          activeColor: HSVColor.fromAHSV(1, hsvColor.hue, 1, 1).toColor(),
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, value, hsvColor.saturation, hsvColor.value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('Sat:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.saturation,
                          min: 0,
                          max: 1,
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, hsvColor.hue, value, hsvColor.value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('Val:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.value,
                          min: 0,
                          max: 1,
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, hsvColor.hue, hsvColor.saturation, value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: hexController,
                    decoration: const InputDecoration(
                      labelText: 'Hex Color',
                      hintText: '#FFFFFFFF',
                      border: OutlineInputBorder(),
                      prefixText: '#',
                    ),
                    maxLength: 8,
                    onChanged: (value) {
                      try {
                        final cleanValue = value.replaceAll('#', '');
                        if (cleanValue.length == 6 || cleanValue.length == 8) {
                          final colorValue = int.parse(cleanValue, radix: 16);
                          final color = Color(colorValue | 0xFF000000);
                          setDialogState(() {
                            hsvColor = HSVColor.fromColor(color);
                          });
                        }
                      } catch (_) {}
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Presets:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Colors.white,
                      Colors.black,
                      Colors.blue,
                      Colors.red,
                      Colors.green,
                      Colors.yellow,
                      Colors.orange,
                      Colors.purple,
                    ].map((color) => GestureDetector(
                      onTap: () {
                        setDialogState(() {
                          hsvColor = HSVColor.fromColor(color);
                          hexController.text = '#${color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                        });
                      },
                      child: Container(
                        width: 35,
                        height: 35,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _selectedFontColor = hsvColor.toColor();
                  });
                  Navigator.pop(context);
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showColorPicker() {
    HSVColor hsvColor = HSVColor.fromColor(_selectedColor);
    final hexController = TextEditingController(
      text: '#${_selectedColor.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
    );
    
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Choose Background Color'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Color preview
                  Container(
                    width: double.infinity,
                    height: 60,
                    decoration: BoxDecoration(
                      color: hsvColor.toColor(),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Hue slider
                  Row(
                    children: [
                      const Text('Hue:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.hue,
                          min: 0,
                          max: 360,
                          activeColor: HSVColor.fromAHSV(1, hsvColor.hue, 1, 1).toColor(),
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, value, hsvColor.saturation, hsvColor.value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  // Saturation slider
                  Row(
                    children: [
                      const Text('Sat:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.saturation,
                          min: 0,
                          max: 1,
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, hsvColor.hue, value, hsvColor.value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  // Brightness/Value slider
                  Row(
                    children: [
                      const Text('Val:', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: hsvColor.value,
                          min: 0,
                          max: 1,
                          onChanged: (value) {
                            setDialogState(() {
                              hsvColor = HSVColor.fromAHSV(1, hsvColor.hue, hsvColor.saturation, value);
                              hexController.text = '#${hsvColor.toColor().value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Hex input
                  TextField(
                    controller: hexController,
                    decoration: const InputDecoration(
                      labelText: 'Hex Color',
                      hintText: '#FF2196F3',
                      border: OutlineInputBorder(),
                      prefixText: '#',
                    ),
                    maxLength: 8,
                    onChanged: (value) {
                      try {
                        final cleanValue = value.replaceAll('#', '');
                        if (cleanValue.length == 6 || cleanValue.length == 8) {
                          final colorValue = int.parse(cleanValue, radix: 16);
                          final color = Color(colorValue | 0xFF000000);
                          setDialogState(() {
                            hsvColor = HSVColor.fromColor(color);
                          });
                        }
                      } catch (_) {}
                    },
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Preset colors
                  const Text('Presets:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Colors.blue,
                      Colors.red,
                      Colors.green,
                      Colors.orange,
                      Colors.purple,
                      Colors.teal,
                      Colors.pink,
                      Colors.amber,
                      Colors.cyan,
                      Colors.indigo,
                      Colors.lime,
                      Colors.deepOrange,
                      Colors.brown,
                      Colors.blueGrey,
                      Colors.black,
                      Colors.white,
                    ].map((color) => GestureDetector(
                      onTap: () {
                        setDialogState(() {
                          hsvColor = HSVColor.fromColor(color);
                          hexController.text = '#${color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                        });
                      },
                      child: Container(
                        width: 35,
                        height: 35,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _selectedColor = hsvColor.toColor();
                    // Clear background image when selecting solid color
                    _backgroundImageUrl = null;
                    _localImageFile = null;
                    _imageUrlController.clear();
                  });
                  Navigator.pop(context);
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

}
