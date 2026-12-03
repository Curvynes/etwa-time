# Changelog

## 1.0.0-beta.16
- Upgraded Extranet WebView grade automation (`ExtranetWebViewAutomation` + `ExtranetWebViewGradeSyncPage`) to handle BBCAG Extranet's cross-origin `legacy.extranet.bbcag.ch` iframe architecture, wait for `compatAuthService` iframe activation, follow legacy add-grade links cleanly (`navigateTo`), and support module dropdowns and sixtieth/fraction/percentage weight selects.
- Extracted shared `TamGradeFixDialog` with persisted store overrides (`AppStore.setTamSyncManualOverride`) including module, weight, grade, comment, date, and semester editing from both the review sheet and inside the live WebView workflow.

## 1.0.0-beta.15
- Added in-app fixing (`Korrigieren / Fix`) inside `TamExtranetSyncSheet` so uncertain TAM exams (unclear module/category, missing weight, or grade adjustment) can be fixed right in the app and promoted into the transfer queue.
- Replaced API-only TAM -> Extranet grade submission with an in-app Extranet WebView automation workflow (`ExtranetWebViewGradeSyncPage` + `ExtranetWebViewAutomation`) that fills Extranet GradeBook forms via JavaScript DOM automation and optionally auto-saves, with no write API required.

## 1.0.0-beta.14
- Fixed `PathNotFoundException` (`extranet_snapshot_v1.json`) caused by concurrent cache writes between the foreground app and background refresh worker by switching to isolate-unique temp files and atomic rename-first writes, plus serialized cache removal.
- Added an explicit opt-in toggle and dedicated full-screen disclaimer page (`TamAutoTransferDisclaimerPage`) before enabling TAM -> Extranet automatic grade transfer, clearly stating that the developer does not condone anything that happens or accept responsibility if anything breaks.

## 1.0.0-beta.13
- Fixed Android home screen and lock screen widget previews by adding realistic dark-mode preview layouts (`previewLayout`) and high-res PNG previews (`previewImage`) across all 9 widgets.
- Fixed Android lock screen widgets (`L1`, `L2`, `L3`) failing to load due to non-`@RemoteView` `<View>` separators causing `InflateException`, added `initialKeyguardLayout` + R8 keep rules, added vector ring fallbacks for `L2`, and upgraded the `L4` Live Card notification channel for Android 12-16 lock screens.
- TAM -> Extranet grade fill now refreshes and checks live Extranet grades before displaying and submitting, matches canonical TAM/Extranet subject names 1-to-1, skips existing grades automatically, and lists already-synced entries inside the review sheet.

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
