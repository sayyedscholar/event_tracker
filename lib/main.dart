// pubspec.yaml dependencies:
// flutter:
//   sdk: flutter
// firebase_core: ^2.27.0
// firebase_auth: ^4.17.8
// cloud_firestore: ^4.15.8
// google_sign_in: ^6.2.1
// device_calendar: ^4.3.3
// intl: ^0.19.0
// permission_handler: ^11.3.0
// home_widget: ^0.6.0

// ignore_for_file: deprecated_member_use

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:device_calendar/device_calendar.dart';
import 'package:intl/intl.dart';
import 'package:home_widget/home_widget.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:math';
import 'pages/event_form_page.dart';
import 'utils/widget_renderer.dart';
import 'utils/date_utils.dart';

import 'utils/notification_service.dart';

// Global storage for background image URL from deep links
String? _globalBackgroundImageUrl;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Hide navigation and status bar for immersive experience
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Initialize notifications
  final notificationService = NotificationService();
  await notificationService.init();
  await notificationService.requestPermissions();

  runApp(const EventTrackerApp());
}

@pragma("vm:entry-point")
void backgroundCallback(Uri? uri) async {
  if (uri != null && uri.host == 'openapp') {
    // Extract query parameters from the URI
    final bgImageUrl = uri.queryParameters['bgImage'];
    if (bgImageUrl != null && bgImageUrl.isNotEmpty) {
      _globalBackgroundImageUrl = bgImageUrl;
      if (kDebugMode) {
        print('Background image URL received: $bgImageUrl');
      }
    }
    // Handle widget tap
  }
}

class EventTrackerApp extends StatefulWidget {
  const EventTrackerApp({super.key});

  @override
  State<EventTrackerApp> createState() => _EventTrackerAppState();
}

class _EventTrackerAppState extends State<EventTrackerApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _setThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Event Tracker - Age Calculator',
      themeMode: _themeMode,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: _EventTrackerAppHome(onThemeChanged: _setThemeMode),
    );
  }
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
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) {
          return EventTrackerHome(onThemeChanged: onThemeChanged);
        }
        return const LoginScreen();
      },
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox();
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoading = false;

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      // Sign out first to clear any cached credentials
      await GoogleSignIn().signOut();

      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      if (kDebugMode) print('Sign in error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in failed. Please try again.')),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade400, Colors.purple.shade400],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.event_available, size: 100, color: Colors.white),
              const SizedBox(height: 24),
              const Text(
                'Event Tracker',
                style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
              const SizedBox(height: 8),
              const Text(
                'Track events across all your devices',
                style: TextStyle(fontSize: 16, color: Colors.white70),
              ),
              const SizedBox(height: 48),
              _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : ElevatedButton.icon(
                      onPressed: _signInWithGoogle,
                      icon: const Icon(Icons.login),
                      label: const Text('Sign in with Google'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 32, vertical: 16),
                        textStyle: const TextStyle(fontSize: 18),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class EventTrackerHome extends StatefulWidget {
  final Function(ThemeMode) onThemeChanged;

  const EventTrackerHome({super.key, required this.onThemeChanged});

  @override
  State<EventTrackerHome> createState() => _EventTrackerHomeState();
}

class _EventTrackerHomeState extends State<EventTrackerHome> {
  final DeviceCalendarPlugin _deviceCalendarPlugin = DeviceCalendarPlugin();
  final String _selectedWidgetType = 'recent';
  final Set<String> _selectedEvents = {};
  bool _isSelectionMode = false;
  Offset _fabPosition = const Offset(16, 16); // From bottom right

  @override
  void initState() {
    super.initState();
    HomeWidget.setAppGroupId('group.event_tracker');
    HomeWidget.registerInteractivityCallback(backgroundCallback);
    _updateWidget();
    _requestNotificationPermission();
  }

  Future<void> _requestNotificationPermission() async {
    final status = await Permission.notification.status;
    if (status.isDenied) {
      await Permission.notification.request();
    }
  }

  Color _generateColorFromText(String text) {
    int hash = text.hashCode.abs();
    Random random = Random(hash);
    return Color.fromARGB(
      76, // Alpha ~30% (255 * 0.3)
      random.nextInt(200) + 55,
      random.nextInt(200) + 55,
      random.nextInt(200) + 55,
    );
  }

  /// Show birth date and next occurrence for a combined birthday event
  void _showEventOccurrences(Map<String, dynamic> eventData) {
    final title = eventData['title'] ?? 'Event';
    final actualDateStr = eventData['actualDate'] as String?;

    if (actualDateStr == null) return;

    try {
      final actualDate = DateTime.parse(actualDateStr);
      final birthInfo = _calculateBirthInfo(actualDate);

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Birth Date',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('dd-MM-yyyy (EEEE)').format(actualDate),
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Time Since Birth',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    birthInfo['since']!,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Time Until Next Birthday',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    birthInfo['until']!,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Current Age',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${birthInfo['age']} years',
                    style: const TextStyle(fontSize: 16),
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
    } catch (e) {
      if (kDebugMode) print('Error showing event occurrences: $e');
    }
  }

  /// Build widgets for birthday info display in list
  List<Widget> _buildBirthdayInfoWidgets(Map<String, dynamic> eventData) {
    final actualDateStr = eventData['actualDate'] as String?;
    if (actualDateStr == null) return [];

    try {
      final actualDate = DateTime.parse(actualDateStr);
      final birthInfo = _calculateBirthInfo(actualDate);

      return [
        Text(
          'Since: ${birthInfo['since']}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Colors.green,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Until: ${birthInfo['until']}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Colors.blue,
          ),
        ),
      ];
    } catch (e) {
      return [];
    }
  }

  /// Build TextStyle from event data to apply custom fonts
  TextStyle _buildEventTextStyle(Map<String, dynamic> eventData,
      {double defaultFontSize = 16.0, Color defaultColor = Colors.black}) {
    final hasBackground = eventData['backgroundImageUrl'] != null;

    // Try both field names for backwards compatibility
    final fontFamily = eventData['selectedFontFamily'] as String? ??
        eventData['fontFamily'] as String?;
    final fontSize =
        (eventData['fontSize'] as num?)?.toDouble() ?? defaultFontSize;
    final fontWeightIndex =
        eventData['fontWeight'] as int? ?? FontWeight.normal.index;

    // Debug: Print available fields
    if (kDebugMode) {
      if (fontFamily != null && fontFamily != 'Default') {
        print(
            'DEBUG: Applying font - Family: $fontFamily, Size: $fontSize, Weight: $fontWeightIndex');
      }
    }

    // Safely convert index to FontWeight
    FontWeight fontWeight = FontWeight.values[
        fontWeightIndex < FontWeight.values.length ? fontWeightIndex : 4];

    // Create base TextStyle
    TextStyle baseStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: hasBackground ? Colors.white : defaultColor,
      shadows: hasBackground
          ? [
              const Shadow(
                offset: Offset(1, 1),
                blurRadius: 3.0,
                color: Colors.black,
              ),
            ]
          : null,
    );

    // Apply Google Font if selected
    if (fontFamily != null && fontFamily != 'Default') {
      try {
        switch (fontFamily) {
          case 'Pacifico':
            if (kDebugMode) print('âœ“ Applying Pacifico font');
            return GoogleFonts.pacifico(textStyle: baseStyle);
          case 'Lobster':
            if (kDebugMode) print('âœ“ Applying Lobster font');
            return GoogleFonts.lobster(textStyle: baseStyle);
          case 'Dancing Script':
            if (kDebugMode) print('âœ“ Applying Dancing Script font');
            return GoogleFonts.dancingScript(textStyle: baseStyle);
          case 'Permanent Marker':
            if (kDebugMode) print('âœ“ Applying Permanent Marker font');
            return GoogleFonts.permanentMarker(textStyle: baseStyle);
          case 'Bonbon':
            if (kDebugMode) print('âœ“ Applying Bonbon font');
            return GoogleFonts.bonbon(textStyle: baseStyle);
          case 'Caveat':
            if (kDebugMode) print('âœ“ Applying Caveat font');
            return GoogleFonts.caveat(textStyle: baseStyle);
          case 'Great Vibes':
            if (kDebugMode) print('âœ“ Applying Great Vibes font');
            return GoogleFonts.greatVibes(textStyle: baseStyle);
          case 'Playfair Display':
            if (kDebugMode) print('âœ“ Applying Playfair Display font');
            return GoogleFonts.playfairDisplay(textStyle: baseStyle);
          case 'Indie Flower':
            if (kDebugMode) print('âœ“ Applying Indie Flower font');
            return GoogleFonts.indieFlower(textStyle: baseStyle);
          case 'Fredoka One':
            if (kDebugMode) print('âœ“ Applying Fredoka One font');
            return GoogleFonts.fredoka(textStyle: baseStyle);
          case 'Honk':
            if (kDebugMode) print('âœ“ Applying Honk font');
            return GoogleFonts.honk(textStyle: baseStyle);
          case 'Roboto':
            if (kDebugMode) print('âœ“ Applying Roboto font');
            return GoogleFonts.roboto(textStyle: baseStyle);
          case 'Open Sans':
            if (kDebugMode) print('âœ“ Applying Open Sans font');
            return GoogleFonts.openSans(textStyle: baseStyle);
          case 'Lato':
            if (kDebugMode) print('âœ“ Applying Lato font');
            return GoogleFonts.lato(textStyle: baseStyle);
          case 'Raleway':
            if (kDebugMode) print('âœ“ Applying Raleway font');
            return GoogleFonts.raleway(textStyle: baseStyle);
          case 'Montserrat':
            if (kDebugMode) print('âœ“ Applying Montserrat font');
            return GoogleFonts.montserrat(textStyle: baseStyle);
          case 'Poppins':
            if (kDebugMode) print('âœ“ Applying Poppins font');
            return GoogleFonts.poppins(textStyle: baseStyle);
          case 'Ubuntu':
            if (kDebugMode) print('âœ“ Applying Ubuntu font');
            return GoogleFonts.ubuntu(textStyle: baseStyle);
          case 'Quicksand':
            if (kDebugMode) print('âœ“ Applying Quicksand font');
            return GoogleFonts.quicksand(textStyle: baseStyle);
          case 'Oswald':
            if (kDebugMode) print('âœ“ Applying Oswald font');
            return GoogleFonts.oswald(textStyle: baseStyle);
          case 'Bebas Neue':
            if (kDebugMode) print('âœ“ Applying Bebas Neue font');
            return GoogleFonts.bebasNeue(textStyle: baseStyle);
          case 'Bitter':
            if (kDebugMode) print('âœ“ Applying Bitter font');
            return GoogleFonts.bitter(textStyle: baseStyle);
          case 'Cormorant Garamond':
            if (kDebugMode) print('âœ“ Applying Cormorant Garamond font');
            return GoogleFonts.cormorantGaramond(textStyle: baseStyle);
          case 'EB Garamond':
            if (kDebugMode) print('âœ“ Applying EB Garamond font');
            return GoogleFonts.ebGaramond(textStyle: baseStyle);
          case 'Cinzel':
            if (kDebugMode) print('âœ“ Applying Cinzel font');
            return GoogleFonts.cinzel(textStyle: baseStyle);
          case 'Righteous':
            if (kDebugMode) print('âœ“ Applying Righteous font');
            return GoogleFonts.righteous(textStyle: baseStyle);
          case 'Bangers':
            if (kDebugMode) print('âœ“ Applying Bangers font');
            return GoogleFonts.bangers(textStyle: baseStyle);
          case 'Fredoka':
            if (kDebugMode) print('âœ“ Applying Fredoka font');
            return GoogleFonts.fredoka(textStyle: baseStyle);
          case 'Varela Round':
            if (kDebugMode) print('âœ“ Applying Varela Round font');
            return GoogleFonts.varelaRound(textStyle: baseStyle);
          case 'Allura':
            if (kDebugMode) print('âœ“ Applying Allura font');
            return GoogleFonts.allura(textStyle: baseStyle);
          case 'Arizonia':
            if (kDebugMode) print('âœ“ Applying Arizonia font');
            return GoogleFonts.arizonia(textStyle: baseStyle);
          case 'Cookie':
            if (kDebugMode) print('âœ“ Applying Cookie font');
            return GoogleFonts.cookie(textStyle: baseStyle);
          case 'Damion':
            if (kDebugMode) print('âœ“ Applying Damion font');
            return GoogleFonts.damion(textStyle: baseStyle);
          case 'Satisfy':
            if (kDebugMode) print('âœ“ Applying Satisfy font');
            return GoogleFonts.satisfy(textStyle: baseStyle);
          case 'Parisienne':
            if (kDebugMode) print('âœ“ Applying Parisienne font');
            return GoogleFonts.parisienne(textStyle: baseStyle);
          case 'Tangerine':
            if (kDebugMode) print('âœ“ Applying Tangerine font');
            return GoogleFonts.tangerine(textStyle: baseStyle);
          case 'Gloria Hallelujah':
            if (kDebugMode) print('âœ“ Applying Gloria Hallelujah font');
            return GoogleFonts.gloriaHallelujah(textStyle: baseStyle);
          case 'Handlee':
            if (kDebugMode) print('âœ“ Applying Handlee font');
            return GoogleFonts.handlee(textStyle: baseStyle);
          case 'Chewy':
            if (kDebugMode) print('âœ“ Applying Chewy font');
            return GoogleFonts.chewy(textStyle: baseStyle);
          case 'Comfortaa':
            if (kDebugMode) print('âœ“ Applying Comfortaa font');
            return GoogleFonts.comfortaa(textStyle: baseStyle);
          case 'Baloo 2':
            if (kDebugMode) print('âœ“ Applying Baloo 2 font');
            return GoogleFonts.baloo2(textStyle: baseStyle);
          case 'Exo':
            if (kDebugMode) print('âœ“ Applying Exo font');
            return GoogleFonts.exo(textStyle: baseStyle);
          case 'Space Mono':
            if (kDebugMode) print('âœ“ Applying Space Mono font');
            return GoogleFonts.spaceMono(textStyle: baseStyle);
          case 'Inconsolata':
            if (kDebugMode) print('âœ“ Applying Inconsolata font');
            return GoogleFonts.inconsolata(textStyle: baseStyle);
          case 'DM Sans':
            if (kDebugMode) print('âœ“ Applying DM Sans font');
            return GoogleFonts.dmSans(textStyle: baseStyle);
          case 'Inter':
            if (kDebugMode) print('âœ“ Applying Inter font');
            return GoogleFonts.inter(textStyle: baseStyle);
          case 'IBM Plex Sans':
            if (kDebugMode) print('âœ“ Applying IBM Plex Sans font');
            return GoogleFonts.ibmPlexSans(textStyle: baseStyle);
          case 'Garamond':
            if (kDebugMode) print('âœ“ Applying Garamond font');
            return GoogleFonts.crimsonText(textStyle: baseStyle);
          case 'Lora':
            if (kDebugMode) print('âœ“ Applying Lora font');
            return GoogleFonts.lora(textStyle: baseStyle);
          case 'Merriweather':
            if (kDebugMode) print('âœ“ Applying Merriweather font');
            return GoogleFonts.merriweather(textStyle: baseStyle);
          default:
            if (kDebugMode) print('Font family not recognized: $fontFamily');
            return baseStyle;
        }
      } catch (e) {
        if (kDebugMode) print('Font loading error: $e');
        return baseStyle;
      }
    }

    return baseStyle;
  }

  Future<void> _importFromCalendar() async {
    try {
      final permissionsGranted =
          await _deviceCalendarPlugin.requestPermissions();
      if (!permissionsGranted.isSuccess ||
          !(permissionsGranted.data ?? false)) {
        _showMessage('Calendar permission denied');
        return;
      }

      final result = await _deviceCalendarPlugin.retrieveCalendars();
      final calendars = result.data;

      if (calendars == null || calendars.isEmpty) {
        _showMessage('No calendars found');
        return;
      }

      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) return;

      final eventsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('events');

      final now = DateTime.now();
      final startDate = DateTime(1900, 1, 1); // Very far back
      final endDate = now.add(const Duration(days: 3650)); // 10 years future

      int importedCount = 0;

      // Process ALL calendars, not just birthday ones
      for (var calendar in calendars) {
        if (kDebugMode) print('Processing calendar: ${calendar.name}');

        final eventsResult = await _deviceCalendarPlugin.retrieveEvents(
          calendar.id,
          RetrieveEventsParams(startDate: startDate, endDate: endDate),
        );

        final events = eventsResult.data ?? [];
        if (kDebugMode) {
          print('Found ${events.length} events in ${calendar.name}');
        }

        // Track unique events by title to avoid duplicates
        final Map<String, List<DateTime>> eventsByTitle = {};

        // First pass: collect all birthday/anniversary events grouped by title
        for (var event in events) {
          if (event.start == null) continue;

          final title = event.title ?? 'Untitled';
          final titleLower = title.toLowerCase();

          // Check if event contains birthday or anniversary keywords
          final isBirthdayEvent = titleLower.contains('birthday') ||
              titleLower.contains('birth') ||
              titleLower.contains('bday') ||
              titleLower.contains('b-day');

          final isAnniversaryEvent = titleLower.contains('anniversary') ||
              titleLower.contains('anniversaries');

          if (!isBirthdayEvent && !isAnniversaryEvent) {
            continue; // Skip non-birthday/anniversary events
          }

          final eventDate = event.start!;

          // Group all dates by title
          if (!eventsByTitle.containsKey(title)) {
            eventsByTitle[title] = [];
          }
          eventsByTitle[title]!.add(eventDate);
        }

        // Second pass: import only events with MULTIPLE entries (keep latest date)
        for (var entry in eventsByTitle.entries) {
          final title = entry.key;
          final dates = entry.value;

          // Skip if only single entry (unknown actual date)
          if (dates.length < 2) {
            if (kDebugMode) {
              print(
                  'Skipping single-date event: $title (actual date unknown, skipped)');
            }
            continue;
          }

          // Sort and keep only the EARLIEST date (actual birth date)
          dates.sort();
          final earliestDate = dates.first; // Earliest date (actual birth)

          if (kDebugMode) {
            print('=== DEBUG: Processing "$title" ===');
            print('Found ${dates.length} entries for "$title"');
            for (var i = 0; i < dates.length; i++) {
              print(
                  '  Entry ${i + 1}: ${DateFormat('dd-MM-yyyy').format(dates[i])}');
            }
            print(
                'EARLIEST (Actual Birth): ${DateFormat('dd-MM-yyyy').format(earliestDate)}');
            print('===================================');
            print(
                'Importing: $title from ${DateFormat('dd-MM-yyyy').format(earliestDate)} (found ${dates.length} entries, keeping earliest/actual)');
          }

          // Create unique ID based on title (not date)
          final eventId = 'combined_${calendar.id}_${title.hashCode.abs()}';

          final docSnapshot = await eventsCollection.doc(eventId).get();

          if (!docSnapshot.exists) {
            // Calculate next occurrence from earliest date (actual birth)
            final nextOccurrence =
                DateTime(now.year, earliestDate.month, earliestDate.day);
            final nextDate = nextOccurrence.isBefore(now) ||
                    nextOccurrence.isAtSameMomentAs(now)
                ? DateTime(now.year + 1, earliestDate.month, earliestDate.day)
                : nextOccurrence;

            // Save as single combined event with earliest date (actual birth date)
            await eventsCollection.doc(eventId).set({
              'title': title,
              'actualDate': earliestDate
                  .toIso8601String(), // Earliest date (actual birth)
              'date': earliestDate
                  .toIso8601String(), // Show actual birth date in main list
              'nextDate': nextDate.toIso8601String(), // Next occurrence
              'description': '',
              'backgroundColor': _generateColorFromText(title).toARGB32(),
              'isFromCalendar': true,
              'isCombined': true,
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
        }
      }

      if (importedCount == 0) {
        _showMessage('No birthdays or anniversaries found in calendars');
      } else {
        _showMessage('Imported $importedCount birthdays/anniversaries');
      }
      await _updateWidget();
    } catch (e) {
      if (kDebugMode) print('Import error: $e');
      _showMessage('Error importing calendar: ${e.toString()}');
    }
  }

  void _addCustomEvent() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EventFormPage(
          mode: FormMode.create,
          generateColor: _generateColorFromText,
          onEventSaved: _updateWidget,
          globalBackgroundImageUrl: _globalBackgroundImageUrl,
        ),
      ),
    );
  }

  void _editEvent(String eventId, Map<String, dynamic> eventData) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EventFormPage(
          mode: FormMode.edit,
          generateColor: _generateColorFromText,
          onEventSaved: _updateWidget,
          eventId: eventId,
          eventData: eventData,
          globalBackgroundImageUrl: _globalBackgroundImageUrl,
        ),
      ),
    );
  }

  Future<void> _deleteEvent(String eventId) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .doc(eventId)
        .delete();

    await _updateWidget();
  }

  Future<void> _clearAllImportedEvents() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Imported Events'),
        content: const Text(
          'This will delete all events imported from calendar. Custom events will be kept. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .where('isFromCalendar', isEqualTo: true)
        .get();

    for (var doc in snapshot.docs) {
      await doc.reference.delete();
    }

    _showMessage('Cleared all imported events');
    await _updateWidget();
  }

  void _testNotification() async {
    final notificationService = NotificationService();
    // Use a slightly future time to avoid immediate skip on some emulators
    final scheduledTime = DateTime.now().add(const Duration(seconds: 10));
    
    final success = await notificationService.scheduleNotification(
      id: 999,
      title: '🔔 Test Notification',
      body: 'Verified! Notifications are working on this device.',
      scheduledDate: scheduledTime,
    );
    
    if (mounted) {
      if (success) {
        _showMessage('Test notification scheduled for 10s from now');
      } else {
        _showMessage('Failed to schedule notification. Check permissions.');
      }
    }
  }

  String _calculateTimeSince(DateTime eventDate) {
    return DateUtilsHelper.formatTimeDiff(eventDate);
  }

  /// Calculate age and time until next birthday for birth events
  Map<String, String> _calculateBirthInfo(DateTime birthDate) {
    return DateUtilsHelper.calculateBirthInfo(birthDate);
  }

  void _showThemeSelector() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('System (Default)'),
              leading: const Icon(Icons.brightness_auto),
              onTap: () {
                Navigator.pop(dialogContext);
                setState(() {});
                widget.onThemeChanged(ThemeMode.system);
                _showMessage('Theme set to System');
              },
            ),
            ListTile(
              title: const Text('Light'),
              leading: const Icon(Icons.brightness_7),
              onTap: () {
                Navigator.pop(dialogContext);
                setState(() {});
                widget.onThemeChanged(ThemeMode.light);
                _showMessage('Theme set to Light');
              },
            ),
            ListTile(
              title: const Text('Dark'),
              leading: const Icon(Icons.brightness_3),
              onTap: () {
                Navigator.pop(dialogContext);
                setState(() {});
                widget.onThemeChanged(ThemeMode.dark);
                _showMessage('Theme set to Dark');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _signOut() async {
    await GoogleSignIn().signOut();
    await FirebaseAuth.instance.signOut();
  }

  Future<void> _processAndRenderWidget(Map<String, dynamic> eventData) async {
    await WidgetRenderer.renderAndSaveWidget(
      context,
      eventData,
      globalBackgroundImageUrl: _globalBackgroundImageUrl,
    );
  }

  Future<void> _updateWidget() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    try {
      QuerySnapshot snapshot;

      if (_selectedWidgetType == 'recent') {
        snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('events')
            .orderBy('date', descending: true)
            .limit(1)
            .get();
      } else {
        snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('events')
            .where('date', isGreaterThan: DateTime.now().toIso8601String())
            .orderBy('date')
            .limit(1)
            .get();
      }

      await HomeWidget.saveWidgetData<String>(
          'widget_type', _selectedWidgetType);

      if (snapshot.docs.isNotEmpty) {
        final eventData = snapshot.docs.first.data() as Map<String, dynamic>;
        await _processAndRenderWidget(eventData);
      } else {
        await _processAndRenderWidget({
          'title': 'No Events',
          'timeInfo': 'Add an event to get started',
          'backgroundColor': 0xFF9E9E9E, // Grey
        });
      }
    } catch (e) {
      if (kDebugMode) print('Error updating widget: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return const Scaffold(body: Center(child: Text('Not authenticated')));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Event Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.brightness_4),
            onPressed: _showThemeSelector,
            tooltip: 'Theme',
          ),
          PopupMenuButton(
            itemBuilder: (context) => [
              const PopupMenuItem(
                  value: 'import', child: Text('Import Calendar')),
              const PopupMenuItem(
                  value: 'clear', child: Text('Clear Imported')),
              const PopupMenuItem(
                  value: 'test_notif', child: Text('Test Notification')),
              const PopupMenuItem(value: 'signout', child: Text('Sign Out')),
            ],
            onSelected: (value) async {
              if (value == 'import') {
                await _importFromCalendar();
              } else if (value == 'clear') {
                await _clearAllImportedEvents();
              } else if (value == 'test_notif') {
                _testNotification();
              } else if (value == 'signout') {
                await _signOut();
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .collection('events')
                .orderBy('date', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final events = snapshot.data?.docs ?? [];

              if (events.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.event_note, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text(
                        'No events tracked yet',
                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _importFromCalendar,
                        icon: const Icon(Icons.calendar_today),
                        label: const Text('Import from Calendar'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _addCustomEvent,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Custom Event'),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final eventDoc = events[index];
                  final eventData = eventDoc.data() as Map<String, dynamic>;
                  final eventId = eventDoc.id;
                  final title = eventData['title'] ?? 'Untitled';
                  final dateStr = eventData['date'];
                  final date = DateTime.parse(dateStr);
                  final description = eventData['description'];
                  final bgColor =
                      Color(eventData['backgroundColor'] ?? 0xFF2196F3);
                  final isSelected = _selectedEvents.contains(eventId);
                  final backgroundImageUrl = eventData['backgroundImageUrl'];

                  return Card(
                      color: isSelected
                          ? Colors.blue.shade100
                          : (backgroundImageUrl != null
                              ? Colors.transparent
                              : bgColor),
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          color: bgColor,
                          child: Stack(
                            children: [
                              if (backgroundImageUrl != null)
                                Positioned.fill(
                                  child: Image.network(
                                    backgroundImageUrl,
                                    fit: BoxFit.cover,
                                    frameBuilder: (context, child, frame,
                                        wasSynchronouslyLoaded) {
                                      if (wasSynchronouslyLoaded) return child;
                                      return AnimatedOpacity(
                                        opacity: frame == null ? 0 : 1,
                                        duration:
                                            const Duration(milliseconds: 300),
                                        curve: Curves.easeOut,
                                        child: child,
                                      );
                                    },
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(color: bgColor);
                                    },
                                  ),
                                ),
                              if (backgroundImageUrl != null)
                                Positioned.fill(
                                  child: Container(
                                    color: Colors.black.withValues(alpha: 0.4),
                                  ),
                                ),
                              ListTile(
                                leading: _isSelectionMode
                                    ? Checkbox(
                                        value: isSelected,
                                        onChanged: (value) {
                                          setState(() {
                                            if (value == true) {
                                              _selectedEvents.add(eventId);
                                            } else {
                                              _selectedEvents.remove(eventId);
                                            }
                                          });
                                        },
                                      )
                                    : null,
                                title: Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _buildEventTextStyle(eventData,
                                          defaultFontSize: 16.0,
                                          defaultColor: Colors.black)
                                      .copyWith(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('dd-MM-yyyy').format(date),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: eventData[
                                                    'backgroundImageUrl'] !=
                                                null
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (eventData['isCombined'] == true)
                                      ..._buildBirthdayInfoWidgets(eventData)
                                    else
                                      Text(
                                        _calculateTimeSince(date),
                                        style: _buildEventTextStyle(eventData,
                                                defaultFontSize: 14.0,
                                                defaultColor: Colors.black)
                                            .copyWith(
                                                fontWeight: FontWeight.w500),
                                      ),
                                    if (description != null &&
                                        description.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          description,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: eventData[
                                                        'backgroundImageUrl'] !=
                                                    null
                                                ? Colors.white70
                                                : Colors.black87,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: _isSelectionMode
                                    ? null
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          PopupMenuButton(
                                            itemBuilder: (context) => [
                                              const PopupMenuItem(
                                                value: 'edit',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.edit),
                                                    SizedBox(width: 8),
                                                    Text('Edit'),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.delete,
                                                        color: Colors.red),
                                                    SizedBox(width: 8),
                                                    Text('Delete'),
                                                  ],
                                                ),
                                              ),
                                            ],
                                            onSelected: (value) {
                                              if (value == 'edit') {
                                                _editEvent(eventId, eventData);
                                              } else if (value == 'delete') {
                                                _deleteEvent(eventId);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                onTap: _isSelectionMode
                                    ? () {
                                        setState(() {
                                          if (isSelected) {
                                            _selectedEvents.remove(eventId);
                                          } else {
                                            _selectedEvents.add(eventId);
                                          }
                                        });
                                      }
                                    : () {
                                        // Show all occurrences if combined birthday event
                                        if (eventData['isCombined'] == true) {
                                          _showEventOccurrences(eventData);
                                        }
                                      },
                                onLongPress: () {
                                  setState(() {
                                    _isSelectionMode = true;
                                    _selectedEvents.add(eventId);
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                },
              );
            },
          ),
          if (!_isSelectionMode)
            Positioned(
              right: _fabPosition.dx,
              bottom: _fabPosition.dy,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _fabPosition = Offset(
                      (_fabPosition.dx - details.delta.dx)
                          .clamp(16.0, size.width - 70),
                      (_fabPosition.dy - details.delta.dy)
                          .clamp(16.0, size.height - 150),
                    );
                  });
                },
                child: FloatingActionButton(
                  onPressed: _addCustomEvent,
                  child: const Icon(Icons.add),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ImportFilters {
  final List<String> includeKeywords;
  final List<String> skipKeywords;
  final bool allDayOnly;
  final bool birthdayMode;
  final bool onlyBirthdays;
  final DateTime? startDate;
  final DateTime? endDate;

  ImportFilters({
    this.includeKeywords = const [],
    this.skipKeywords = const [],
    this.allDayOnly = false,
    this.birthdayMode = false,
    this.onlyBirthdays = false,
    this.startDate,
    this.endDate,
  });
}

class CalendarImportDialog extends StatefulWidget {
  final List<Calendar> calendars;
  final Function(List<Calendar>, ImportFilters) onImport;

  const CalendarImportDialog({
    super.key,
    required this.calendars,
    required this.onImport,
  });

  @override
  State<CalendarImportDialog> createState() => _CalendarImportDialogState();
}

class _CalendarImportDialogState extends State<CalendarImportDialog> {
  final Set<String> _selectedCalendars = {};
  final _includeController = TextEditingController();
  final _skipController = TextEditingController();
  bool _allDayOnly = false;
  bool _birthdayMode = true;
  bool _onlyBirthdays = true;

  @override
  void initState() {
    super.initState();
    for (var cal in widget.calendars) {
      final name = cal.name?.toLowerCase() ?? '';
      if (name.contains('birthday') || name.contains('birth')) {
        _selectedCalendars.add(cal.id!);
      }
    }
    _skipController.text = 'meeting, reminder, task, holiday';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import from Calendar'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select Calendars:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...widget.calendars.map((calendar) {
              final displayName = calendar.name ??
                  calendar.id ??
                  'Calendar ${widget.calendars.indexOf(calendar) + 1}';
              return CheckboxListTile(
                title: Text(displayName),
                value: _selectedCalendars.contains(calendar.id),
                onChanged: (value) {
                  setState(() {
                    if (value == true) {
                      _selectedCalendars.add(calendar.id!);
                    } else {
                      _selectedCalendars.remove(calendar.id);
                    }
                  });
                },
              );
            }),
            const Divider(),
            const SizedBox(height: 8),
            const Text('Filters:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: _includeController,
              decoration: const InputDecoration(
                labelText: 'Include keywords (comma separated)',
                hintText: 'birthday, anniversary',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _skipController,
              decoration: const InputDecoration(
                labelText: 'Skip keywords (comma separated)',
                hintText: 'meeting, reminder',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              title: const Text('Only birthdays'),
              subtitle:
                  const Text('Import only events with "birthday" in title'),
              value: _onlyBirthdays,
              onChanged: (value) =>
                  setState(() => _onlyBirthdays = value ?? false),
            ),
            CheckboxListTile(
              title: const Text('All-day events only'),
              value: _allDayOnly,
              onChanged: (value) =>
                  setState(() => _allDayOnly = value ?? false),
            ),
            CheckboxListTile(
              title: const Text('Birthday mode'),
              subtitle: const Text('Create both past and upcoming entries'),
              value: _birthdayMode,
              onChanged: (value) =>
                  setState(() => _birthdayMode = value ?? false),
            ),
            const SizedBox(height: 8),
            const Text(
              'Note: Import range is 1 year past and 2 years future',
              style: TextStyle(fontSize: 12, color: Colors.grey),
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
            final selected = widget.calendars
                .where((c) => _selectedCalendars.contains(c.id))
                .toList();

            final includeKeywords = _includeController.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();

            final skipKeywords = _skipController.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();

            final filters = ImportFilters(
              includeKeywords: includeKeywords,
              skipKeywords: skipKeywords,
              allDayOnly: _allDayOnly,
              birthdayMode: _birthdayMode,
              onlyBirthdays: _onlyBirthdays,
            );

            Navigator.pop(context);
            widget.onImport(selected, filters);
          },
          child: const Text('Import'),
        ),
      ],
    );
  }
}
