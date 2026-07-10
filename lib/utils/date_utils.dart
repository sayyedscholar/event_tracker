class DateUtilsHelper {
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

    // Calculate age
    int age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }

    // Calculate next birthday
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
  /// at 9:00 AM. If today is the day and it's still before 9 AM, returns
  /// today; otherwise rolls forward to next year.
  /// Shared by event_form_page.dart (on save) and main.dart's periodic
  /// background task (for rescheduling after a reminder fires) so the two
  /// don't drift out of sync with duplicated logic.
  static DateTime nextAnnualOccurrence(DateTime eventDate) {
    final now = DateTime.now();
    DateTime candidate = DateTime(now.year, eventDate.month, eventDate.day, 9, 0);
    if (candidate.isBefore(now)) {
      candidate = DateTime(now.year + 1, eventDate.month, eventDate.day, 9, 0);
    }
    return candidate;
  }
}
