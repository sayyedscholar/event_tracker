import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'date_utils.dart';

typedef NotificationTapHandler = void Function(String eventId);

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  /// Set by the UI so a tapped reminder can open the matching event.
  NotificationTapHandler? onNotificationTap;

  /// Payload received when the app was launched from a notification, before
  /// the UI had a chance to install [onNotificationTap].
  String? _pendingPayload;

  Future<void> init() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.local);

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) {
        _handlePayload(notificationResponse.payload);
      },
    );

    try {
      final launchDetails =
          await flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails();
      if ((launchDetails?.didNotificationLaunchApp ?? false) &&
          launchDetails?.notificationResponse?.payload != null) {
        _handlePayload(launchDetails!.notificationResponse!.payload);
      }
    } catch (e) {
      if (kDebugMode) print('Could not read notification launch details: $e');
    }
  }

  void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    if (onNotificationTap != null) {
      onNotificationTap!(payload);
    } else {
      _pendingPayload = payload;
    }
  }

  /// The UI calls this once after startup and whenever it resumes.
  void consumePendingPayload() {
    final payload = _pendingPayload;
    if (payload == null) return;
    _pendingPayload = null;
    onNotificationTap?.call(payload);
  }

  Future<bool> requestPermissions() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation == null) return true;

    var granted = false;
    try {
      // Android 13+ shows the system dialog; on older versions this returns
      // true immediately because notifications are allowed by default.
      granted = await androidImplementation.requestNotificationsPermission() ?? true;
    } catch (e) {
      if (kDebugMode) print('Error requesting notification permission: $e');
    }
    return granted;
  }

  /// Opens the "Alarms & reminders" screen so exact alarms can be enabled.
  Future<bool> requestExactAlarmPermission() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return true;
    try {
      if (await androidImplementation.canScheduleExactNotifications() ?? false) {
        return true;
      }
      await androidImplementation.requestExactAlarmsPermission();
      return await androidImplementation.canScheduleExactNotifications() ?? false;
    } catch (e) {
      if (kDebugMode) print('Error requesting exact alarm permission: $e');
      return false;
    }
  }

  /// Immediately posts a notification on the same channel real reminders use.
  /// Unlike scheduling a few seconds ahead, this cannot be delayed by
  /// exact-alarm / Doze restrictions, so it reliably tests permission and
  /// channel setup. Throws on failure so the UI can show the real reason.
  Future<void> showTestNotification() async {
    await flutterLocalNotificationsPlugin.show(
      999,
      'Event Tracker',
      'Notifications are working! 🎉',
      _notificationDetails,
    );
  }

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'event_reminders',
      'Event Reminders',
      channelDescription: 'Notifications for upcoming events',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    ),
  );

  /// Whether the OS currently lets the app post notifications. Android 13+
  /// can revoke this even after installation, and the user may have turned the
  /// channel off in system settings.
  Future<bool> areNotificationsEnabled() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return true;
    try {
      return await androidImplementation.areNotificationsEnabled() ?? true;
    } catch (e) {
      if (kDebugMode) print('Error checking notification permission: $e');
      return true;
    }
  }

  /// Opens the Android notification settings for this app. Used when the
  /// permission was denied permanently, so no system dialog can appear again.
  Future<void> openNotificationSettings() async {
    try {
      await AppSettings.openAppSettings(type: AppSettingsType.notification);
    } catch (e) {
      if (kDebugMode) print('Error opening notification settings: $e');
    }
  }

  Future<bool> hasExactAlarmPermission() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return true;
    try {
      return await androidImplementation.canScheduleExactNotifications() ?? false;
    } catch (e) {
      if (kDebugMode) print('Error checking exact alarm permission: $e');
      return false;
    }
  }

  /// Deterministic 32-bit FNV-1a hash. [String.hashCode] is not guaranteed to
  /// be stable across Dart versions, which used to make it impossible to
  /// cancel a reminder scheduled by an older build.
  static int stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  static int notificationIdFor(String eventId, int offsetDays) {
    final index = DateUtilsHelper.supportedReminderOffsets.indexOf(offsetDays);
    final safeIndex = index < 0 ? 0 : index;
    // Keep the result below 2^31 so it is a valid Android notification id.
    return (stableHash(eventId) % 30000000) * 64 + safeIndex + 1000;
  }

  Future<void> cancelEventReminders(String eventId) async {
    for (final offset in DateUtilsHelper.supportedReminderOffsets) {
      try {
        await flutterLocalNotificationsPlugin
            .cancel(notificationIdFor(eventId, offset));
      } catch (e) {
        if (kDebugMode) print('Error cancelling reminder for $eventId: $e');
      }
    }
  }

  /// Schedules each selected reminder offset for the next occurrence of the
  /// event. Returns how many notifications were actually scheduled.
  Future<int> scheduleEventReminders({
    required String eventId,
    required String title,
    required DateTime eventDate,
    RecurrenceType recurrence = RecurrenceType.yearly,
    CalendarType calendarType = CalendarType.gregorian,
    int? hijriMonth,
    int? hijriDay,
    required List<int> offsets,
    int hour = 9,
    int minute = 0,
  }) async {
    await cancelEventReminders(eventId);
    if (title.trim().isEmpty) return 0;

    final occurrence = DateUtilsHelper.nextOccurrence(
      eventDate: eventDate,
      recurrence: recurrence,
      calendarType: calendarType,
      hijriMonth: hijriMonth,
      hijriDay: hijriDay,
      hour: hour,
      minute: minute,
    );
    if (occurrence == null) return 0;

    var scheduled = 0;
    final uniqueOffsets = offsets.where(DateUtilsHelper.supportedReminderOffsets.contains).toSet().toList()
      ..sort();
    for (final offset in uniqueOffsets) {
      final reminder = occurrence.subtract(Duration(days: offset));
      if (!reminder.isAfter(DateTime.now().add(const Duration(seconds: 5)))) {
        // This reminder already passed for the current occurrence.
        continue;
      }
      final body = offset == 0
          ? 'Today is $title!'
          : offset == 1
              ? 'Tomorrow is $title!'
              : '$title is in $offset days';
      final ok = await scheduleNotification(
        id: notificationIdFor(eventId, offset),
        title: 'Event Reminder',
        body: body,
        scheduledDate: reminder,
        payload: eventId,
      );
      if (ok) scheduled++;
    }
    return scheduled;
  }

  Future<bool> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
  }) async {
    try {
      if (!scheduledDate.isAfter(DateTime.now().add(const Duration(seconds: 2)))) {
        return false;
      }

      final tzScheduledTime = tz.TZDateTime.from(scheduledDate, tz.local);
      final canExact = await hasExactAlarmPermission();
      final scheduleMode = canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        tzScheduledTime,
        _notificationDetails,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );

      if (kDebugMode) {
        print('Scheduled notification "$title" at $tzScheduledTime');
      }
      return true;
    } catch (e) {
      if (kDebugMode) print('Error scheduling notification: $e');
      return false;
    }
  }

  Future<void> cancelNotification(int id) async {
    await flutterLocalNotificationsPlugin.cancel(id);
  }
}
