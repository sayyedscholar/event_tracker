import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

import '../utils/date_utils.dart';
import '../utils/notification_service.dart';

/// Backup / restore and calendar export. Uses the system file picker so the
/// user decides where the file goes (Downloads, Drive, SD card...).
class ExportService {
  ExportService._();

  static CollectionReference<Map<String, dynamic>>? _eventsCollection() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('events');
  }

  static Future<String?> exportBackup() async {
    final collection = _eventsCollection();
    if (collection == null) return null;

    final snapshot = await collection.get();
    final events = snapshot.docs.map((doc) {
      final data = _serialize(doc.data());
      // Inline base64 photos would make the backup enormous and are already
      // stored separately in Firestore; note that they are omitted.
      if (data['backgroundImageUrl'] is String &&
          (data['backgroundImageUrl'] as String).startsWith('data:')) {
        data['backgroundImageUrl'] = null;
      }
      return <String, dynamic>{'id': doc.id, ...data};
    }).toList();

    final payload = jsonEncode({
      'app': 'event_tracker',
      'formatVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'events': events,
    });

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save Event Tracker backup',
      fileName: 'event_tracker_backup_$stamp.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: Uint8List.fromList(utf8.encode(payload)),
    );
  }

  static Future<String?> exportCalendar() async {
    final collection = _eventsCollection();
    if (collection == null) return null;

    final snapshot = await collection.get();
    final ics = _buildIcs(snapshot.docs);
    if (ics == null) return null;

    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save calendar file',
      fileName: 'event_tracker_$stamp.ics',
      type: FileType.custom,
      allowedExtensions: ['ics'],
      bytes: Uint8List.fromList(utf8.encode(ics)),
    );
  }

  static String? _buildIcs(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    if (docs.isEmpty) return null;
    final buffer = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//Event Tracker//EN')
      ..writeln('CALSCALE:GREGORIAN')
      ..writeln('X-WR-CALNAME:Event Tracker');

    final dtstamp = _utcStamp(DateTime.now());
    for (final doc in docs) {
      final data = doc.data();
      final date = DateTime.tryParse(data['date']?.toString() ?? '');
      if (date == null) continue;

      final title = (data['title'] as String?)?.trim();
      if (title == null || title.isEmpty) continue;

      final recurrence = RecurrenceType.fromName(data['recurrence']);
      buffer
        ..writeln('BEGIN:VEVENT')
        ..writeln('UID:${doc.id}@event-tracker')
        ..writeln('DTSTAMP:$dtstamp')
        ..writeln('DTSTART;VALUE=DATE:${_icsDate(date)}')
        ..writeln('SUMMARY:${_escape(title)}');

      switch (recurrence) {
        case RecurrenceType.yearly:
          buffer.writeln('RRULE:FREQ=YEARLY');
          break;
        case RecurrenceType.monthly:
          buffer.writeln('RRULE:FREQ=MONTHLY');
          break;
        case RecurrenceType.weekly:
          buffer.writeln('RRULE:FREQ=WEEKLY');
          break;
        case RecurrenceType.none:
          break;
      }

      final description = (data['description'] as String?)?.trim();
      if (description != null && description.isNotEmpty) {
        buffer.writeln('DESCRIPTION:${_escape(description)}');
      }
      final location = (data['location'] as String?)?.trim();
      if (location != null && location.isNotEmpty) {
        buffer.writeln('LOCATION:${_escape(location)}');
      }
      buffer.writeln('END:VEVENT');
    }

    buffer.writeln('END:VCALENDAR');
    return buffer.toString();
  }

  static Future<int> importBackup() async {
    final collection = _eventsCollection();
    if (collection == null) return 0;

    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose an Event Tracker backup',
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return 0;

    final picked = result.files.single;
    final bytes = picked.bytes ??
        (picked.path != null ? await File(picked.path!).readAsBytes() : null);
    if (bytes == null) {
      throw const FormatException('The selected file could not be read.');
    }

    final decoded = jsonDecode(utf8.decode(bytes));
    final dynamic rawEvents = decoded is Map ? decoded['events'] : decoded;
    if (rawEvents is! List) {
      throw const FormatException('This file does not contain an events list.');
    }

    var imported = 0;
    for (final raw in rawEvents) {
      if (raw is! Map) continue;
      final data = Map<String, dynamic>.from(raw);
      data.remove('id');

      final title = (data['title'] as String?)?.trim();
      final date = DateTime.tryParse(data['date']?.toString() ?? '');
      if (title == null || title.isEmpty || date == null) continue;

      // Local file paths from another device are meaningless here.
      final image = data['backgroundImageUrl'] as String?;
      if (image != null &&
          image.isNotEmpty &&
          !image.startsWith('http') &&
          !image.startsWith('data:') &&
          !File(image).existsSync()) {
        data['backgroundImageUrl'] = null;
      }

      data['isFromCalendar'] = false;
      data['createdAt'] = FieldValue.serverTimestamp();
      data['updatedAt'] = FieldValue.serverTimestamp();
      final docRef = collection.doc();
      await docRef.set(data);
      imported++;

      if (data['reminderEnabled'] != false) {
        await NotificationService().scheduleEventReminders(
          eventId: docRef.id,
          title: title,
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
    return imported;
  }

  static Map<String, dynamic> _serialize(Map<String, dynamic> source) {
    final result = <String, dynamic>{};
    source.forEach((key, value) {
      if (value is Timestamp) {
        result[key] = value.toDate().toIso8601String();
      } else if (value is Map) {
        result[key] = _serialize(Map<String, dynamic>.from(value));
      } else if (value is List) {
        result[key] = value
            .map((item) => item is Timestamp
                ? item.toDate().toIso8601String()
                : item)
            .toList();
      } else {
        result[key] = value;
      }
    });
    return result;
  }

  static String _icsDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';

  static String _utcStamp(DateTime date) {
    final utc = date.toUtc();
    return '${_icsDate(utc)}T${utc.hour.toString().padLeft(2, '0')}${utc.minute.toString().padLeft(2, '0')}${utc.second.toString().padLeft(2, '0')}Z';
  }

  static String _escape(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n');
}
