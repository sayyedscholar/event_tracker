import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:local_auth/local_auth.dart';

import '../services/export_service.dart';
import '../utils/app_lock.dart';
import '../utils/notification_service.dart';

class SettingsPage extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  const SettingsPage({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;
  bool _notificationsEnabled = true;
  bool _exactAlarmsAllowed = true;
  late ThemeMode _themeMode;
  final LocalAuthentication _localAuth = LocalAuthentication();
  late Future<bool> _authSupported;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.themeMode;
    _authSupported = _localAuth.isDeviceSupported();
    _refreshNotifications();
  }

  Future<void> _refreshNotifications() async {
    final service = NotificationService();
    final enabled = await service.areNotificationsEnabled();
    final exact = await service.hasExactAlarmPermission();
    if (mounted) {
      setState(() {
        _notificationsEnabled = enabled;
        _exactAlarmsAllowed = exact;
      });
    }
  }

  Future<void> _enableNotifications() async {
    final service = NotificationService();
    await service.requestPermissions();
    final enabled = await service.areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _notificationsEnabled = enabled);
    if (!enabled) {
      await service.openNotificationSettings();
    }
  }

  Future<void> _enableExactAlarms() async {
    final allowed = await NotificationService().requestExactAlarmPermission();
    if (!mounted) return;
    setState(() => _exactAlarmsAllowed = allowed);
    _message(allowed
        ? 'Exact alarms allowed — reminders will fire on time'
        : 'Exact alarms are still off. You can enable them in system settings.');
  }

  CollectionReference<Map<String, dynamic>>? get _events {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid).collection('events');
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<String?> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await action();
      if (path == null) {
        _message('Cancelled');
      } else {
        _message('$success: $path');
      }
    } catch (e) {
      _message('Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackup() =>
      _run(ExportService.exportBackup, 'Backup saved');

  Future<void> _exportCalendar() =>
      _run(ExportService.exportCalendar, 'Calendar saved');

  Future<void> _importBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final count = await ExportService.importBackup();
      _message(count == 0 ? 'No events imported' : 'Imported $count events');
    } catch (e) {
      _message('Import failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearImported() async {
    final collection = _events;
    if (collection == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear imported events'),
        content: const Text('Delete every event that was imported from a calendar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _busy = true);
    try {
      final snapshot = await collection.where('isFromCalendar', isEqualTo: true).get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      _message('Cleared ${snapshot.docs.length} imported events');
    } catch (e) {
      _message('Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testNotification() async {
    if (!await NotificationService().areNotificationsEnabled()) {
      await _enableNotifications();
      if (!mounted || !_notificationsEnabled) {
        _message('Notifications are blocked. Allow them in the system settings first.');
        return;
      }
    }
    try {
      // Posted immediately on the real reminder channel, so it cannot be
      // delayed by Doze or exact-alarm settings.
      await NotificationService().showTestNotification();
      _message('Test notification sent');
    } catch (e) {
      _message('Could not show notification: $e');
    }
  }

  Future<void> _testScheduledNotification() async {
    if (!await NotificationService().areNotificationsEnabled()) {
      await _enableNotifications();
      if (!mounted || !_notificationsEnabled) {
        _message('Notifications are blocked. Allow them in the system settings first.');
        return;
      }
    }
    final ok = await NotificationService().scheduleNotification(
      id: 998,
      title: 'Event Tracker',
      body: 'Scheduled reminders are working!',
      scheduledDate: DateTime.now().add(const Duration(seconds: 10)),
    );
    _message(ok
        ? 'Scheduled test reminder for 10 seconds from now'
        : 'Could not schedule the test reminder — check exact alarms below');
  }

  Future<void> _deleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account and data?'),
        content: const Text(
          'This permanently deletes every event and the sign-in account. '
          'Export a backup first if you want to keep your events. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _busy = true);
    try {
      final collection = _events;
      if (collection != null) {
        final snapshot = await collection.get();
        // Firestore batches are limited to 500 writes.
        for (var start = 0; start < snapshot.docs.length; start += 450) {
          final batch = FirebaseFirestore.instance.batch();
          final end = (start + 450).clamp(0, snapshot.docs.length);
          for (final doc in snapshot.docs.sublist(start, end)) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      }

      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        await _reauthenticate();
        await FirebaseAuth.instance.currentUser?.delete();
      }

      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      _message('Could not delete account: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reauthenticate() async {
    final google = GoogleSignIn();
    await google.signOut();
    final googleUser = await google.signIn();
    if (googleUser == null) {
      throw Exception('Sign-in was cancelled');
    }
    final auth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: auth.accessToken,
      idToken: auth.idToken,
    );
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not signed in');
    await user.reauthenticateWithCredential(credential);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim() ?? '';
    final email = user?.email ?? '';
    final initialSource = displayName.isNotEmpty ? displayName : (email.isNotEmpty ? email : '?');

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionHeader('Appearance'),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('System')),
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text('Dark')),
            ],
            selected: {_themeMode},
            onSelectionChanged: (selection) {
              setState(() => _themeMode = selection.first);
              widget.onThemeChanged(selection.first);
            },
          ),
          const SizedBox(height: 8),
          const _SectionHeader('Security'),
          FutureBuilder<bool>(
            future: _authSupported,
            builder: (context, snapshot) {
              final supported = snapshot.data ?? false;
              return ValueListenableBuilder<bool>(
                valueListenable: AppLockController.enabled,
                builder: (context, enabled, _) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('App lock'),
                  subtitle: Text(
                    snapshot.connectionState != ConnectionState.done
                        ? 'Checking device support…'
                        : supported
                            ? 'Require fingerprint, face or screen lock when opening the app'
                            : 'Set a screen lock on this device first',
                  ),
                  value: enabled,
                  onChanged: supported
                      ? (value) async {
                          await AppLockController.setEnabled(value);
                          if (value) {
                            _message('App lock enabled. It will ask for your screen lock.');
                          }
                        }
                      : null,
                ),
              );
            },
          ),
          const _SectionHeader('Reminders'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Test notification'),
            subtitle: const Text('Shows a notification right away'),
            onTap: _busy ? null : _testNotification,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule_send_outlined),
            title: const Text('Test scheduled reminder'),
            subtitle: const Text('Fires 10 seconds from now, like a real event reminder'),
            onTap: _busy ? null : _testScheduledNotification,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _notificationsEnabled
                  ? Icons.notifications_none
                  : Icons.notifications_off_outlined,
              color: _notificationsEnabled ? null : Colors.red,
            ),
            title: const Text('Notification permission'),
            subtitle: Text(
              _notificationsEnabled
                  ? 'Allowed — reminders can reach you'
                  : 'Blocked — tap to allow reminders',
            ),
            trailing: _notificationsEnabled
                ? const Icon(Icons.check_circle_outline, color: Colors.green)
                : const Icon(Icons.chevron_right),
            onTap: _notificationsEnabled ? null : _enableNotifications,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _exactAlarmsAllowed ? Icons.alarm_on : Icons.alarm_off,
              color: _exactAlarmsAllowed ? null : Colors.orange,
            ),
            title: const Text('Exact alarms'),
            subtitle: Text(
              _exactAlarmsAllowed
                  ? 'Allowed — reminders fire on time'
                  : 'Not allowed — reminders may be delayed. Tap to allow.',
            ),
            trailing: _exactAlarmsAllowed
                ? const Icon(Icons.check_circle_outline, color: Colors.green)
                : const Icon(Icons.chevron_right),
            onTap: _exactAlarmsAllowed ? null : _enableExactAlarms,
          ),
          const _SectionHeader('Backup & calendar'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download_outlined),
            title: const Text('Export backup (JSON)'),
            subtitle: const Text('All events, notes and settings — inline photos are skipped'),
            onTap: _busy ? null : _exportBackup,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Export calendar (.ics)'),
            subtitle: const Text('Open the file with Google Calendar or any calendar app'),
            onTap: _busy ? null : _exportCalendar,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.upload_outlined),
            title: const Text('Import backup (JSON)'),
            subtitle: const Text('Adds the events from a backup file to this account'),
            onTap: _busy ? null : _importBackup,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_busy_outlined),
            title: const Text('Clear imported events'),
            onTap: _busy ? null : _clearImported,
          ),
          const _SectionHeader('Account'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              child: Text(initialSource.substring(0, 1).toUpperCase()),
            ),
            title: Text(user?.displayName ?? 'Signed in'),
            subtitle: Text(user?.email ?? ''),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout),
            title: const Text('Sign out'),
            onTap: () async {
              await FirebaseAuth.instance.signOut();
              if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('Delete account and data', style: TextStyle(color: Colors.red)),
            onTap: _busy ? null : _deleteAccount,
          ),
          const _SectionHeader('About'),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Event Tracker'),
            subtitle: Text('Version 1.1.2 (build 5)'),
          ),
          if (_busy) const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
