# Etwa Time

Unofficial student dashboard app by **etwa** that brings **BBCAG Extranet**, **BBCAG Moodle**, **TAM Intranet**, **Microsoft 365 / Outlook**, **SBB**, and local **weather** into one app.

Currently built for **Android 8.0+ (APK)**, with iOS coming soon.

- **Download:** https://curvynes.github.io/etwa-time/
- **Releases:** https://github.com/Curvynes/etwa-time/releases
- **Privacy:** https://curvynes.github.io/etwa-time/privacy.html

## Features

- **Dashboard:** Customizable overview with today's schedule, live SBB commute connections (`transport.opendata.ch`), and MeteoSwiss / Open-Meteo weather.
- **Grades:** Vocational school, Bbc, and BMS grades with promotion check, manual grade entry, and calculator.
- **Working Hours:** Logged intervals, flextime balance, vacation balance, and monthly overview from BBCAG Extranet.
- **Calendar:** Agenda, Week, and Month views combining TAM Intranet timetable, selected Outlook calendars, Moodle deadlines, and optional local device calendars.
- **Courses:** Searchable Moodle courses, assignments, and materials.
- **In-App Updater:** Checks GitHub Releases for new APKs, verifies the SHA-256 digest before install, and launches the Android package installer from **Einstellungen -> Allgemein -> Nach Updates suchen**.

## Privacy & Local Storage

- No developer backend, no trackers, and no user accounts with **etwa**.
- Session tokens and saved credentials stay encrypted on your device via `flutter_secure_storage` (Android Keystore / EncryptedSharedPreferences).
- App preferences and cached snapshots stay in local storage and can be wiped anytime under **Einstellungen -> Allgemein -> Alle lokalen Daten löschen**.
- When you connect services or check for updates, your device connects directly to those providers (BBCAG, TAM, Microsoft, SBB / OpenData, MeteoSwiss / Open-Meteo, GitHub). See the full [Privacy page](https://curvynes.github.io/etwa-time/privacy.html).

## Tech Stack & Local Development

- **Framework:** Flutter / Dart (`>=3.5.0 <4.0.0`) with an Android Kotlin native bridge (isolated SSO WebView, APK installer handoff).

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --dart-define=ETWA_GITHUB_REPO=Curvynes/etwa-time
```

## Releases & Website

- [Android Release APK workflow](.github/workflows/android-release.yml) runs `flutter analyze`, `flutter test`, and builds a signed release APK on version updates pushed to `main` (and manual dispatch).
- `docs/` hosts the static GitHub Pages download and privacy site (`index.html`, `privacy.html`).

## Disclaimer & License

Independent, unofficial student project by **etwa**. Not affiliated with BBCAG, TAM, SBB, or Microsoft.

Licensed under the [MIT License](LICENSE).
