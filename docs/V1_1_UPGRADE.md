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

- **Extra native widget (upcoming list)** — the current widget renders a Flutter
  bitmap; a second provider needs its own layout/provider and is best done as a
  separate feature.
- **Full localization** — needs reviewed Urdu/Arabic translations, not machine
  text.
- **Crashlytics / Sentry** — needs a Firebase/console project change.
- **Bundling all Google Fonts** — the font browser offers 50+ families; bundling
  them would add ~100 MB to the APK.
- **Calendar import** — the unused calendar permissions were removed. Importing
  device birthdays/anniversaries is a separate feature with its own permission
  flow.
