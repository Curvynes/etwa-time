# BbcStudent — Native iOS Student Dashboard for BBCAG

A minimalist, native iOS 17+ SwiftUI application unifying **BBCAG Extranet** and **BBCAG Moodle** into one Swiss-designed student dashboard for personal iPhone use.

## Sections

- **Dashboard:** Today's schedule & upcoming events, key figures (hours today, flextime balance, latest grade, upcoming Moodle deadlines), recent announcements/notifications, and quick access to courses.
- **Grades:** Chronological and module-grouped Extranet grades with strict Swiss pass/fail boundary (`< 4.0`), explicit weighting transparency (averages are only computed when official weights exist in API data), Moodle course totals when available, and an authenticated **Extranet Web View** link to the full GradeBook.
- **Working Hours:** Today's time intervals, active interval indicator, weekly/monthly logged totals vs. active calculation-base targets, flextime/vacation/compensation balances, monthly completion history (with PDF report links), and an authenticated **Extranet Web View** link to time recording.
- **Calendar:** Unified Agenda (default), Week, and Month views combining Moodle calendar events, Moodle assignment deadlines, Extranet recurring school days, and an optional `.ics` school timetable feed.
- **Courses:** Searchable Moodle courses with native QuickLook preview/download for course materials (`QLPreviewController`), assignment deadlines, course announcements, and Moodle Web View fallback.
- **Settings:** Independent Extranet and Moodle connection status, last sync timestamps, manual refresh, `.ics` timetable URL configuration, Light/Dark/System appearance, cache inspection/clearing, and logout.

## Architecture & Security

- **Language & Frameworks:** Swift 5, SwiftUI (`@Observable`, iOS 17+), `URLSession` (`async/await`), `ASWebAuthenticationSession`, `WebKit`, `QuickLook`, `CryptoKit`, `Security` (Keychain), `Network` (`NWPathMonitor`). Zero third-party dependencies.
- **On-Device Security:** All OAuth 2.0 tokens (`ExtranetToken`) and Moodle Web Services tokens (`MoodleSession`) are stored exclusively in the iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). Cached snapshots are stored locally in Application Support with iOS file protection and wiped on logout/cache clear.
- **Truthful Data & Fallbacks:** Never fabricates grades, hours, events, or averages. Clearly distinguishes live data, cached snapshots, and authenticated web view fallbacks.

## Documentation

- [Platform Research & Limitations](docs/PLATFORM_RESEARCH.md) — Verified auth flows, REST/Moodle WS endpoints, and documented limitations.
- [Installation & Sideloading Guide](docs/INSTALLATION.md) — Building with Xcode on macOS or sideloading from Windows using the included GitHub Actions workflow.
- [Laptop & Browser Preview Setup](docs/IOS_PREVIEW_WORKFLOW.md) — Running the local Windows UI preview and reusable GitHub Actions + Appetize.io Simulator previews.

## Regenerating the Xcode Project

If you add or remove Swift files or resources, run:

```bash
python scripts/generate_xcodeproj.py
```

Or use [XcodeGen](https://github.com/yonaskolb/XcodeGen) with `project.yml`:

```bash
xcodegen generate
```
