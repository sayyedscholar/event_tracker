# Release signing

Release builds currently fall back to the **debug keystore**, which is fine for
personal installs but not for the Play Store (debug keys are not accepted and
expire around 2030).

## 1. Create an upload keystore (once)

Run from `android/`:

```powershell
keytool -genkey -v -keystore upload-keystore.jks `
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Keep `upload-keystore.jks` and its passwords backed up somewhere safe. Losing
them means you can never update the app under the same signing identity.

## 2. Create `android/key.properties`

Copy `android/key.properties.example` to `android/key.properties` and fill it in:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=../upload-keystore.jks
```

`key.properties` and `*.jks` are already in `.gitignore`.

`build.gradle.kts` automatically uses the release config when the file exists,
otherwise it keeps using the debug keystore, so builds never break by accident.

## 3. Register the release SHA-1 in Firebase (required for Google Sign-In)

Google Sign-In only accepts builds whose signing certificate fingerprint is
registered on the Firebase Android app.

```powershell
keytool -list -v -keystore upload-keystore.jks -alias upload
```

Copy the **SHA-1** into:

Firebase Console → Project settings → Your apps → `com.example.event_tracker`
→ *Add fingerprint*.

Without this step a release-signed build shows `ApiException: 10` on sign-in.
(That is why release builds still use the debug key until the fingerprint is
added.)

## 4. Build

```powershell
flutter build apk --release
flutter build appbundle --release
```

## Package name

`applicationId` is still `com.example.event_tracker` because Firebase and the
existing Google OAuth client are registered to it. Changing it requires:

1. Creating the new Firebase Android app + `google-services.json`,
2. Adding the new package/SHA-1 to the Google OAuth client,
3. Releasing as a brand-new app (it cannot update the existing installs).

Do this before the first Play Store upload if you want a real package id.
