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
    // Use local time by default
    tz.setLocalLocation(tz.local);

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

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
      try {
        await androidImplementation.requestExactAlarmsPermission();
      } catch (e) {
        if (kDebugMode) print('Error requesting exact alarm permission: $e');
      }
    }
  }

  Future<bool> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    try {
      final now = DateTime.now();
      DateTime finalSchedule;

      if (scheduledDate.isAfter(now.add(const Duration(seconds: 2)))) {
        finalSchedule = scheduledDate;
      } else {
        finalSchedule = DateTime(
          scheduledDate.year,
          scheduledDate.month,
          scheduledDate.day,
          9, 0,
        );

        if (finalSchedule.isBefore(now)) {
          if (scheduledDate.year == now.year && scheduledDate.month == now.month && scheduledDate.day == now.day) {
            finalSchedule = now.add(const Duration(seconds: 5));
          } else {
            if (kDebugMode) print('Skipping notification for past date: $finalSchedule');
            return false;
          }
        }
      }

      final tzScheduledTime = tz.TZDateTime.from(finalSchedule, tz.local);

      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        tzScheduledTime,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'event_reminders',
            'Event Reminders',
            channelDescription: 'Notifications for upcoming events',
            importance: Importance.max,
            priority: Priority.high,
            showWhen: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      
      if (kDebugMode) {
        print('Scheduled notification for "$title" at $tzScheduledTime');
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
