# Tamam

A calm daily prayer companion built with Flutter for iPhone and Android.

## Run locally

1. Install the Flutter SDK and platform tooling.
2. From this folder, run `flutter pub get`.
3. Run `flutter run` with an iPhone simulator/device or Android emulator/device selected.

The iOS app can be generated from Windows, but building and signing it requires macOS with Xcode. Android can be built on Windows with Android Studio/SDK installed.

## Current milestone

The project includes a parchment, forest-green, and muted-gold visual theme inspired by the local Hikmah reference, plus Home, Progress, and Profile navigation. Prayer check-ins, settings, and downloaded monthly prayer schedules are stored locally with SQLite. Prayer schedules can be selected for Dubai, UAE cities, Kerala cities, or the user's current location. The first schedule download requires internet; saved schedules remain available offline. Location permission is requested only when the user chooses current location. AlAdhan times are estimates and may differ from local mosque or authority timetables. The Profile page includes Supabase email/password sign-up, sign-in, password reset, profile name editing, and sign-out. Prayer history syncs by account when Supabase is configured. Profile settings include local prayer reminders, per-prayer switches, follow-up timing, and a test notification.

### Supabase account setup

1. Create a Supabase project and run [`supabase/schema.sql`](supabase/schema.sql) in its SQL Editor. This creates private `profiles` and `prayer_checkins` tables with row-level security, plus a signup trigger.
2. Start the app with the project URL and publishable key (never use a service-role key in the app):

   ```powershell
   flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

3. Email confirmation follows the setting in Supabase Authentication. Password reset emails use Supabase's configured redirect URL. Prayer history syncs when online, on app resume, and after check-ins; local rows are kept separate for guest mode and each account.



