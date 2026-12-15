# Tamam — Flutter App Plan

## Purpose

A calm, minimal prayer companion for iPhone and Android. Users can create an email/password account, check off the five daily prayers, see monthly progress, and receive local prayer-time reminders. The first release focuses on mobile; desktop can come later.

## Product decisions (complete)

- **Name:** **Tamam** (تمام), commonly used to mean “complete” or “all done.” Use **Tamam** in English. Suggested store subtitle: *Daily Prayer Companion*. Check name availability before publishing.
- **Platforms:** iPhone and Android for the first release.
- **Accounts:** Supabase email/password. Account creation and sign-in require internet. Once signed in, keep prayer check-ins and downloaded schedules available offline, then sync when online.
- **Progress:** Show both the number of prayers checked and the number of fully complete days (all five checked).
- **Reminders:** Notify at each prayer's start. If it is still unchecked, send one follow-up 30 minutes before the next prayer begins. Checking the prayer cancels its pending follow-up. Let users change the lead time, disable individual reminders, or silence them. For Isha, the next prayer means the following day's Fajr.
- **Location and time zone:** Never hard-code Dubai time. Use the chosen location's time zone and the phone's local time zone. Offer automatic location (only with permission) and manual city selection/search, including Dubai and Kerala locations.
- **Prayer schedules:** Download a month of prayer times and store it locally. Refresh when the location changes and periodically when online. Let users select a calculation method and apply small minute adjustments because mosque and authority timetables can vary.

### Prayer-time data approach

First investigate official data for the selected location. Dubai has an official Islamic Affairs authority. AlAdhan offers a free location-based API and a Dubai calculation method, but its documentation says its times may differ from local mosque or government schedules. Use it as an initial source/fallback, identify the selected method in Settings, and allow adjustments. Do not present calculated times as guaranteed to match a local mosque.

References: [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api), [AlAdhan calculation methods](https://aladhan.com/calculation-methods), [Dubai Islamic Affairs](https://iacad.gov.ae/).

## Home screen idea

1. **“Assalamu alaykum”** with the user's name, when provided.
2. Today's date and a clear count, such as **“2 of 5 prayers”**.
3. Five spacious, modern check-in rows: Fajr, Dhuhr, Asr, Maghrib, Isha. Show prayer time when a schedule is available; animate/check the state clearly and keep touch targets comfortable.
4. A monthly progress card showing both checked prayers and complete days, for example **“18 of 30 days complete”** plus **“102 of 150 prayers”**.
5. A small “Next prayer” countdown and the next prayer time. This is a useful extra feature and pairs naturally with reminders.
6. A short, optional encouragement or verified Islamic reminder. Keep it respectful, sourced if it quotes scripture, and switchable off.
7. A profile/settings shortcut for location, calculation method, reminders, and account.

## Reminder behavior details

Notifications are scheduled on-device from the locally cached schedule, so internet is not needed at notification time. The app should schedule upcoming reminders after a schedule refresh, and reschedule after location, time-zone, date, or method changes. If the schedule cannot be refreshed, keep the cached schedule and show when it was last updated. On iOS and Android, the user must grant notification permission; device power settings and OS notification behavior can affect delivery. Provide a “test notification” in Settings and show a clear permission status.

## Suggested project structure

```text
lib/
  main.dart
  app/
    app.dart                 # startup, theme, navigation
  core/
    date/                    # local calendar day and month rules
    location/                # permission and manual location
    theme/                   # colors, type, spacing
    widgets/                 # shared UI elements
  features/
    auth/                    # Supabase sign-up, sign-in, reset
    home/                    # greeting, today, next prayer, progress
    prayers/                 # check-ins, local storage, sync
    prayer_times/            # fetch, cache, calculation settings
    reminders/               # local notification scheduling
    profile/                 # account and preferences
    progress/                # monthly summaries
```

Keep the initial app structure small and split files as features grow.

## Data model sketch

- **Profile:** user ID, display name (optional), settings.
- **Prayer time:** location ID, local date, prayer key, local start time, source/method, fetched timestamp.
- **Prayer check-in:** user ID, local calendar date, prayer key, completed state, updated timestamp.
- Enforce one check-in per user/date/prayer. Store the local date explicitly so UTC conversion cannot move a check-in to the wrong day.
- Keep local data available offline. When syncing, isolate data by user and handle sign-out/account switching safely.

## Build in small steps

### Step 1 — Flutter mobile shell (complete)

Create the Flutter project for iOS and Android, add the app theme/navigation and placeholder screens, and run it on the iPhone. Add Android setup without delaying the iPhone-first UI work.

### Step 2 — Home screen with sample data (complete)

Build the greeting, five check-in rows, next-prayer area, and monthly progress using temporary data. Tune the design on iPhone before adding backend complexity.

### Step 3 — Apply the Hikmah visual language to Tamam (replaced by the minimal design in Step 9)

Reference source: the sibling project `../wisdom` (especially `app/globals.css`, `app/page.tsx`, `components/Hero.tsx`, `components/Navbar.tsx`, and `components/ThemeCard.tsx`). The live reference is https://hikmah-guidance.vercel.app/.

Design cues to adapt: warm parchment background (#F8F6F0) with very subtle dot/radial texture; deep forest greens (#102A24 and #163D32) with muted gold accents (#B69A5A); centered greeting and compact letter-spaced eyebrow labels; large calm headings with restrained supporting copy; deep-green pill-shaped primary actions with a fine gold edge and gold icon; white cards with warm borders and generous rounded corners; small line icons, gentle elevation, and restrained hover/tap transitions. Keep the app name and prayer-focused content. Translate web hover states into clear mobile pressed/checked states and comfortable touch targets; keep the bottom navigation native and uncluttered. Do not carry over unrelated Quran topic flows, logos, or assets.

### Step 4 — Local prayer history (complete)

Persist completed prayers in an app-private SQLite database. Use local calendar dates as YYYY-MM-DD keys so UTC conversion cannot move check-ins to another day. Reload today and month totals on launch and when the app resumes; calculate checked prayers and fully complete days from saved rows.

### Step 5 — Location and prayer times (implemented)

- Offer saved city selection for all seven UAE emirates and Kerala cities; current location is optional and only requested after a user taps the location button.
- Fetch a monthly schedule from AlAdhan using coordinates, selected calculation method, and Asr school. Resolve and store the returned IANA time zone with the cached schedule.
- Persist location/method/preferences and monthly prayer times in SQLite. Cached schedules remain available offline; a new location needs internet for its first download. Next month is also downloaded ahead, so times and reminders continue across an offline month end.
- Let the user adjust each prayer by up to 30 minutes and manually refresh. The home screen shows cached/API times and the selected place/time zone, when the schedule was last updated, and a countdown to the next prayer by clock time.
- Treat the schedule as an estimate. Local mosque or authority times can differ; the Dubai method is marked experimental.

### Step 6 — Accounts (implemented; requires Supabase project setup)

Add Supabase email/password sign-up, sign-in, sign-out, password reset, profile, and secure per-user policies. The Profile screen now provides those account actions, and `supabase/schema.sql` defines the private profile table, RLS policies, and signup trigger. Put the project URL and publishable key in `config/supabase.json` (see README); run the SQL in the Supabase project before using profile editing.

### Step 7 — Sync (implemented; requires Step 6 Supabase setup)

Sync local prayer history when online. Resolve conflicts safely and keep records isolated by account. Check-ins now keep per-account local rows and completion tombstones; sync merges by most recent update and retries on app resume or the next check-in. RLS-protected `prayer_checkins` schema is included in `supabase/schema.sql`.

### Step 8 — Notifications (implemented)

Request permission when users turn reminders on, schedule prayer-start alerts and the single pending-prayer follow-up before the next prayer, cancel the follow-up on completion, and provide per-prayer settings, lead-time controls, and a test notification. Notifications use the cached location schedule and a rolling six-day window, with Android reboot rescheduling. Delivery can still be affected by OS permissions and device power behavior.

### Step 9 — Polish and release (in progress)

Done:

- Emerald, gold and ivory design in light and dark, from `lib/core/theme/tamam_theme.dart`, with eight-pointed star geometry and a mihrab arch that follows the day's prayers (`lib/core/widgets/ornament.dart`). Text uses the phone's own font. This replaces the Step 3 Hikmah look. Text colors meet WCAG AA contrast.
- Login first: sign in, create an account, confirm by emailed code, reset a password, or continue without an account.
- Layouts wrap at double-size text on a small phone; prayers are announced as checkboxes with their times; touch targets meet Android's minimum.
- Privacy: approximate location only, coordinates rounded to about 1 km before they are sent, an in-app privacy summary, and in-app account deletion.
- Error states: readable account and location messages, and storage, Supabase or notification failures no longer stop the app from starting.
- App icon for iOS and Android (including adaptive and themed icons), a notification icon, and launch colors. Redraw with `tool/generate_icons.ps1`.
- Progress screen: monthly totals, a day-by-day calendar, counts for each prayer, and earlier months.
- Android release signing from `android/key.properties`.

Before store submission:

- Test on real phones, including reminders, location and offline use. iOS is untested on a phone; `.github/workflows/ios.yml` builds an installable app without a Mac.
- Confirm the app ID (`com.tamam.tamam`); it cannot change after publishing.
- Connect Supabase: add `config/supabase.json` and put `{{ .Token }}` in the two email templates (see README). Test sign-up, reset and sync.
- Create the Android upload key, re-run `supabase/schema.sql`, test account deletion, and publish a privacy policy page.
- Check that the name Tamam is available.

## Current progress

Steps 1–8 are implemented. Step 9 is in progress; see its checklist above for what remains before a store release. Supabase project credentials and SQL setup are needed for account features.
