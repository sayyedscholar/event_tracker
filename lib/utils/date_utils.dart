import 'package:hijri/hijri_calendar.dart';

/// Recurrence modes stored on each event. Existing events have no
/// `recurrence` field, so every reader defaults to [yearly].
enum RecurrenceType {
  yearly,
  monthly,
  weekly,
  none;

  static RecurrenceType fromName(Object? value) {
    switch (value) {
      case 'monthly':
        return RecurrenceType.monthly;
      case 'weekly':
        return RecurrenceType.weekly;
      case 'none':
        return RecurrenceType.none;
      case 'yearly':
      default:
        return RecurrenceType.yearly;
    }
  }

  String get storageName => name;

  String get label {
    switch (this) {
      case RecurrenceType.yearly:
        return 'Every year';
      case RecurrenceType.monthly:
        return 'Every month';
      case RecurrenceType.weekly:
        return 'Every week';
      case RecurrenceType.none:
        return 'One time';
    }
  }
}

/// Which calendar a yearly anniversary follows.
enum CalendarType {
  gregorian,
  hijri;

  static CalendarType fromName(Object? value) =>
      value == 'hijri' ? CalendarType.hijri : CalendarType.gregorian;

  String get storageName => name;

  String get label =>
      this == CalendarType.hijri ? 'Hijri (lunar) year' : 'Gregorian year';
}

class DateUtilsHelper {
  /// Reminder offsets (days before) the app knows how to schedule/cancel.
  /// Keeping this list fixed means a notification ID can be derived from
  /// (event id, offset) without storing IDs in Firestore.
  static const List<int> supportedReminderOffsets = [0, 1, 2, 3, 7, 14, 30];

  static String formatTimeDiff(DateTime eventDate, {bool appendStatus = true}) {
    final now = DateTime.now();
    final difference = now.difference(eventDate);

    if (difference.isNegative) {
      final absDiff = eventDate.difference(now);
      final years = absDiff.inDays ~/ 365;
      final months = (absDiff.inDays % 365) ~/ 30;
      final days = (absDiff.inDays % 365) % 30;

      List<String> parts = [];
      if (years > 0) parts.add('$years ${years == 1 ? 'year' : 'years'}');
      if (months > 0) parts.add('$months ${months == 1 ? 'month' : 'months'}');
      if (days > 0) parts.add('$days ${days == 1 ? 'day' : 'days'}');

      if (parts.isEmpty) return 'Today';
      final joined = parts.join(', ');
      return appendStatus ? 'In $joined' : joined;
    }

    final years = difference.inDays ~/ 365;
    final months = (difference.inDays % 365) ~/ 30;
    final days = (difference.inDays % 365) % 30;

    List<String> parts = [];
    if (years > 0) parts.add('$years ${years == 1 ? 'year' : 'years'}');
    if (months > 0) parts.add('$months ${months == 1 ? 'month' : 'months'}');
    if (days > 0) parts.add('$days ${days == 1 ? 'day' : 'days'}');

    if (parts.isEmpty) return 'Today';
    final joined = parts.join(', ');
    return appendStatus ? '$joined ago' : joined;
  }

  static Map<String, String> calculateBirthInfo(DateTime birthDate) {
    final now = DateTime.now();

    int age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }

    DateTime nextBirthday = DateTime(now.year, birthDate.month, birthDate.day);
    if (nextBirthday.isBefore(now) && !isSameDay(nextBirthday, now)) {
      nextBirthday = DateTime(now.year + 1, birthDate.month, birthDate.day);
    }

    final difference = nextBirthday.difference(now);
    final daysUntil = difference.inDays;

    return {
      'age': age.toString(),
      'daysUntil': daysUntil.toString(),
      'nextBirthday': nextBirthday.toIso8601String(),
      'since': formatTimeDiff(birthDate, appendStatus: false),
      'until': formatTimeDiff(nextBirthday, appendStatus: false),
    };
  }

  static bool isSameDay(DateTime d1, DateTime d2) {
    return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
  }

  /// Next upcoming occurrence of an annual event (birthday/anniversary),
  /// at 9:00 AM. Kept for callers that only need the legacy behaviour.
  static DateTime nextAnnualOccurrence(DateTime eventDate) {
    return nextOccurrence(
          eventDate: eventDate,
          recurrence: RecurrenceType.yearly,
        ) ??
        DateTime(DateTime.now().year + 1, eventDate.month, eventDate.day, 9);
  }

  /// Computes the next future occurrence for an event.
  ///
  /// Returns null when the event does not repeat and its date already passed,
  /// which means there is nothing left to remind about.
  static DateTime? nextOccurrence({
    required DateTime eventDate,
    RecurrenceType recurrence = RecurrenceType.yearly,
    CalendarType calendarType = CalendarType.gregorian,
    int? hijriMonth,
    int? hijriDay,
    int hour = 9,
    int minute = 0,
    DateTime? from,
    bool dateOnly = false,
  }) {
    final now = from ?? DateTime.now();
    // For filtering/grouping, "today" still counts as upcoming even after the
    // event's 9:00 time has passed.
    final reference =
        dateOnly ? DateTime(now.year, now.month, now.day) : now;

    switch (recurrence) {
      case RecurrenceType.none:
        final candidate = _at(eventDate, hour, minute);
        return candidate.isBefore(reference) ? null : candidate;

      case RecurrenceType.weekly:
        var candidate = _at(now, hour, minute).add(
          Duration(days: (eventDate.weekday - now.weekday + 7) % 7),
        );
        if (candidate.isBefore(reference)) {
          candidate = candidate.add(const Duration(days: 7));
        }
        return candidate;

      case RecurrenceType.monthly:
        var candidate = _clampedDate(now.year, now.month, eventDate.day, hour, minute);
        if (candidate.isBefore(reference)) {
          final following = DateTime(now.year, now.month + 1);
          candidate = _clampedDate(
            following.year,
            following.month,
            eventDate.day,
            hour,
            minute,
          );
        }
        return candidate;

      case RecurrenceType.yearly:
        if (calendarType == CalendarType.hijri) {
          final eventHijri = HijriCalendar.fromDate(eventDate);
          final month = hijriMonth ?? eventHijri.hMonth;
          final day = hijriDay ?? eventHijri.hDay;
          final currentHijriYear = HijriCalendar.fromDate(now).hYear;
          for (var year = currentHijriYear; year <= currentHijriYear + 2; year++) {
            final gregorian = hijriToDate(year, month, day, hour: hour, minute: minute);
            if (gregorian != null && !gregorian.isBefore(reference)) {
              return gregorian;
            }
          }
          return null;
        } else {
          var candidate =
              _at(DateTime(now.year, eventDate.month, eventDate.day), hour, minute);
          if (candidate.isBefore(reference)) {
            candidate = _at(
              DateTime(now.year + 1, eventDate.month, eventDate.day),
              hour,
              minute,
            );
          }
          return candidate;
        }
    }
  }

  /// Umm al-Qura conversion with a guard for months that only have 29 days.
  static DateTime? hijriToDate(
    int year,
    int month,
    int day, {
    int hour = 0,
    int minute = 0,
  }) {
    for (var candidateDay = day; candidateDay >= day - 1 && candidateDay > 0; candidateDay--) {
      try {
        final check = HijriCalendar()
          ..hYear = year
          ..hMonth = month
          ..hDay = candidateDay;
        if (!check.isValid()) continue;
        final gregorian = HijriCalendar().hijriToGregorian(year, month, candidateDay);
        return DateTime(
          gregorian.year,
          gregorian.month,
          gregorian.day,
          hour,
          minute,
        );
      } catch (_) {
        // Try the previous day; otherwise give up.
      }
    }
    return null;
  }

  /// Returns the Hijri parts for a Gregorian date.
  static ({int year, int month, int day, String monthName}) hijriParts(DateTime date) {
    final hijri = HijriCalendar.fromDate(date);
    return (
      year: hijri.hYear,
      month: hijri.hMonth,
      day: hijri.hDay,
      monthName: hijri.getLongMonthName(),
    );
  }

  /// "14 Ramadan 1447 AH"
  static String formatHijri(DateTime date) {
    final parts = hijriParts(date);
    return '${parts.day} ${parts.monthName} ${parts.year} AH';
  }

  static DateTime _at(DateTime date, int hour, int minute) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  static DateTime _clampedDate(int year, int month, int day, int hour, int minute) {
    final daysInMonth = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, daysInMonth), hour, minute);
  }
}
