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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'pages/event_form_page.dart';
import 'pages/settings_page.dart';
import 'utils/app_lock.dart';
import 'utils/date_utils.dart';
import 'utils/image_cache_service.dart';
import 'utils/notification_service.dart';
import 'utils/widget_renderer.dart';
import 'widgets/event_list_tile.dart';

/// Lets notification taps navigate without needing a BuildContext.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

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

      Map<String, dynamic>? latestData;
      String? latestId;
      DateTime? latestDate;
      final List<MapEntry<DateTime, Map<String, dynamic>>> upcoming = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();

        if (pinnedIds.contains(doc.id)) {
          await WidgetRenderer.renderAndSaveWidget(data, eventId: doc.id);
        }

        final dateStr = data['date'] as String?;
        final date = dateStr != null ? DateTime.tryParse(dateStr) : null;
        if (date == null) continue;

        final next = DateUtilsHelper.nextOccurrence(
          eventDate: date,
          recurrence: RecurrenceType.fromName(data['recurrence']),
          calendarType: CalendarType.fromName(data['calendarType']),
          hijriMonth: (data['hijriMonth'] as num?)?.toInt(),
          hijriDay: (data['hijriDay'] as num?)?.toInt(),
        );
        if (next != null) {
          upcoming.add(MapEntry(next, {
            'id': doc.id,
            'title': data['title'] ?? 'Untitled',
          }));
        }

        if (latestDate == null || date.isAfter(latestDate)) {
          latestDate = date;
          latestData = data;
          latestId = doc.id;
        }

        // Reminders are recalculated on every run, so after an alarm fires the
        // next occurrence (next year / month / week) is queued automatically.
        // Events created before v1.1.0 have no reminderEnabled field and keep
        // their previous behaviour (remind on the day); only an explicit false
        // turns reminders off.
        if (data['reminderEnabled'] == false) {
          await notificationService.cancelEventReminders(doc.id);
        } else {
          await notificationService.scheduleEventReminders(
            eventId: doc.id,
            title: data['title'] as String? ?? 'Event',
            eventDate: date,
            recurrence: RecurrenceType.fromName(data['recurrence']),
            calendarType: CalendarType.fromName(data['calendarType']),
            hijriMonth: (data['hijriMonth'] as num?)?.toInt(),
            hijriDay: (data['hijriDay'] as num?)?.toInt(),
            offsets: ((data['reminderOffsets'] as List?) ?? const [0])
                .whereType<num>()
                .map((e) => e.toInt())
                .toList(),
            hour: (data['reminderHour'] as num?)?.toInt() ?? 9,
            minute: (data['reminderMinute'] as num?)?.toInt() ?? 0,
          );
        }
      }

      // Keep the default (latest) widget current too, so its countdown text
      // does not stay at yesterday's value.
      if (latestData != null) {
        await WidgetRenderer.renderAndSaveWidget(latestData, eventId: latestId);
      }

      upcoming.sort((a, b) => a.key.compareTo(b.key));
      final upcomingPayload = upcoming.take(4).map((entry) => {
            'id': entry.value['id'],
            'title': entry.value['title'],
            'date': DateFormat('yyyy-MM-dd').format(entry.key),
          }).toList();
      await HomeWidget.saveWidgetData<String>(
        'upcoming_events',
        jsonEncode(upcomingPayload),
      );
      await HomeWidget.updateWidget(androidName: 'EventListWidgetProvider');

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
  // The permission dialog is requested from the home screen after the first
  // frame; asking here (before any UI exists) is silently ignored on some
  // Android 13+ devices, which is why no prompt was shown.

  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    "widget-refresh-task",
    "refreshWidgets",
    frequency: const Duration(hours: 3),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );

  await ImageCacheService().init();
  await AppLockController.load();

  runApp(const EventTrackerApp());
}

class EventTrackerApp extends StatefulWidget {
  const EventTrackerApp({super.key});
  @override
  State<EventTrackerApp> createState() => _EventTrackerAppState();
}

class _EventTrackerAppState extends State<EventTrackerApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadTheme();
    NotificationService().onNotificationTap = _openEventFromNotification;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService().consumePendingPayload();
    });
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt('theme_mode');
    if (saved != null &&
        saved >= 0 &&
        saved < ThemeMode.values.length &&
        mounted) {
      setState(() => _themeMode = ThemeMode.values[saved]);
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', mode.index);
  }

  Future<void> _openEventFromNotification(String eventId) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('events')
          .doc(eventId)
          .get();
      final data = doc.data();
      if (!doc.exists || data == null) return;
      final navigator = navigatorKey.currentState;
      if (navigator == null) return;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => EventFormPage(
            mode: FormMode.edit,
            eventId: doc.id,
            eventData: data,
            generateColor: (_) => Colors.blue,
            onEventSaved: (_) {},
          ),
        ),
      );
    } catch (e) {
      debugPrint('Could not open event from notification: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Event Tracker',
      navigatorKey: navigatorKey,
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.light),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: _EventTrackerAppHome(
        themeMode: _themeMode,
        onThemeChanged: _setThemeMode,
      ),
    );
  }
}

class _EventTrackerAppHome extends StatelessWidget {
  final ThemeMode themeMode;
  final Function(ThemeMode) onThemeChanged;
  const _EventTrackerAppHome({
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData) {
          return AppLockGate(
            child: EventTrackerHome(
              themeMode: themeMode,
              onThemeChanged: onThemeChanged,
            ),
          );
        }
        return const LoginScreen();
      },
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
              const SizedBox(height: 12),
              const Text('Never forget the dates that matter', style: TextStyle(fontSize: 15, color: Colors.white70)),
              const SizedBox(height: 40),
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.blue.shade800,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum SortOption { dateNewest, dateOldest, nameAZ, nameZA }

enum EventFilter { all, upcoming, past, favorites }

class EventTrackerHome extends StatefulWidget {
  final Function(ThemeMode) onThemeChanged;
  final ThemeMode themeMode;
  const EventTrackerHome({
    super.key,
    required this.onThemeChanged,
    required this.themeMode,
  });
  @override
  State<EventTrackerHome> createState() => _EventTrackerHomeState();
}

class _EventTrackerHomeState extends State<EventTrackerHome> with WidgetsBindingObserver {
  SortOption _currentSort = SortOption.dateNewest;
  EventFilter _filter = EventFilter.all;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  Offset _fabPosition = const Offset(16, 16);
  StreamSubscription? _eventsSubscription;
  late Stream<QuerySnapshot> _eventsStream;
  String? _globalBackgroundImageUrl;

  bool _notificationsEnabled = true;
  bool _permissionRequestInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HomeWidget.setAppGroupId('group.event_tracker');
    _setupEventSync();

    final userId = FirebaseAuth.instance.currentUser?.uid;
    _eventsStream = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .snapshots();

    // Ask once the first frame is on screen: Android 13+ drops permission
    // dialogs that are requested while the activity is still starting.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshNotificationStatus(requestIfNeeded: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshNotificationStatus();
    }
  }

  Future<void> _refreshNotificationStatus({bool requestIfNeeded = false}) async {
    final service = NotificationService();
    var enabled = await service.areNotificationsEnabled();

    if (!enabled && requestIfNeeded && !_permissionRequestInFlight) {
      final prefs = await SharedPreferences.getInstance();
      final askedBefore = prefs.getBool('notification_permission_asked') ?? false;
      if (!askedBefore) {
        await prefs.setBool('notification_permission_asked', true);
        _permissionRequestInFlight = true;
        try {
          await service.requestPermissions();
        } finally {
          _permissionRequestInFlight = false;
        }
        enabled = await service.areNotificationsEnabled();
      }
    }

    if (mounted && enabled != _notificationsEnabled) {
      setState(() => _notificationsEnabled = enabled);
    }
  }

  Future<void> _enableNotifications() async {
    final service = NotificationService();
    _permissionRequestInFlight = true;
    try {
      await service.requestPermissions();
    } finally {
      _permissionRequestInFlight = false;
    }
    final enabled = await service.areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _notificationsEnabled = enabled);
    if (!enabled) {
      // Denied permanently: only the system settings can re-enable it.
      await service.openNotificationSettings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventsSubscription?.cancel();
    _searchController.dispose();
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
      final List<MapEntry<DateTime, Map<String, dynamic>>> upcoming = [];

      final pinnedCsv =
          await HomeWidget.getWidgetData<String>('pinned_event_ids') ?? '';
      final pinnedIds =
          pinnedCsv.split(',').where((e) => e.isNotEmpty).toSet();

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

        final next = DateUtilsHelper.nextOccurrence(
          eventDate: date,
          recurrence: RecurrenceType.fromName(data['recurrence']),
          calendarType: CalendarType.fromName(data['calendarType']),
          hijriMonth: (data['hijriMonth'] as num?)?.toInt(),
          hijriDay: (data['hijriDay'] as num?)?.toInt(),
        );
        if (next != null) {
          upcoming.add(MapEntry(next, {
            'id': id,
            'title': data['title'] ?? 'Untitled',
          }));
        }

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

        final String colorForWidget = '#${colorInt.toRadixString(16).padLeft(8, '0')}';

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

        final bgUrl = data['backgroundImageUrl'] as String?;
        String? localImagePath;
        if (bgUrl != null && bgUrl.isNotEmpty) {
          localImagePath = await ImageCacheService().cacheImage(bgUrl, id, version: version);
        }

        if (pinnedIds.contains(id)) {
          pinnedEvents.add(MapEntry(id, data));
        }

        final bool isInlineBase64 = bgUrl != null && bgUrl.startsWith('data:');
        eventsForWidget.add({
          'id': id,
          'title': data['title'] ?? 'Untitled',
          'date': DateFormat('dd-MM-yyyy').format(date),
          'timeInfo': timeInfo,
          'color': colorForWidget,
          'fontColor': fontColorHex,
          'fontFamily': data['selectedFontFamily'] ?? 'Default',
          'imagePath': (localImagePath != null &&
                  !localImagePath.startsWith('http') &&
                  !localImagePath.startsWith('data:') &&
                  File(localImagePath).existsSync())
              ? localImagePath
              : null,
          'backgroundImageUrl': (bgUrl != null && !isInlineBase64) ? bgUrl : null,
          'updatedAt': version,
        });
      }

      for (final entry in pinnedEvents) {
        await WidgetRenderer.renderAndSaveWidget(entry.value, eventId: entry.key);
      }

      if (latestEventData != null) {
        await WidgetRenderer.renderAndSaveWidget(latestEventData, eventId: latestEventId);
      }

      upcoming.sort((a, b) => a.key.compareTo(b.key));
      final upcomingPayload = upcoming.take(4).map((entry) => {
            'id': entry.value['id'],
            'title': entry.value['title'],
            'date': DateFormat('yyyy-MM-dd').format(entry.key),
          }).toList();
      await HomeWidget.saveWidgetData<String>(
        'upcoming_events',
        jsonEncode(upcomingPayload),
      );
      await HomeWidget.updateWidget(androidName: 'EventListWidgetProvider');

      await HomeWidget.saveWidgetData<String>('all_event_ids', allIds.join(','));
      await HomeWidget.saveWidgetData<String>('all_events_data', jsonEncode(eventsForWidget));
      await HomeWidget.saveWidgetData<String>('latest_event_id', latestEventId ?? '');
      await HomeWidget.updateWidget(androidName: 'EventWidgetProvider');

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
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  CollectionReference<Map<String, dynamic>>? get _events {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(userId).collection('events');
  }

  Future<void> _confirmDelete(String id, Map<String, dynamic> data) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete event?'),
        content: Text('Delete "${data['title'] ?? 'this event'}"? You can undo right after.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final collection = _events;
    if (collection == null) return;
    await collection.doc(id).delete();
    await NotificationService().cancelEventReminders(id);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${data['title'] ?? 'Event'}" deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _restoreEvent(data),
        ),
      ),
    );
  }

  Future<void> _restoreEvent(Map<String, dynamic> data) async {
    final collection = _events;
    if (collection == null) return;

    final restored = Map<String, dynamic>.from(data)
      ..remove('createdAt')
      ..remove('updatedAt');
    restored['createdAt'] = FieldValue.serverTimestamp();
    restored['updatedAt'] = FieldValue.serverTimestamp();

    final docRef = collection.doc();
    await docRef.set(restored);

    final date = DateTime.tryParse(restored['date']?.toString() ?? '');
    if (date != null && restored['reminderEnabled'] != false) {
      await NotificationService().scheduleEventReminders(
        eventId: docRef.id,
        title: restored['title'] as String? ?? 'Event',
        eventDate: date,
        recurrence: RecurrenceType.fromName(restored['recurrence']),
        calendarType: CalendarType.fromName(restored['calendarType']),
        hijriMonth: (restored['hijriMonth'] as num?)?.toInt(),
        hijriDay: (restored['hijriDay'] as num?)?.toInt(),
        offsets: ((restored['reminderOffsets'] as List?) ?? const [0])
            .whereType<num>()
            .map((e) => e.toInt())
            .toList(),
        hour: (restored['reminderHour'] as num?)?.toInt() ?? 9,
        minute: (restored['reminderMinute'] as num?)?.toInt() ?? 0,
      );
    }
    _showMessage('Event restored');
  }

  Future<void> _toggleFavorite(String id, Map<String, dynamic> data) async {
    final collection = _events;
    if (collection == null) return;
    // Deliberately do not touch updatedAt: that would force the widget image
    // cache to re-download the same photo just because a star was toggled.
    await collection.doc(id).update({'isFavorite': data['isFavorite'] != true});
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
      ),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          themeMode: widget.themeMode,
          onThemeChanged: widget.onThemeChanged,
        ),
      ),
    );
  }

  TextStyle _buildEventTextStyle(Map<String, dynamic> eventData, {double defaultFontSize = 16.0, Color defaultColor = Colors.black}) {
    final bgUrl = eventData['backgroundImageUrl'] as String?;
    final bool hasImage = bgUrl != null && (bgUrl.startsWith('http') || bgUrl.startsWith('data:') || File(bgUrl).existsSync());
    final fontFamily = eventData['selectedFontFamily'] as String? ?? 'Default';
    final fontSize = (eventData['fontSize'] as num?)?.toDouble() ?? defaultFontSize;
    final fontWeightIndex = eventData['fontWeight'] as int? ?? FontWeight.normal.index;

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

  DateTime _dateOf(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map;
    return DateTime.tryParse((data['date'] ?? '').toString()) ?? DateTime(1970);
  }

  /// Next occurrence used for ordering the Upcoming list. Uses date-only
  /// comparison so an event that is today still counts as upcoming.
  DateTime? _nextDateOf(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final date = DateTime.tryParse(data['date']?.toString() ?? '');
    if (date == null) return null;
    return DateUtilsHelper.nextOccurrence(
      eventDate: date,
      recurrence: RecurrenceType.fromName(data['recurrence']),
      calendarType: CalendarType.fromName(data['calendarType']),
      hijriMonth: (data['hijriMonth'] as num?)?.toInt(),
      hijriDay: (data['hijriDay'] as num?)?.toInt(),
      dateOnly: true,
    );
  }

  List<QueryDocumentSnapshot> _sortEvents(List<QueryDocumentSnapshot> events) {
    final sortedEvents = List<QueryDocumentSnapshot>.from(events);

    // "Upcoming" means nearest date first, regardless of the sort menu.
    if (_filter == EventFilter.upcoming) {
      sortedEvents.sort((a, b) {
        final nextA = _nextDateOf(a);
        final nextB = _nextDateOf(b);
        if (nextA == null && nextB == null) return 0;
        if (nextA == null) return 1;
        if (nextB == null) return -1;
        return nextA.compareTo(nextB);
      });
      return sortedEvents;
    }

    // "Past" is usually most-recent-first, matching the default date order.
    if (_filter == EventFilter.past) {
      sortedEvents.sort((a, b) => _dateOf(b).compareTo(_dateOf(a)));
      return sortedEvents;
    }

    switch (_currentSort) {
      case SortOption.dateNewest:
        sortedEvents.sort((a, b) => _dateOf(b).compareTo(_dateOf(a)));
        break;
      case SortOption.dateOldest:
        sortedEvents.sort((a, b) => _dateOf(a).compareTo(_dateOf(b)));
        break;
      case SortOption.nameAZ:
        sortedEvents.sort((a, b) => ((a.data() as Map)['title'] ?? '').toString().compareTo(((b.data() as Map)['title'] ?? '').toString()));
        break;
      case SortOption.nameZA:
        sortedEvents.sort((a, b) => ((b.data() as Map)['title'] ?? '').toString().compareTo(((a.data() as Map)['title'] ?? '').toString()));
        break;
    }
    return sortedEvents;
  }

  List<QueryDocumentSnapshot> _filterEvents(List<QueryDocumentSnapshot> events) {
    final query = _searchQuery.trim().toLowerCase();
    return events.where((doc) {
      final data = doc.data() as Map<String, dynamic>;

      if (_filter == EventFilter.favorites && data['isFavorite'] != true) {
        return false;
      }

      if (_filter == EventFilter.upcoming || _filter == EventFilter.past) {
        final date = DateTime.tryParse(data['date']?.toString() ?? '');
        if (date == null) return false;
        final next = DateUtilsHelper.nextOccurrence(
          eventDate: date,
          recurrence: RecurrenceType.fromName(data['recurrence']),
          calendarType: CalendarType.fromName(data['calendarType']),
          hijriMonth: (data['hijriMonth'] as num?)?.toInt(),
          hijriDay: (data['hijriDay'] as num?)?.toInt(),
          dateOnly: true,
        );
        final isUpcoming = next != null;
        if (_filter == EventFilter.upcoming && !isUpcoming) return false;
        if (_filter == EventFilter.past && isUpcoming) return false;
      }

      if (query.isNotEmpty) {
        final tags = ((data['tags'] as List?) ?? const []).join(' ');
        final haystack = [
          data['title'],
          data['description'],
          data['location'],
          tags,
        ].where((value) => value != null).join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();
  }

  void _openCreate() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => EventFormPage(
          mode: FormMode.create,
          generateColor: (s) => Colors.blue,
          onEventSaved: _onEventSaved,
          globalBackgroundImageUrl: _globalBackgroundImageUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Event Tracker'),
        actions: [
          PopupMenuButton<SortOption>(
            icon: const Icon(Icons.sort),
            onSelected: (o) => setState(() => _currentSort = o),
            itemBuilder: (c) => const [
              PopupMenuItem(value: SortOption.dateNewest, child: Text('Date (Newest)')),
              PopupMenuItem(value: SortOption.dateOldest, child: Text('Date (Oldest)')),
              PopupMenuItem(value: SortOption.nameAZ, child: Text('Name (A-Z)')),
              PopupMenuItem(value: SortOption.nameZA, child: Text('Name (Z-A)')),
            ],
          ),
          IconButton(icon: const Icon(Icons.brightness_4), onPressed: _showThemeSelector),
          PopupMenuButton<String>(
            itemBuilder: (c) => const [
              PopupMenuItem(value: 'settings', child: Text('Settings')),
              PopupMenuItem(value: 'out', child: Text('Sign Out')),
            ],
            onSelected: (v) {
              if (v == 'settings') {
                _openSettings();
              } else if (v == 'out') {
                FirebaseAuth.instance.signOut();
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (!_notificationsEnabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Material(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.notifications_off_outlined,
                            color: Theme.of(context).colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Notifications are off, so reminders will not appear.',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _enableNotifications,
                            child: const Text('Allow'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search events, tags, notes…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final filter in EventFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_filterLabel(filter)),
                          selected: _filter == filter,
                          onSelected: (_) => setState(() => _filter = filter),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: _eventsStream,
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) {
                      return _EmptyState(
                        icon: Icons.event_available,
                        title: 'No events yet',
                        message: 'Add birthdays, anniversaries and important dates so you never miss them.',
                        actionLabel: 'Add your first event',
                        onAction: _openCreate,
                      );
                    }

                    final visible = _filterEvents(_sortEvents(docs));
                    if (visible.isEmpty) {
                      return _EmptyState(
                        icon: Icons.search_off,
                        title: 'Nothing matches',
                        message: _searchQuery.isEmpty
                            ? 'No events in this filter.'
                            : 'No events match “$_searchQuery”.',
                        actionLabel: 'Clear filters',
                        onAction: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _filter = EventFilter.all;
                          });
                        },
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final data = visible[i].data() as Map<String, dynamic>;
                        final id = visible[i].id;
                        final bgUrl = data['backgroundImageUrl'] as String?;
                        final dateStr = data['date'] as String?;
                        if (dateStr == null) return const SizedBox.shrink();
                        final date = DateTime.tryParse(dateStr);
                        if (date == null) return const SizedBox.shrink();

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
                          onEdit: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (c) => EventFormPage(
                                mode: FormMode.edit,
                                eventId: id,
                                eventData: data,
                                generateColor: (s) => Colors.blue,
                                onEventSaved: _onEventSaved,
                                globalBackgroundImageUrl: _globalBackgroundImageUrl,
                              ),
                            ),
                          ),
                          onDelete: () => _confirmDelete(id, data),
                          onToggleFavorite: () => _toggleFavorite(id, data),
                          buildTextStyle: _buildEventTextStyle,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          Positioned(
            right: _fabPosition.dx,
            bottom: _fabPosition.dy,
            child: GestureDetector(
              onPanUpdate: (d) => setState(
                () => _fabPosition = Offset(
                  (_fabPosition.dx - d.delta.dx).clamp(16.0, size.width - 70),
                  (_fabPosition.dy - d.delta.dy).clamp(16.0, size.height - 150),
                ),
              ),
              child: FloatingActionButton(
                onPressed: _openCreate,
                child: const Icon(Icons.add),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _filterLabel(EventFilter filter) {
    switch (filter) {
      case EventFilter.all:
        return 'All';
      case EventFilter.upcoming:
        return 'Upcoming';
      case EventFilter.past:
        return 'Past';
      case EventFilter.favorites:
        return 'Favorites';
    }
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary.withOpacity(0.6)),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
