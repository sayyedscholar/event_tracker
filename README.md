# Event Tracker

A powerful and elegant Flutter application designed to help you keep track of important events, countdowns, and milestones.

---

## ✨ Features

- **🚀 Firebase Integration**: Secure authentication with Google Sign-In and cloud storage with Firestore.
- **🔁 Flexible recurrence**: yearly (Gregorian or **Hijri**), monthly, weekly, or one-time events.
- **🌙 Hijri support**: Umm al-Qura dates on every event, with lunar-year anniversaries.
- **🔔 Smart reminders**: multiple lead times (1 month → day-of), custom time, tap-to-open, automatic rescheduling.
- **🔎 Search & organize**: search, tags, favorites, and All / Upcoming / Past filters.
- **💾 Backup & export**: JSON backup/restore and `.ics` export for any calendar app.
- **🔒 Privacy**: optional biometric app lock, account + data deletion.
- **🖼️ Home Screen Widget**: Beautiful Android widget with smart features:
  - Background images from URL or phone gallery
  - **Adaptive text color**: Automatically chooses black/white text based on background brightness
  - Event selection directly from widget configuration
  - Real-time sync with app data and periodic countdown refresh
- **🎨 Modern UI**: Built with Google Fonts and custom-designed components for a premium experience.
- **📱 Platform Support**: Optimized for Android, with foundations for iOS and other Flutter-supported platforms.

---

## 🛠️ Getting Started

### Prerequisites

- Flutter SDK (latest stable version recommended)
- Firebase project setup
- Google Cloud Console configuration for Sign-In and Calendar API
- Android SDK for widget support

### Installation

1.  **Clone the repository**:
    ```bash
    git clone https://github.com/sayyedscholar/event_tracker.git
    cd event_tracker
    ```

2.  **Install dependencies**:
    ```bash
    flutter pub get
    ```

3.  **Setup Firebase**:
    - Download `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) from your Firebase Console.
    - Place them in `android/app/` and `ios/Runner/` respectively.
    - Deploy the security rules (otherwise the console rules stay active):
      ```bash
      firebase login
      firebase use <your-project-id>
      firebase deploy --only firestore:rules
      ```

4.  **Run the app**:
    ```bash
    flutter run
    ```

---

## 📦 Building APK

To build a release APK:

```bash
flutter build apk --release
```

The APK will be located at:
`build/app/outputs/flutter-apk/app-release.apk`

Release builds currently fall back to the debug keystore. To sign with your own
upload key, follow [`docs/RELEASE_SIGNING.md`](docs/RELEASE_SIGNING.md).

For app bundle (for Play Store):
```bash
flutter build appbundle --release
```

Run the checks locally:

```bash
flutter analyze
flutter test
```

---

## 📂 Project Structure

- `lib/`: Main application logic and UI components.
  - `utils/date_utils.dart`: recurrence + Hijri + next-occurrence engine
  - `utils/notification_service.dart`: stable reminder IDs, multi-offset scheduling
  - `utils/app_lock.dart`: optional biometric gate
  - `services/export_service.dart`: JSON backup, `.ics` export, import
  - `pages/settings_page.dart`: appearance, security, backup, account
  - `pages/event_form_page.dart`: event editor (recurrence, reminders, tags, notes)
- `android/`: Android-specific configuration and Kotlin code for the widget.
  - `EventWidgetProvider.kt`: Widget update provider with adaptive text color
  - `WidgetConfigActivity.kt`: Widget configuration activity with event selection
- `test/`: unit tests (recurrence, Hijri, notification IDs)
- `firestore.rules`: owner-only security rules for `/users/{uid}/...`
- `assets/`: App icons and static assets.

---

## 🎨 Widget Features

### Adaptive Text Color
The widget automatically analyzes background brightness to choose optimal text color:
- **Light backgrounds** (images or colors) → Black text
- **Dark backgrounds** (images or colors) → White text

### Adding a Widget
1. Long press on home screen
2. Select "Widgets"
3. Find "Event Tracker" and drag to home screen
4. Select an event from the list
5. Widget will display with adaptive text color

---

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

---

## 📜 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.