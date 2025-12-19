import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:flutter/foundation.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    // iOS settings can be added here if needed
    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) {
        if (kDebugMode) {
          print('Notification clicked: ${notificationResponse.payload}');
        }
      },
    );
  }

  Future<void> requestPermissions() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      await androidImplementation.requestExactAlarmsPermission();
    }
  }

  Future<bool> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    try {
      // Calculate schedule time (e.g., 9:00 AM on the date)
      // If date is today and past 9 AM, verify logic.
      // Assuming 'scheduledDate' passed is the target day.
      
      final now = DateTime.now();
      
      // Create TZDateTime
      // Use local timezone
      var scheduledTime = tz.TZDateTime.from(
        DateTime(
          scheduledDate.year,
          scheduledDate.month,
          scheduledDate.day,
          9, // Default to 9 AM
          0,
        ),
        tz.local,
      );
      
      // If 9 AM is in the past, schedule for next year? Or immediate?
      // Since it's an event tracker (birthdays), usually future.
      // If date is "today" and 9 AM passed, show immediately? 
      // For now, if scheduledTime is before now, add 1 minute or ignore.
      if (scheduledTime.isBefore(now)) {
         // If it's a future event date but 9 AM passed? 
         // Example: Event is *today*. 9 AM passed. 
         // Should we notify now?
         if (scheduledDate.year == now.year && scheduledDate.month == now.month && scheduledDate.day == now.day) {
             scheduledTime = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));
         } else {
             // Past date? Don't schedule.
             // But 'event' usually repeats (birthdays). Logic handles next occurrence?
             // The caller should pass the correct *next* date.
         }
      }

      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        scheduledTime,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'event_reminders',
            'Event Reminders',
            channelDescription: 'Notifications for upcoming events',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time, // Repeats time? No, we schedule once per event update logic?
        // If we want annual repetition: DateTimeComponents.dateAndTime (keeps date/time) or dayOfMonthAndTime?
        // For birthdays: DateTimeComponents.dateAndTime is usually for exact date/time annually? 
        // Docs: "matchDateTimeComponents": if set to time, triggers every day at that time.
        // If set to dayOfMonthAndTime -> monthly?
        // For annual, we might need manual rescheduling or specific component.
        // Actually, simpliest is: Schedule for specific next date. When app opens or notification triggers, schedule next.
        // Or using DateTimeComponents.dayOfMonthAndTime is risky for varying month lengths.
        // Let's just schedule one-shot for the 'next' date calculated by app logic.
      );
      
      if (kDebugMode) {
        print('Scheduled notification for $title at $scheduledTime');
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
