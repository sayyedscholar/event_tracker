import 'package:event_tracker/utils/date_utils.dart';
import 'package:event_tracker/utils/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatTimeDiff', () {
    test('reports today for the current date', () {
      expect(DateUtilsHelper.formatTimeDiff(DateTime.now()), 'Today');
    });

    test('reports years ago for a past date', () {
      final past = DateTime.now().subtract(const Duration(days: 400));
      expect(DateUtilsHelper.formatTimeDiff(past), contains('ago'));
    });
  });

  group('nextOccurrence', () {
    test('weekly returns the next matching weekday in the future', () {
      final from = DateTime(2026, 12, 11, 10); // Friday
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(2020, 1, 6), // Monday
        recurrence: RecurrenceType.weekly,
        from: from,
      );
      expect(result, isNotNull);
      expect(result!.weekday, DateTime.monday);
      expect(result.isAfter(from), isTrue);
    });

    test('monthly clamps to the last day of short months', () {
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(2020, 1, 31),
        recurrence: RecurrenceType.monthly,
        from: DateTime(2026, 2, 1, 10),
      );
      expect(result, isNotNull);
      expect(result!.month, 2);
      expect(result.day, 28); // 2026 is not a leap year
    });

    test('one-time events in the past have no next occurrence', () {
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(2020, 5, 1),
        recurrence: RecurrenceType.none,
        from: DateTime(2026, 12, 11),
      );
      expect(result, isNull);
    });

    test('yearly Gregorian keeps the month and day', () {
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(1990, 7, 4),
        recurrence: RecurrenceType.yearly,
        from: DateTime(2026, 12, 11),
      );
      expect(result, isNotNull);
      expect(result!.month, 7);
      expect(result.day, 4);
      expect(result.hour, 9);
    });

    test('yearly Hijri keeps the Hijri month and day', () {
      final original = DateTime(1990, 7, 4);
      final originalParts = DateUtilsHelper.hijriParts(original);
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: original,
        recurrence: RecurrenceType.yearly,
        calendarType: CalendarType.hijri,
        from: DateTime(2026, 12, 11),
      );

      expect(result, isNotNull);
      final resultParts = DateUtilsHelper.hijriParts(result!);
      expect(resultParts.month, originalParts.month);
      // Umm al-Qura months can be 29 or 30 days; a 30th day may collapse to 29.
      expect(resultParts.day, inInclusiveRange(originalParts.day - 1, originalParts.day));
    });

    test('hijri formatting includes the AH suffix', () {
      expect(DateUtilsHelper.formatHijri(DateTime(2026, 12, 11)), endsWith('AH'));
    });

    test('date-only next occurrence keeps today as upcoming after 9 AM', () {
      final from = DateTime(2026, 12, 14, 15); // afternoon
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(1990, 12, 14),
        recurrence: RecurrenceType.yearly,
        from: from,
        dateOnly: true,
      );
      expect(result, isNotNull);
      expect(result!.year, 2026);
      expect(result.month, 12);
      expect(result.day, 14);
    });

    test('date-only next occurrence keeps today for weekly events', () {
      final from = DateTime(2026, 12, 14, 20); // Monday evening
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(2026, 12, 14),
        recurrence: RecurrenceType.weekly,
        from: from,
        dateOnly: true,
      );
      expect(result, isNotNull);
      expect(result!.weekday, DateTime.monday);
      expect(result.day, 14);
    });

    test('one-time event earlier today is still upcoming with dateOnly', () {
      final result = DateUtilsHelper.nextOccurrence(
        eventDate: DateTime(2026, 12, 14, 8),
        recurrence: RecurrenceType.none,
        from: DateTime(2026, 12, 14, 18),
        dateOnly: true,
      );
      expect(result, isNotNull);
      expect(result!.day, 14);
    });
  });

  group('notification ids', () {
    test('stableHash is deterministic', () {
      expect(
        NotificationService.stableHash('event-abc'),
        NotificationService.stableHash('event-abc'),
      );
      expect(
        NotificationService.stableHash('event-abc'),
        isNot(NotificationService.stableHash('event-abd')),
      );
    });

    test('ids are valid Android ints and unique per offset', () {
      const eventId = 'a-very-long-firestore-document-id-1234567890';
      final ids = DateUtilsHelper.supportedReminderOffsets
          .map((offset) => NotificationService.notificationIdFor(eventId, offset))
          .toList();
      expect(ids.toSet().length, ids.length);
      for (final id in ids) {
        expect(id, greaterThanOrEqualTo(0));
        expect(id, lessThan(0x7FFFFFFF));
      }
    });
  });
}
