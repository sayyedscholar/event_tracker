// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_calendar/device_calendar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:workmanager/workmanager.dart';

import 'pages/event_form_page.dart';
import 'utils/date_utils.dart';
import 'utils/notification_service.dart';
import 'utils/widget_renderer.dart';

String? _globalBackgroundImageUrl;

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp();
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        return true;
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('events')
          .get();

      final existingCsv = await HomeWidget.getWidgetData<String>('pinned_event_ids', defaultValue: '') ?? '';
      final pinnedIds = existingCsv.split(',').where((e) => e.isNotEmpty).toSet();

      for (var doc in snapshot.docs) {
        if (pinnedIds.contains(doc.id)) {
          await WidgetRenderer.renderAndSaveWidget(null, doc.data(), eventId: doc.id);
        }
      }
      return true;
    } catch (e) {
      return false;
    }
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  
  final notificationService = NotificationService();
  await notificationService.init();
  await notificationService.requestPermissions();

  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    "widget-refresh-task",
    "refreshWidgets",
    frequency: const Duration(hours: 3),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );

  runApp(const EventTrackerApp());
}

class EventTrackerApp extends StatefulWidget {
  const EventTrackerApp({super.key});
  @override
  State<EventTrackerApp> createState() => _EventTrackerAppState();
}

class _EventTrackerAppHome extends StatelessWidget {
  final Function(ThemeMode) onThemeChanged;
  const _EventTrackerAppHome({required this.onThemeChanged});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData) {
          return EventTrackerHome(onThemeChanged: onThemeChanged);
        }
        return const LoginScreen();
      },
    );
  }
}

class _EventTrackerAppState extends State<EventTrackerApp> {
  ThemeMode _themeMode = ThemeMode.system;
  void _setThemeMode(ThemeMode mode) => setState(() => _themeMode = mode);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Event Tracker',
      themeMode: _themeMode,
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true, brightness: Brightness.dark),
      home: _EventTrackerAppHome(onThemeChanged: _setThemeMode),
    );
  }
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.blue.shade400, Colors.purple.shade400])),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.event_available, size: 100, color: Colors.white),
              const SizedBox(height: 24),
              const Text('Event Tracker', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 48),
              ElevatedButton.icon(
                onPressed: () async {
                  await GoogleSignIn().signOut();
                  final googleUser = await GoogleSignIn().signIn();
                  if (googleUser == null) {
                    return;
                  }
                  final googleAuth = await googleUser.authentication;
                  await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(accessToken: googleAuth.accessToken, idToken: googleAuth.idToken));
                },
                icon: const Icon(Icons.login),
                label: const Text('Sign in with Google'),
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum SortOption { dateNewest, dateOldest, nameAZ, nameZA }

class EventTrackerHome extends StatefulWidget {
  final Function(ThemeMode) onThemeChanged;
  const EventTrackerHome({super.key, required this.onThemeChanged});
  @override
  State<EventTrackerHome> createState() => _EventTrackerHomeState();
}

class _EventTrackerHomeState extends State<EventTrackerHome> {
  final DeviceCalendarPlugin _deviceCalendarPlugin = DeviceCalendarPlugin();
  SortOption _currentSort = SortOption.dateNewest;
  Offset _fabPosition = const Offset(16, 16);

  @override
  void initState() {
    super.initState();
    HomeWidget.setAppGroupId('group.event_tracker');
    _updateWidget();
    _setupEventSync();
  }

  void _setupEventSync() {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return;
    }
    FirebaseFirestore.instance.collection('users').doc(userId).collection('events').snapshots().listen((snapshot) async {
      List<String> allIds = [];
      for (var doc in snapshot.docs) {
        final id = doc.id;
        final data = doc.data();
        allIds.add(id);
        final int colorInt = data['backgroundColor'] ?? 0xFF2196F3;
        final String hexColor = '#${colorInt.toRadixString(16).padLeft(8, '0')}';
        await HomeWidget.saveWidgetData<String>('event_title_$id', data['title'] ?? 'Untitled');
        await HomeWidget.saveWidgetData<String>('event_color_$id', hexColor);
      }
      await HomeWidget.saveWidgetData<String>('all_event_ids', allIds.join(','));
    });
  }

  Future<void> _updateWidget() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return;
    }
    final snap = await FirebaseFirestore.instance.collection('users').doc(userId).collection('events').orderBy('date', descending: true).limit(1).get();
    if (snap.docs.isNotEmpty && mounted) {
      await WidgetRenderer.renderAndSaveWidget(context, snap.docs.first.data(), eventId: snap.docs.first.id);
    }
  }

  Future<void> _importFromCalendar() async {
    final permissionsGranted = await _deviceCalendarPlugin.requestPermissions();
    if (permissionsGranted.isSuccess && (permissionsGranted.data ?? false)) {
      _showMessage('Importing calendar events...');
    }
  }

  Future<void> _clearImported() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Imported'),
        content: const Text('This will delete all events imported from calendar. Continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirm != true) {
      return;
    }
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return;
    }
    final snap = await FirebaseFirestore.instance.collection('users').doc(userId).collection('events').where('isFromCalendar', isEqualTo: true).get();
    for (var doc in snap.docs) {
      await doc.reference.delete();
    }
    _showMessage('Cleared imported events');
    _updateWidget();
  }

  void _testNotification() async {
    final notificationService = NotificationService();
    await notificationService.scheduleNotification(id: 999, title: '🔔 Test Notification', body: 'Verified! Notifications are working.', scheduledDate: DateTime.now().add(const Duration(seconds: 5)));
    _showMessage('Test notification scheduled for 5s');
  }

  void _showThemeSelector() {
    showDialog(
      context: context, 
      builder: (c) => SimpleDialog(
        title: const Text('Select Theme'),
        children: [
          SimpleDialogOption(child: const ListTile(leading: Icon(Icons.brightness_auto), title: Text('System')), onPressed: () { widget.onThemeChanged(ThemeMode.system); Navigator.pop(c); }),
          SimpleDialogOption(child: const ListTile(leading: Icon(Icons.brightness_7), title: Text('Light')), onPressed: () { widget.onThemeChanged(ThemeMode.light); Navigator.pop(c); }),
          SimpleDialogOption(child: const ListTile(leading: Icon(Icons.brightness_3), title: Text('Dark')), onPressed: () { widget.onThemeChanged(ThemeMode.dark); Navigator.pop(c); }),
        ],
      )
    );
  }

  void _showMessage(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  TextStyle _buildEventTextStyle(Map<String, dynamic> eventData, {double defaultFontSize = 16.0, Color defaultColor = Colors.black}) {
    final bgUrl = eventData['backgroundImageUrl'] as String?;
    final bool hasImage = bgUrl != null && (bgUrl.startsWith('http') || bgUrl.startsWith('data:') || File(bgUrl).existsSync());
    final fontFamily = eventData['selectedFontFamily'] as String? ?? 'Default';
    final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? defaultFontSize;
    final fontWeightIndex = eventData['fontWeight'] as int? ?? FontWeight.normal.index;
    FontWeight fontWeight = FontWeight.values[fontWeightIndex < FontWeight.values.length ? fontWeightIndex : 4];
    TextStyle baseStyle = TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: hasImage ? Colors.white : defaultColor, shadows: hasImage ? [const Shadow(offset: Offset(1, 1), blurRadius: 3.0, color: Colors.black)] : null);
    if (fontFamily != 'Default') { 
      try { return GoogleFonts.getFont(fontFamily, textStyle: baseStyle); } catch (_) { return baseStyle; }
    }
    return baseStyle;
  }

  List<QueryDocumentSnapshot> _sortEvents(List<QueryDocumentSnapshot> events) {
    final sortedEvents = List<QueryDocumentSnapshot>.from(events);
    switch (_currentSort) {
      case SortOption.dateNewest: 
        sortedEvents.sort((a, b) => DateTime.parse((b.data() as Map)['date']).compareTo(DateTime.parse((a.data() as Map)['date']))); 
        break;
      case SortOption.dateOldest: 
        sortedEvents.sort((a, b) => DateTime.parse((a.data() as Map)['date']).compareTo(DateTime.parse((b.data() as Map)['date']))); 
        break;
      case SortOption.nameAZ: 
        sortedEvents.sort((a, b) => ((a.data() as Map)['title'] ?? '').toString().compareTo((b.data() as Map)['title'] ?? '')); 
        break;
      case SortOption.nameZA: 
        sortedEvents.sort((a, b) => ((b.data() as Map)['title'] ?? '').toString().compareTo((a.data() as Map)['title'] ?? '')); 
        break;
    }
    return sortedEvents;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final userId = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Event Tracker'), actions: [
        PopupMenuButton<SortOption>(icon: const Icon(Icons.sort), onSelected: (o) => setState(() => _currentSort = o), itemBuilder: (c) => [const PopupMenuItem(value: SortOption.dateNewest, child: Text('Date (Newest)')), const PopupMenuItem(value: SortOption.dateOldest, child: Text('Date (Oldest)')), const PopupMenuItem(value: SortOption.nameAZ, child: Text('Name (A-Z)')), const PopupMenuItem(value: SortOption.nameZA, child: Text('Name (Z-A)'))]),
        IconButton(icon: const Icon(Icons.brightness_4), onPressed: _showThemeSelector),
        PopupMenuButton(itemBuilder: (c) => [const PopupMenuItem(value: 'import', child: Text('Import Calendar')), const PopupMenuItem(value: 'clear', child: Text('Clear Imported')), const PopupMenuItem(value: 'test', child: Text('Test Notification')), const PopupMenuItem(value: 'out', child: Text('Sign Out'))], onSelected: (v) { 
          if (v == 'import') { _importFromCalendar(); }
          else if (v == 'clear') { _clearImported(); }
          else if (v == 'test') { _testNotification(); }
          else if (v == 'out') { FirebaseAuth.instance.signOut(); } 
        })
      ]),
      body: Stack(
        children: [
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').doc(userId).collection('events').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = _sortEvents(snapshot.data!.docs);
              if (docs.isEmpty) {
                return const Center(child: Text('No events tracked yet.'));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final data = docs[i].data() as Map<String, dynamic>;
                  final id = docs[i].id;
                  final bgUrl = data['backgroundImageUrl'] as String?;
                  final date = DateTime.parse(data['date']);
                  final bgColor = Color(data['backgroundColor'] ?? 0xFF2196F3);
                  
                  ImageProvider? imageProvider;
                  if (bgUrl != null) {
                    if (bgUrl.startsWith('http')) {
                      final dynamic updatedAt = data['updatedAt'];
                      final dynamic createdAt = data['createdAt'];
                      final int version = (updatedAt is Timestamp) 
                          ? updatedAt.millisecondsSinceEpoch 
                          : (updatedAt == null 
                              ? DateTime.now().millisecondsSinceEpoch 
                              : (createdAt is Timestamp ? createdAt.millisecondsSinceEpoch : 0));
                      imageProvider = NetworkImage('$bgUrl${bgUrl.contains('?') ? '&' : '?'}v=$version');
                    } else if (bgUrl.startsWith('data:')) {
                      imageProvider = MemoryImage(base64Decode(bgUrl.split(',').last));
                    } else if (File(bgUrl).existsSync()) {
                      imageProvider = FileImage(File(bgUrl));
                    }
                  }

                  return Card(
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Container(
                      height: 120,
                      decoration: BoxDecoration(
                        color: bgColor, 
                        image: imageProvider != null 
                            ? DecorationImage(
                                image: imageProvider, 
                                fit: BoxFit.cover, 
                                colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.3), BlendMode.darken),
                              ) 
                            : null,
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        title: Text(data['title'] ?? '', style: _buildEventTextStyle(data, defaultFontSize: 18, defaultColor: Colors.white)),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(DateFormat('dd-MM-yyyy').format(date), style: const TextStyle(color: Colors.white70, fontSize: 12)), if (data['isCombined'] == true) ...[const SizedBox(height: 4), Text('Since: ${DateUtilsHelper.calculateBirthInfo(date)['since']}', style: const TextStyle(color: Colors.greenAccent, fontSize: 13)), Text('Until: ${DateUtilsHelper.calculateBirthInfo(date)['until']}', style: const TextStyle(color: Colors.blueAccent, fontSize: 13))] else ...[Text(DateUtilsHelper.formatTimeDiff(date), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))]]),
                        trailing: PopupMenuButton(icon: const Icon(Icons.more_vert, color: Colors.white), itemBuilder: (c) => [const PopupMenuItem(value: 'edit', child: Text('Edit')), const PopupMenuItem(value: 'del', child: Text('Delete'))], onSelected: (v) async {
                          if (v == 'edit') { Navigator.push(context, MaterialPageRoute(builder: (c) => EventFormPage(mode: FormMode.edit, eventId: id, eventData: data, generateColor: (s) => Colors.blue, onEventSaved: _updateWidget, globalBackgroundImageUrl: _globalBackgroundImageUrl))); }
                          else if (v == 'del') { await FirebaseFirestore.instance.collection('users').doc(userId).collection('events').doc(id).delete(); _updateWidget(); }
                        }),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (c) => EventFormPage(mode: FormMode.edit, eventId: id, eventData: data, generateColor: (s) => Colors.blue, onEventSaved: _updateWidget, globalBackgroundImageUrl: _globalBackgroundImageUrl))),
                      ),
                    ),
                  );
                },
              );
            },
          ),
          Positioned(
            right: _fabPosition.dx, bottom: _fabPosition.dy,
            child: GestureDetector(
              onPanUpdate: (d) => setState(() => _fabPosition = Offset((_fabPosition.dx - d.delta.dx).clamp(16.0, size.width - 70), (_fabPosition.dy - d.delta.dy).clamp(16.0, size.height - 150))),
              child: FloatingActionButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (c) => EventFormPage(mode: FormMode.create, generateColor: (s) => Colors.blue, onEventSaved: _updateWidget, globalBackgroundImageUrl: _globalBackgroundImageUrl))), child: const Icon(Icons.add)),
            ),
          ),
        ],
      ),
    );
  }
}
