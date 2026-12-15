# Tamam

A calm daily prayer companion built with Flutter for iPhone and Android.

## Run locally

1. Install the Flutter SDK and platform tooling.
2. From this folder, run `flutter pub get`.
3. Run `flutter run` with an iPhone simulator/device or Android emulator/device selected.

The iOS app can be generated from Windows, but building and signing it requires macOS with Xcode. Android can be built on Windows with Android Studio/SDK installed.

## Current milestone

Tamam opens on a login screen (sign in, create an account, reset a password, or continue without an account), then shows Home, Progress and Settings. The design is plain: the phone's own font, white or dark background, and one green accent, all set in `lib/core/theme/tamam_theme.dart`.

Prayer check-ins, settings and monthly prayer schedules are stored on the phone with SQLite. Prayer times come from AlAdhan for UAE cities, Kerala cities or the current location; the first download needs internet and saved schedules work offline. Times are estimates and may differ from local mosques. Location permission is requested only when the user chooses the current location. Prayer history syncs by account when Supabase is configured. Settings include calculation method, time adjustments and prayer reminders.

### Supabase account setup

1. Create a Supabase project and run [`supabase/schema.sql`](supabase/schema.sql) in its SQL Editor. This creates private `profiles` and `prayer_checkins` tables with row-level security, plus a signup trigger.
2. Connect your own email sender under **Authentication > Emails > SMTP Settings**; Supabase only lets you edit email templates after that. Then open the **Templates** tab. Tamam asks for a code instead of opening a link, so both the **Confirm signup** and **Reset password** templates must contain the code. For example:

   ```html
   <p>Your Tamam code is {{ .Token }}</p>
   ```

3. Copy `config/supabase.example.json` to `config/supabase.json` (git ignores it) and fill in the project URL and publishable key. Never use a service-role key in the app.
4. Start the app with those settings:

   ```powershell
   flutter run --dart-define-from-file=config/supabase.json
   ```

Without these settings the login screen still appears in debug builds, but only **Continue without an account** works. Release builds without them skip login.

To test before setting up email, turn off **Confirm email** under **Authentication > Sign In / Providers**. Sign-up then works without a code, but **Forgot password?** does not. Turn it back on before real users sign up. Prayer history syncs when online, on app resume, and after check-ins; local rows are kept separate for guest mode and each account.

Re-run `supabase/schema.sql` after updating the app if your project was set up earlier: it now includes the `delete_own_account` function used by **Delete account**.

## Tests

```powershell
flutter analyze
flutter test
```

Set `TAMAM_SCREENSHOTS` to a folder before `flutter test` to save images of each screen in light, dark and large-text modes.

## Android release

1. Create an upload key once. Keep the file and its password backed up somewhere safe, and never commit them:

   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v -keystore android\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties` (git ignores it):

   ```properties
   storeFile=upload-keystore.jks
   storePassword=YOUR_STORE_PASSWORD
   keyAlias=upload
   keyPassword=YOUR_KEY_PASSWORD
   ```

3. Build the bundle for Google Play, with your Supabase values:

   ```powershell
   flutter build appbundle --dart-define-from-file=config/supabase.json
   ```

Without `key.properties`, release builds use the debug key and are only for local testing. Raise `version` in `pubspec.yaml` for every upload.
