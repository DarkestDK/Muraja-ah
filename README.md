# Muraja'ah

A minimalist, offline-first Flutter app for Quran Hifz re-memorization and daily revision accountability.

No account, backend, or internet connection is required—your plan, progress logs, notes, and fines are stored locally in SQLite on your device.

## Who It Is For

- **Huffaz** re-memorizing or maintaining selected Paras (or all 30 Paras)
- **Students** following a structured **Sabaq**, **Sabqi**, and **Manzil** routine
- Anyone who wants simple daily targets with a clean Mushaf reader and optional self-accountability

## Key Features

- **6-Step Setup Wizard** (`lib/screens/onboarding_screen.dart`):
  1. **Select Paras & Direction** — Pick any subset of the 30 Paras and choose **First Para** or **Last Para** start direction.
  2. **Revision Tracks** — Choose a preset (`Sabaq + Sabqi + Manzil`, `Sabaq + Sabqi`, `Sabaq + Manzil`, `Sabaq only`, or `Manzil only`).
  3. **Daily Track Order** — Set the sequence; tracks unlock one after the previous one is completed. *(Skipped if only one track is selected.)*
  4. **Duration & Rest Day** — Choose `3, 5, 7, 9, 11, 13, 15, 18 mo` or a **Custom** duration (months or days), plus one weekly rest day.
  5. **Script & Reminder** — Pick your default Quran script and Maghrib reminder time (16 built-in city sunset presets calculated astronomically with no network calls, or a manual time).
  6. **Accountability & Summary** — Enable a per-missed-section penalty (`PKR`, `USD`, or `EUR`) or run in **Penalty-Free** mode, and review your Plan Summary (including daily Ayah target when Sabaq is enabled).
- **Two Built-In Quran Scripts**:
  - **16-Line IndoPak** (`548` pages, `DigitalKhattIndoPak`)
  - **Uthmani Script** (`604` pages, `DigitalKhattUthmani`)
- **Daily Tracking & Completion Lock**:
  - Missed days pause your pointer on the unfinished target instead of stacking multiple days.
  - Rest days skip assignments and incur no penalties.
  - Marking a track complete shows a confirmation warning that it cannot be undone (with a persistent *"Don't show this again"* checkbox) and locks the day's completion.
  - Each track screen shows the last **7** tracking records with a **Previous** button to load older records, plus a 14-day progress chart.
- **Penalty-Free Mode & First-Friday Reset**:
  - Penalty settings can be changed once per calendar month in **Settings**.
  - When Penalty-Free mode is active, fine UI is hidden across Home and track screens.
  - When penalties are enabled, unpaid fines can only be reset on the **1st Friday** of the month (with a prompt encouraging charity or voluntary developer support).
- **Muraja'ah Notes** (`lib/screens/notes_screen.dart`):
  - Local notes with **Mutashabihat**, **Weak Spot**, and **General** categories.
  - Synced **Para ↔ Surah ↔ Ayah** filters in both the filter bar and note editor.
- **Maghrib Notifications**:
  - Schedules up to 14 upcoming unique daily local notifications (with exact-alarm fallback to inexact alarms if exact alarms aren't permitted).
- **Light, Dark & System Themes**:
  - Configurable from Settings or the Home app bar.

## How Revision Tracks Work (Step by Step)

> **Note:** Muraja'ah has **no** live, audio/video, or network streaming. Your daily routine is organized into up to three sequential **revision tracks** (`HifzSection` in `lib/models/hifz_models.dart`), scheduled locally by `lib/services/schedule_engine.dart`.

| Track | Meaning in the App | What It Assigns |
| --- | --- | --- |
| **Sabaq** | New Memorization | Today's slice of ayahs evenly divided across active days from your selected Paras |
| **Sabqi** | Current Para Review | Previously covered ayahs of the current Para (plus today's Sabaq after Sabaq is marked complete) |
| **Manzil** | Prior Paras Review | One completed Para per active day, rotating through eligible Paras in your chosen order |

### Step-by-Step Usage Flow

1. **Create your plan (first launch)** — Select which Paras to include (1–30), pick **First Para** or **Last Para** direction, choose a track preset, set the track order (when 2+ tracks are enabled), pick a duration and one weekly rest day, choose your script and Maghrib reminder time, and choose Penalty or Penalty-Free mode.
2. **Start at the first unlocked track** — On **Home**, open the first track marked **Pending** (tracks unlock strictly in your chosen order; later tracks show **Locked** until earlier assigned tracks are completed).
3. **Read and mark complete** — Tap **Read `<Track>`** to open the Mushaf reader with today's target highlighted, then tap **Mark `<Track>` Done** (or **Mark `<Track>` Complete** on the track screen). Confirm the dialog—once completed, it is locked.
4. **Move to the next track** — Completing a track immediately unlocks the next track in your order. If both **Sabaq** and **Sabqi** are enabled, completing Sabaq also carries today's newly covered ayahs into **Sabqi** (`ScheduleEngine.applySabqiCarryIn`).
5. **Finish before Maghrib** — If any assigned track is still pending at Maghrib, an urgent banner and local notification remind you. Unfinished targets pause at the exact missed portion for the next active day instead of stacking multiple days.

### Examples

- **Full 3-track plan (`Sabaq → Sabqi → Manzil`):** On Day 1 of a fresh Para 1 start, **Sabaq** opens first; **Sabqi** receives today's Sabaq once Sabaq is completed; **Manzil** activates once Para 1 is finished and rotates completed Paras day by day.
- **Manzil-only plan (`Manzil`):** Immediately rotates through all of your selected Paras (one Para per active day), in **First Para to Last** or **Last Para to First** order.
- **Custom order (`Manzil → Sabaq`):** On Day 1 when no Para is completed yet, empty **Manzil** does not block **Sabaq**. Once a Para is completed, **Manzil** unlocks first and must be completed before **Sabaq** unlocks.

### Verified Caveats

- **Completion lock:** Once a track is marked complete for the day, there is no undo/incomplete toggle.
- **Empty early tracks:** When **Sabaq** is enabled, **Manzil** stays empty (`None`) until at least one Para is completed, and **Sabqi** stays empty on the very first day of a Para until **Sabaq** is completed.
- **Rest days:** Your chosen weekly rest day assigns no targets and charges no fines.
- **Non-stacking resume:** Missing one or more active days pins the unfinished target as a single daily assignment rather than combining multiple days (fines still accumulate per missed active day when penalties are enabled).
- **Single-track UI:** When only **Sabaq** or only **Manzil** is enabled, the **Revision Ratio** card on **Home** is hidden.
- **Track editing:** The onboarding wizard sets your selected Paras, direction, tracks, order, and duration. In **Settings**, you can change the **Weekly Rest Day**, script, theme, Maghrib reminder time, and (once per month) penalty settings.

## UI Overview

> No screenshots are currently committed in this repository.

The app is organized around a bottom navigation bar (`lib/main.dart`) with:

- **Home** (`lib/screens/home_dashboard_screen.dart`) — Progress ring, active day badge, fine/penalty-free status, Revision Ratio bar (shown when more than one track is active), urgent Maghrib banner when past Maghrib with incomplete targets, and today's track cards.
- **Track Tabs** (`lib/screens/section_detail_screen.dart`) — Dedicated **Sabaq**, **Sabqi**, and/or **Manzil** screens with target summary, reader button, completion lock, fine card (when enabled), 14-day chart, and paginated history.
- **Quran Reader** (`lib/screens/quran_reader_screen.dart`) — RTL Mushaf `PageView` with strict single-line rendering, target highlighting, target-focus list view, script switcher, font-size menu, and completion button.
- **Notes** (`lib/screens/notes_screen.dart`) — Search bar, synced Para/Surah/Ayah filters, category chips, note cards, and bottom-sheet editor.
- **Settings** (`lib/screens/settings_screen.dart`) — Grouped into **Quran & Display**, **Schedule & Plan**, **Reminders**, **Accountability**, **Backup & Restore**, and **About Me**.

## Quick Start

### Prerequisites

- **Flutter** (with Dart SDK `>=3.4.0 <4.0.0`, per `pubspec.yaml`)
- **Android Studio / Android SDK** (with Java 17; `compileOptions` in `android/app/build.gradle.kts` target Java 17)
- A connected Android device or emulator

### Run Locally

```bash
git clone https://github.com/DarkestDK/Muraja-ah.git
cd Muraja-ah
flutter pub get
flutter run
```

### Run Analysis & Tests

```bash
flutter analyze
flutter test
```

## Build an Android APK

- **Debug APK:**
  ```bash
  flutter build apk --debug
  ```
  Output: `build/app/outputs/flutter-apk/app-debug.apk`

- **Release APK:**
  ```bash
  flutter build apk --release
  ```
  Output: `build/app/outputs/flutter-apk/app-release.apk`

> **Signing note:** `android/app/build.gradle.kts` currently signs `release` builds with the **debug** signing config (`signingConfigs.getByName("debug")`). Configure your own keystore and `android/key.properties` before distributing on app stores. Never commit keystores or `key.properties`.

## Backup & Restore Behavior

Implemented in `lib/services/backup_service.dart` and `android/app/src/main/kotlin/com/murajaah/hifz/murajaah_hifz/MainActivity.kt`.

- **Auto Backup (Android):** Automatically runs after onboarding, completing a track, and resetting fines. Saves and overwrites `murajaah_auto_backup.json` inside a `Muraja'ah` folder:
  - If you pick a custom folder (**Settings → Backup & Restore → Choose Folder**), it writes via Android's persisted Storage Access Framework (SAF) URI.
  - Otherwise, it writes to user-accessible `Documents/Muraja'ah/murajaah_auto_backup.json` (via `MediaStore` on Android 10+, or the public `Documents` directory on older Android), falling back to app-scoped storage (`getExternalFilesDir` / `filesDir`) if needed.
- **Startup Restore Prompt:** On a fresh install or empty database, the app checks for an existing `murajaah_auto_backup.json` (persisted SAF folder → `Documents/Muraja'ah` → app storage) and prompts to restore it before starting setup.
- **Manual Export / Import:** Use **Export** (system save dialog) and **Import** (system file picker) in **Settings → Backup & Restore** to move JSON backups manually.

What is included in a backup JSON (`schemaVersion: 2`): `studyPlan`, `sectionLogs`, `fines`, `notes`, and `appPrefs`.

## Known Limitations

- **Android Scoped Storage on Reinstall:** On Android 11+, after uninstalling and reinstalling the app, Android may prevent the new install UID from automatically reading files written by the previous install in `Documents/Muraja'ah`. If auto-detection does not prompt on startup, restore manually via **Settings → Backup & Restore → Import**.
- **Android-Only Native Channels:** Automatic backup, SAF folder selection, startup backup detection, and opening external links (`ACTION_VIEW`) are implemented in Android (`MainActivity.kt`). iOS/desktop targets do not yet implement those `MethodChannel` handlers.
- **Debug Signing on Release Builds:** Release builds use debug signing keys by default until a release keystore is configured locally.
- **Built-in Sunset City Presets:** Automatic Maghrib calculation uses 16 built-in city presets; other locations should use **Manual Time**.
- **No Cloud Sync:** All data is strictly local; there is no account or multi-device sync.
- **Flutter 3.50+ Deprecation Info:** On newer Flutter toolchains (e.g., Flutter 3.50.x), `flutter analyze` reports `deprecated_member_use` info notices for `package:flutter/material.dart` in favor of `package:material_ui/material_ui.dart`.

## Project Structure

```text
lib/
  main.dart                 # App entry point and bottom-nav shell
  models/                   # StudyPlan, SectionLog, FineRecord, HifzNote, Quran models
  screens/                  # Onboarding, Home, Section detail, Reader, Notes, Settings
  services/                 # AppState, SQLite DB, schedule, accountability, backup, notifications
  theme/                    # Light and dark color themes
  utils/                    # Date and time formatting helpers
  widgets/                  # Progress ring, ratio bar, chart, script switcher, confirm dialog
assets/
  data/                     # Quran metadata, text, and Uthmani/IndoPak16 page layouts
  fonts/                    # DigitalKhattUthmani, DigitalKhattIndoPak, Bismillah
test/
  app_widget_test.dart
  quran_repository_test.dart
  schedule_and_accountability_test.dart
```

## License

No license file is currently included in this repository. Please check with the repository owner before redistributing or reusing code/assets.
