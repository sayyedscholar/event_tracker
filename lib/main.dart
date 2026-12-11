import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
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
import 'utils/image_cache_service.dart';
import 'widgets/event_list_tile.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await Firebase.initializeApp();
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        return true;
      }

      final notificationService = NotificationService();
      await notificationService.init();

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('events')
          .get();

      final existingCsv = await HomeWidget.getWidgetData<String>('pinned_event_ids') ?? '';
      final pinnedIds = existingCsv.split(',').where((e) => e.isNotEmpty).toSet();

      for (var doc in snapshot.docs) {
        final data = doc.data();

        if (pinnedIds.contains(doc.id)) {
          await WidgetRenderer.renderAndSaveWidget(data, eventId: doc.id);
        }

        // BUG FIX: notifications only ever got scheduled once, on save
        // (event_form_page.dart), for whichever occurrence was next at that
        // moment. Once that one alarm fired (or the date passed), nothing
        // ever scheduled the *next* year's occurrence — reminders silently
        // stopped after the first year. This periodic task (runs every 3
        // hours) now recomputes and reschedules every event's next
        // occurrence each time it runs, so a fired/passed reminder always
        // gets a fresh one queued up for next year automatically.
        final dateStr = data['date'] as String?;
        if (dateStr != null) {
          try {
            final eventDate = DateTime.parse(dateStr);
            final title = data['title'] as String? ?? 'Event';
            final nextOccurrence = DateUtilsHelper.nextAnnualOccurrence(eventDate);
            await notificationService.scheduleNotification(
              id: doc.id.hashCode,
              title: 'Event Reminder',
              body: 'Today is $title!',
              scheduledDate: nextOccurrence,
            );
          } catch (e) {
            debugPrint('Failed to reschedule notification for ${doc.id}: $e');
          }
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

  // Initialize image cache service
  await ImageCacheService().init();
  // NOTE: the old code called clearOldCache() here on every launch, which
  // deleted cached images after 30 days even when the widget was still using
  // them. Offline devices then lost their widget backgrounds permanently.
  // Cache cleanup now only removes images that belong to deleted events
  // (see ImageCacheService.pruneOrphans), never ones that are still in use.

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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.light),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: _EventTrackerAppHome(onThemeChanged: _setThemeMode),
    );
  }
}

final GoogleSignIn _googleSignIn = GoogleSignIn();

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
                  await _googleSignIn.signOut();
                  final googleUser = await _googleSignIn.signIn();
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
  SortOption _currentSort = SortOption.dateNewest;
  Offset _fabPosition = const Offset(16, 16);
  StreamSubscription? _eventsSubscription;
  late Stream<QuerySnapshot> _eventsStream;
  // BUG FIX: this used to be a top-level `String? _globalBackgroundImageUrl`
  // that nothing ever assigned — always null, dead plumbing. Now a real
  // instance field, updated in _onEventSaved whenever an event is saved with
  // a background image, so new events prefill with the last one used.
  String? _globalBackgroundImageUrl;

  @override
  void initState() {
    super.initState();
    HomeWidget.setAppGroupId('group.event_tracker');
    // No _updateWidget() here: the Firestore listener below renders the latest
    // and pinned events immediately (and on every change). Rendering from both
    // places used to start two renders of the same event at the same time,
    // which is what corrupted the widget PNG.
    _setupEventSync();
    
    final userId = FirebaseAuth.instance.currentUser?.uid;
    _eventsStream = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .snapshots();
  }

  @override
  void dispose() {
    _eventsSubscription?.cancel();
    super.dispose();
  }

  void _setupEventSync() {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return;
    }
    _eventsSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .snapshots()
        .listen((snapshot) async {
      final List<String> allIds = [];
      final List<Map<String, dynamic>> eventsForWidget = [];
      final List<MapEntry<String, Map<String, dynamic>>> pinnedEvents = [];

      final pinnedCsv =
          await HomeWidget.getWidgetData<String>('pinned_event_ids') ?? '';
      final pinnedIds =
          pinnedCsv.split(',').where((e) => e.isNotEmpty).toSet();

      // Track most recent for default widget
      Map<String, dynamic>? latestEventData;
      String? latestEventId;
      DateTime? latestDate;

      for (var doc in snapshot.docs) {
        final id = doc.id;
        final data = doc.data();
        allIds.add(id);

        final dateStr = data['date'] as String?;
        final date = dateStr != null ? DateTime.tryParse(dateStr) : null;
        if (date == null) continue;

        // Update latest for default widget
        if (latestDate == null || date.isAfter(latestDate)) {
          latestDate = date;
          latestEventData = data;
          latestEventId = id;
        }

        final dynamic rawColor = data['backgroundColor'];
        int colorInt = 0xFF2196F3;
        if (rawColor is int) {
          colorInt = rawColor;
        } else if (rawColor is String) {
          colorInt = int.tryParse(rawColor.replaceFirst('#', ''), radix: 16) ?? 0xFF2196F3;
        }

        final String hexColor = '#${colorInt.toRadixString(16).padLeft(8, '0')}';

        // Build time info
        String timeInfo = '';
        if (data['isCombined'] == true) {
          final info = DateUtilsHelper.calculateBirthInfo(date);
          timeInfo = 'Since: ${info['since']}\nUntil: ${info['until']}';
        } else {
          timeInfo = DateUtilsHelper.formatTimeDiff(date);
        }

        final dynamic updatedAt = data['updatedAt'];
        final int? version = (updatedAt is Timestamp) ? updatedAt.millisecondsSinceEpoch : null;

        final dynamic rawFontColor = data['fontColor'];
        String fontColorHex = '#FFFFFFFF';
        if (rawFontColor is int) {
          fontColorHex = '#${rawFontColor.toRadixString(16).padLeft(8, '0')}';
        } else if (rawFontColor is String) {
          fontColorHex = rawFontColor.startsWith('#') ? rawFontColor : '#$rawFontColor';
        }

        // Make sure the image exists on disk (reuse it when it already does,
        // download it only when it is missing).
        final bgUrl = data['backgroundImageUrl'] as String?;
        String? localImagePath;
        if (bgUrl != null && bgUrl.isNotEmpty) {
          localImagePath = await ImageCacheService().cacheImage(bgUrl, id, version: version);
        }

        if (pinnedIds.contains(id)) {
          pinnedEvents.add(MapEntry(id, data));
        }

        // Never push base64 image data into SharedPreferences: one photo is
        // easily 100+ KB, and `all_events_data` would grow into the megabytes.
        final bool isInlineBase64 = bgUrl != null && bgUrl.startsWith('data:');
        eventsForWidget.add({
          'id': id,
          'title': data['title'] ?? 'Untitled',
          'date': DateFormat('dd-MM-yyyy').format(date),
          'timeInfo': timeInfo,
          'color': hexColor,
          'fontColor': fontColorHex,
          'fontFamily': data['selectedFontFamily'] ?? 'Default',
          // Only real files can be read by the native picker.
          'imagePath': (localImagePath != null &&
                  !localImagePath.startsWith('http') &&
                  !localImagePath.startsWith('data:') &&
                  File(localImagePath).existsSync())
              ? localImagePath
              : null,
          'backgroundImageUrl': (bgUrl != null && !isInlineBase64) ? bgUrl : null,
          // Needed so the native widget-config picker can tell a stale cached
          // full-render apart from a current one.
          'updatedAt': version,
        });
      }

      // Only re-render widgets that are actually placed on the home screen.
      // The old code rendered *every* event on every Firestore snapshot - N
      // concurrent Flutter renders for N events, which is slow, drains the
      // battery and is exactly what made renders collide and lose the image.
      for (final entry in pinnedEvents) {
        await WidgetRenderer.renderAndSaveWidget(entry.value, eventId: entry.key);
      }

      // Update default widget with latest event
      if (latestEventData != null) {
        await WidgetRenderer.renderAndSaveWidget(latestEventData, eventId: latestEventId);
      }

      await HomeWidget.saveWidgetData<String>('all_event_ids', allIds.join(','));
      await HomeWidget.saveWidgetData<String>('all_events_data', jsonEncode(eventsForWidget));
      await HomeWidget.saveWidgetData<String>('latest_event_id', latestEventId ?? '');
      await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');

      // Drop cached images of deleted events (never touches live images).
      try {
        await ImageCacheService().pruneOrphans(activeEventIds: allIds.toSet());
      } catch (e) {
        debugPrint('Cache prune failed: $e');
      }
    });
  }

  void _onEventSaved(String? lastBackgroundImageUrl) {
    if (lastBackgroundImageUrl != null && lastBackgroundImageUrl.isNotEmpty && mounted) {
      setState(() => _globalBackgroundImageUrl = lastBackgroundImageUrl);
    }
    // No explicit widget refresh needed: the Firestore snapshot listener above
    // re-renders the affected widget as soon as the write is observed.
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
    
    // Get custom font color if available, otherwise use default logic
    Color textColor = defaultColor;
    final dynamic rawFontColor = eventData['fontColor'];
    if (rawFontColor != null) {
      if (rawFontColor is int) {
        textColor = Color(rawFontColor);
      } else if (rawFontColor is String) {
        textColor = Color(int.tryParse(rawFontColor.replaceFirst('#', ''), radix: 16) ?? defaultColor.value);
      }
    } else if (hasImage) {
      textColor = Colors.white;
    }

    FontWeight fontWeight = FontWeight.values[fontWeightIndex < FontWeight.values.length ? fontWeightIndex : 4];
    TextStyle baseStyle = TextStyle(
      fontSize: fontSize, 
      fontWeight: fontWeight, 
      color: textColor,
      shadows: hasImage ? [
        const Shadow(offset: Offset(0, 1), blurRadius: 4.0, color: Colors.black),
        const Shadow(offset: Offset(0, 1), blurRadius: 10.0, color: Colors.black26),
      ] : null
    );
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
        PopupMenuButton(itemBuilder: (c) => [const PopupMenuItem(value: 'clear', child: Text('Clear Imported')), const PopupMenuItem(value: 'test', child: Text('Test Notification')), const PopupMenuItem(value: 'out', child: Text('Sign Out'))], onSelected: (v) { 
          if (v == 'clear') { _clearImported(); }
          else if (v == 'test') { _testNotification(); }
          else if (v == 'out') { FirebaseAuth.instance.signOut(); } 
        })
      ]),
      body: Stack(
        children: [
          StreamBuilder<QuerySnapshot>(
            stream: _eventsStream,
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
                  final dateStr = data['date'] as String?;
                  if (dateStr == null) return const SizedBox.shrink();
                  final date = DateTime.parse(dateStr);
                  
                  final dynamic rawColor = data['backgroundColor'];
                  int colorInt = 0xFF2196F3;
                  if (rawColor is int) {
                    colorInt = rawColor;
                  } else if (rawColor is String) {
                    colorInt = int.tryParse(rawColor.replaceFirst('#', ''), radix: 16) ?? 0xFF2196F3;
                  }
                  final bgColor = Color(colorInt);
                  
                  return EventListTile(
                    id: id,
                    data: data,
                    bgUrl: bgUrl,
                    date: date,
                    bgColor: bgColor,
                    onEdit: () => Navigator.push(context, MaterialPageRoute(builder: (c) => EventFormPage(mode: FormMode.edit, eventId: id, eventData: data, generateColor: (s) => Colors.blue, onEventSaved: _onEventSaved, globalBackgroundImageUrl: _globalBackgroundImageUrl))),
                    onDelete: () async {
                      await FirebaseFirestore.instance.collection('users').doc(userId).collection('events').doc(id).delete();
                    },
                    buildTextStyle: _buildEventTextStyle,
                  );
                },
              );
            },
          ),
          Positioned(
            right: _fabPosition.dx, bottom: _fabPosition.dy,
            child: GestureDetector(
              onPanUpdate: (d) => setState(() => _fabPosition = Offset((_fabPosition.dx - d.delta.dx).clamp(16.0, size.width - 70), (_fabPosition.dy - d.delta.dy).clamp(16.0, size.height - 150))),
              child: FloatingActionButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (c) => EventFormPage(mode: FormMode.create, generateColor: (s) => Colors.blue, onEventSaved: _onEventSaved, globalBackgroundImageUrl: _globalBackgroundImageUrl))), child: const Icon(Icons.add)),
            ),
          ),
        ],
      ),
    );
  }
}
