import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:home_widget/home_widget.dart';

import '../constants.dart';
import '../utils/font_utils.dart';
import '../utils/notification_service.dart';
import '../utils/widget_renderer.dart';

enum FormMode { create, edit }

class EventFormPage extends StatefulWidget {
  final FormMode mode;
  final Color Function(String) generateColor;
  final VoidCallback onEventSaved;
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
  late DateTime _selectedDate;
  bool _isLoading = false;

  Color _selectedColor = Colors.blue;
  String _selectedFontFamily = 'Default';
  String? _customFontUrl;
  String? _backgroundImageUrl;
  double _fontSize = 22.0;
  final FontWeight _fontWeight = FontWeight.bold;
  
  File? _localImageFile;
  final ImagePicker _picker = ImagePicker();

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
    if (widget.globalBackgroundImageUrl != null && widget.globalBackgroundImageUrl!.isNotEmpty) {
      _backgroundImageUrl = widget.globalBackgroundImageUrl;
      _imageUrlController.text = widget.globalBackgroundImageUrl!;
    }
  }

  void _initializeEditMode() {
    final data = widget.eventData!;
    _titleController = TextEditingController(text: data['title'] ?? '');
    _descriptionController = TextEditingController(text: data['description'] ?? '');
    
    _backgroundImageUrl = data['backgroundImageUrl'] as String?;
    _imageUrlController = TextEditingController(text: (_backgroundImageUrl?.startsWith('http') ?? false) ? _backgroundImageUrl : '');
    
    _customFontUrl = data['customFontUrl'] as String?;
    _fontUrlController = TextEditingController(text: _customFontUrl ?? '');
    
    _selectedDate = DateTime.parse(data['date'] ?? DateTime.now().toIso8601String());
    _selectedColor = Color(data['backgroundColor'] ?? 0xFF2196F3);
    _selectedFontFamily = data['selectedFontFamily'] as String? ?? 'Default';
    _fontSize = (data['fontSize'] as num?)?.toDouble() ?? 22.0;

    if (_backgroundImageUrl != null && !_backgroundImageUrl!.startsWith('http') && !_backgroundImageUrl!.startsWith('data:')) {
      final file = File(_backgroundImageUrl!);
      if (file.existsSync()) {
        _localImageFile = file;
      }
    }
  }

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
      
      final eventData = {
        'title': _titleController.text,
        'date': _selectedDate.toIso8601String(),
        'description': _descriptionController.text.isEmpty ? null : _descriptionController.text,
        'backgroundColor': _selectedColor.toARGB32(),
        'selectedFontFamily': _selectedFontFamily,
        'customFontUrl': _fontUrlController.text.isNotEmpty ? _fontUrlController.text : _customFontUrl,
        'backgroundImageUrl': _imageUrlController.text.isNotEmpty ? _imageUrlController.text : finalImage,
        'fontSize': _fontSize,
        'fontWeight': _fontWeight.index,
        'actualDate': _selectedDate.toIso8601String(),
        'isCombined': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (widget.mode == FormMode.create) {
        await docRef.set({
          ...eventData,
          'isFromCalendar': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await docRef.update(eventData);
      }

      final now = DateTime.now();
      DateTime scheduledDate = _selectedDate;
      final targetThisYear = DateTime(now.year, _selectedDate.month, _selectedDate.day);
      if (DateTime(now.year, now.month, now.day).isAfter(targetThisYear)) {
        scheduledDate = DateTime(now.year + 1, _selectedDate.month, _selectedDate.day);
      } else {
        scheduledDate = targetThisYear;
      }

      await NotificationService().scheduleNotification(
        id: docRef.id.hashCode,
        title: 'Event Reminder',
        body: 'Today is ${_titleController.text}!',
        scheduledDate: scheduledDate,
      );

      widget.onEventSaved();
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
    if (_localImageFile != null) {
      previewImage = FileImage(_localImageFile!);
    } else if (_imageUrlController.text.isNotEmpty) {
      previewImage = NetworkImage(_imageUrlController.text);
    } else if (_backgroundImageUrl != null) {
      if (_backgroundImageUrl!.startsWith('http')) {
        previewImage = NetworkImage(_backgroundImageUrl!);
      } else if (_backgroundImageUrl!.startsWith('data:')) {
        previewImage = MemoryImage(base64Decode(_backgroundImageUrl!.split(',').last));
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
                        style: FontUtils.getPreviewCardStyle(_selectedFontFamily, fontSize: _fontSize, fontWeight: _fontWeight, textColor: Colors.white, withShadow: true)),
                      const SizedBox(height: 8),
                      Text(DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Event Title', border: OutlineInputBorder()), onChanged: (_) => setState(() {})),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Event Date'),
              subtitle: Text(DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final date = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(1900), lastDate: DateTime(2100));
                if (date != null) setState(() => _selectedDate = date);
              },
            ),
            const Divider(height: 40),
            const Text('Font Style (Swipe for 50+ Fonts)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
            const SizedBox(height: 32),
            if (widget.mode == FormMode.edit)
              SizedBox(width: double.infinity, height: 50, child: ElevatedButton.icon(onPressed: () => _pinToWidget(), icon: const Icon(Icons.push_pin), label: const Text('Pin to Home Screen'))),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Background Color'),
        content: Wrap(
          spacing: 12, runSpacing: 12,
          children: AppConstants.colorOptions.map((color) => GestureDetector(
            onTap: () { 
              setState(() => _selectedColor = color); 
              Navigator.pop(context); 
            },
            child: Container(width: 45, height: 45, decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
          )).toList(),
        ),
      ),
    );
  }

  Future<void> _pinToWidget() async {
    final eventData = {
      'title': _titleController.text,
      'date': _selectedDate.toIso8601String(),
      'backgroundColor': _selectedColor.value,
      'backgroundImageUrl': _imageUrlController.text.isNotEmpty ? _imageUrlController.text : _backgroundImageUrl,
      'selectedFontFamily': _selectedFontFamily,
      'fontSize': _fontSize,
      'fontWeight': _fontWeight.index,
      'isCombined': true,
    };
    await HomeWidget.saveWidgetData<String>('last_requested_event_id', widget.eventId);
    await HomeWidget.requestPinWidget(androidName: 'EventWidgetProvider');
    await WidgetRenderer.renderAndSaveWidget(context, eventData, eventId: widget.eventId);
  }
}
