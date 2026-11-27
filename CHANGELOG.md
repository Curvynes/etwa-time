# Changelog

## 1.0.0-beta.12
- Added TAM -> Extranet grade sync ("on your own risk") with automatic category/weight matching and clear manual review list for uncertain grades.
- Onboarding Step 4 now requires allowing seamless APK updates on Android and keeps Finish unhighlighted until notifications are enabled.
- Tapping an upcoming event or exam on the Overview now opens that exact day in Calendar with the event detail sheet.
- Added a "No trains / Edit train times" CTA inside the Train card (and Settings -> Notifications) when commute routes aren't configured yet.

## 1.0.0-beta.11
- Added native Android Home Screen widgets (W1 Next Lesson, W2 SBB Commute, W3 Work Hours, W4 Grades, W5 Daily Mix, W6 Full Day Agenda).
- Added Android Lock Screen widgets (L1 Inline row, L2 Circular gauges, L3 Compact card) and opt-in L4 Lock Screen Live Card under Settings -> Notifications.
- Added deep-link tab routing when tapping widgets (`bbcstudent://tab/...`).
- Added in-app release changelogs with a "View more / Mehr anzeigen" button on the Overview update banner and Settings update row.

## 1.0.0-beta.10
- Added top-tab Privacy / Datenschutz page (`https://curvynes.github.io/etwa-time/privacy.html`) and linked it inside Settings -> About.

## 1.0.0-beta.9
- Restored in-app Moodle / Microsoft 365 SSO WebView with isolated POST-safe login handling and Microsoft Authenticator (`msauth://` / `intent://`) deep-link support.
