import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the app-lock preference and lets the settings screen and the
/// lock gate share the same state without a full state-management package.
class AppLockController {
  AppLockController._();

  static const String _prefsKey = 'app_lock_enabled';

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_prefsKey) ?? false;
  }

  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
    enabled.value = value;
  }
}

/// Wraps the signed-in app and requires biometrics / device credentials before
/// showing the event list when the user has enabled the lock.
class AppLockGate extends StatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();

  bool _unlocked = false;
  bool _authenticating = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLockController.enabled.addListener(_onEnabledChanged);
    if (AppLockController.enabled.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _authenticate());
    } else {
      _unlocked = true;
    }
  }

  @override
  void dispose() {
    AppLockController.enabled.removeListener(_onEnabledChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onEnabledChanged() {
    if (!mounted) return;
    if (!AppLockController.enabled.value) {
      setState(() {
        _unlocked = true;
        _message = null;
      });
    } else if (_unlocked) {
      // Turning the lock on should lock the app immediately.
      setState(() => _unlocked = false);
      _authenticate();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && AppLockController.enabled.value) {
      if (mounted) setState(() => _unlocked = false);
    } else if (state == AppLifecycleState.resumed &&
        AppLockController.enabled.value &&
        !_unlocked) {
      _authenticate();
    }
  }

  Future<void> _authenticate() async {
    if (_authenticating) return;
    _authenticating = true;
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        if (mounted) {
          setState(() => _message =
              'No screen lock is set up on this device. Set a PIN, pattern or biometric, then try again.');
        }
        return;
      }
      final ok = await _auth.authenticate(
        localizedReason: 'Unlock Event Tracker',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      if (ok && mounted) {
        setState(() {
          _unlocked = true;
          _message = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'Could not unlock: $e');
      }
    } finally {
      _authenticating = false;
    }
  }

  Future<void> _turnOffLock() async {
    await AppLockController.setEnabled(false);
    if (mounted) {
      setState(() {
        _unlocked = true;
        _message = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppLockController.enabled.value || _unlocked) {
      return widget.child;
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade700, Colors.purple.shade700],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, size: 80, color: Colors.white),
                const SizedBox(height: 24),
                const Text(
                  'Event Tracker is locked',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  _message ?? 'Use your fingerprint, face or screen lock to continue.',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _authenticating ? null : _authenticate,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(_authenticating ? 'Waiting…' : 'Unlock'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.blue.shade800,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _turnOffLock,
                  child: const Text(
                    'Turn off app lock',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
