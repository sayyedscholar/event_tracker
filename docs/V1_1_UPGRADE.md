# v1.1.2 — test notifications made reliable

- **“Test notification” now posts immediately** on the real reminder channel using
  `show()` instead of scheduling 5 seconds ahead. Scheduling could be deferred
  by Doze / inexact-alarm rules, which made the test look broken even when
  reminders were configured correctly. Failures now show the actual error text.
- Added **“Test scheduled reminder”** (fires 10 seconds from now) to verify the
  scheduling path separately.
- Settings → Reminders now shows **Exact alarms** status. If Android blocks
  exact alarms (“Alarms & reminders”), a tap opens the system switch; reminders
  still fire with an inexact fallback if you leave it off.
- Removed the surprise jump to the Alarms & reminders settings screen when
  allowing notifications; the notification dialog is now the only prompt.

# v1.1.1 — notification and Upcoming fixes

- **Notification permission prompt now actually appears.** The dialog used to be
  requested before the first Flutter frame, which Android 13+ silently drops.
  It is now requested once the home screen is drawn (and again when you save an
  event with reminders on, or tap “Allow” / “Test notification”).
- A red banner on the home screen appears whenever notifications are blocked,
  with an **Allow** button. If Android has permanently denied the permission, the
  app opens the system notification settings for Event Tracker.
- Settings → Reminders now shows the live permission state, and the test
  notification explains when it cannot be delivered.
- **Upcoming filter orders by the nearest next occurrence** (today included,
  even after 9 AM) instead of the original event date, so the closest date is
  always first. Past is ordered most-recent-first.
- Reminders are now skipped for events whose reminder switch is **off**, both
  after an edit and when the background task recalculates alerts. Previously
  the 3-hourly task re-armed a reminder for every event, so turning reminders
  off only lasted until the next refresh.
- Importing a backup no longer schedules reminders for events that had them off.
- Previously scheduled alerts for an event that gets disabled are cancelled on
  the next background run.
- Events created before v1.1.0 (no `reminderEnabled` field) keep the old
  behaviour and still remind on the day at 09:00.

# v1.1.0 changes and one-time setup

## What's new

- **Recurrence**: yearly (Gregorian or Hijri), monthly, weekly, or one-time.
- **Hijri dates**: every event shows its Umm al-Qura date, and yearly Hijri
  anniversaries are computed on the lunar year (~354 days).
- **Reminders**: choose 1 month / 2 weeks / 1 week / 3 days / 1 day / day-of,
  each with a custom time. Tapping a reminder opens the event.
- **Search, tags, favorites, filters** (All / Upcoming / Past / Favorites).
- **Notes and location** on events, shown on the event card.
- **Undo delete**: deleting asks for confirmation and offers Undo.
- **Backup & calendar**: export/import JSON and export `.ics` for Google
  Calendar, in Settings → Backup & calendar.
- **Account deletion** with data wipe (Play Store requirement).
- **App lock**: optional biometric / screen-lock gate.
- **Theme is now remembered** across launches.
- **Settings screen** for appearance, security, reminders, backup, account.
- **Second home-screen widget**: a native "Upcoming events" list with
  automatically updating countdowns (no Flutter wake-up needed).
- **Widget countdown** refreshes for the default widget every 3 hours too.
- **Tests + CI** (`test/date_utils_test.dart`, GitHub Actions).
- **Release signing scaffold** — see `docs/RELEASE_SIGNING.md`.

## One-time setup you must do outside the code

### 1. Deploy the Firestore rules

The repo now contains `firestore.rules` / `firebase.json`, but they only protect
the data once deployed:

```powershell
npm install -g firebase-tools
firebase login
firebase use <your-firebase-project-id>
firebase deploy --only firestore:rules
```

Until this is run, the rules in the Firebase Console stay in effect.

### 2. Add the release SHA-1 (only when switching off the debug key)

See `docs/RELEASE_SIGNING.md` step 3. Release builds keep using the debug key
until `android/key.properties` exists.

### 3. Play Store items (not code)

- Privacy policy URL
- Data safety form
- Screenshots and store listing
- A real `applicationId` (see signing doc)

## Deferred on purpose

- **Full localization** — needs reviewed Urdu/Arabic translations, not machine
  text.
- **Crashlytics / Sentry** — needs a Firebase/console project change.
- **Bundling all Google Fonts** — the font browser offers 50+ families; bundling
  them would add ~100 MB to the APK.
- **Calendar import** — the unused calendar permissions were removed. Importing
  device birthdays/anniversaries is a separate feature with its own permission
  flow.
