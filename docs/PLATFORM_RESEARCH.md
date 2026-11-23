# BBCAG Student Platform Research & Technical Constraints

This document records the live platform behavior observed directly on **BBCAG Extranet**, **BBCAG Moodle**, and **berufsbildungscenter.ch** prior to implementing the app. No endpoints, data structures, or authentication behaviors were guessed.

## 1. BBCAG Extranet (`https://extranet.bbcag.ch`)

### Authentication (`OAuth 2.0 Authorization Code + PKCE`)
Runtime config fetched from `https://extranet.bbcag.ch/assets/config/config.json`:
- `authProvider` / `apiBaseUrl`: `https://api.extranet.bbcag.ch`
- `clientId`: `7R6bulmurfMbXsYQUdOKa1Hg9Z3I5QNq`
- `host`: `https://extranet.bbcag.ch`
- `accountFrontendUrl`: `https://account.bbcag.ch`
- `legacyFrontendUrl`: `https://legacy.extranet.bbcag.ch`

Observed OAuth endpoints:
- Authorize: `GET https://api.extranet.bbcag.ch/oauth/auth` (`response_type=code`, `scope=openid profile`, `code_challenge_method=S256`) -> redirects to `https://account.bbcag.ch/flow/...`
- Token / Refresh: `POST https://api.extranet.bbcag.ch/oauth/token` (`grant_type=authorization_code` or `grant_type=refresh_token`)
- Logout: `GET https://api.extranet.bbcag.ch/oauth/logout`

**Verified constraint:** Probing `/oauth/auth` with a custom scheme (`bbcstudent://callback`) returns `302 -> https://account.bbcag.ch/flow/error?type=auth&code=invalid_request`. Only the registered `https://extranet.bbcag.ch` redirect URI is accepted by the server. Therefore `BbcStudent` presents an in-app `WKWebView` (`ExtranetOAuthWebView`) that runs the unmodified BBCAG login flow (including MFA/passkeys) and intercepts only the final `?code=...&state=...` redirect to `https://extranet.bbcag.ch` to perform the PKCE token exchange natively.

The returned JWT access token includes `sub` and `extra_person` (the student's Extranet Person PID).

### Verified REST Endpoints (`https://api.extranet.bbcag.ch`)
- `GET /api/person/v1/person/{personId}?expand=relatedResources,additionalInformation`
- `GET /api/gradebook/v1/gradebook?personId={personId}&per_page=100`
- `GET /api/gradebook/v1/grade?personId={personId}` (`id`, `personId`, `moduleId`, `grade`, `createdAt`, optional `weight`/`semester`/`comment`)
- `GET /api/gradebook/v1/module?pids={csv}` (`id`, `name`)
- `GET /api/timesheet/v1/timesheet?personId={personId}&expand=lastreleased,unreleased`
- `GET /api/timesheet/v1/records/today` (`id`, `interval: { from, to, manualFrom, manualTo }`)
- `GET /api/timesheet/v1/records?personId={personId}&startTime={ISO}&endTime={ISO}`
- `GET /api/timesheet/v1/completion?userId={personId}&expand=accounts&sort_by=affectingDate&sort_order=DESC&per_page=200`
  - Returns `affectingDate`, `state` (`open`/`completed`/`rejected`/`released`), `completedAt`, `releasedAt`, `frontendUrl`, `reportUrl`, and `accounts` (`worktime`, `vacation`, `compensation`) where `computed` is returned in **seconds**.
- `GET /api/timesheet/v1/timesheet/{timesheetId}/calculationbase`
  - Returns `validFrom`, `validUntil`, `workModelName`, `calendarName`, `workTimePercentage`, `timebaseInMinutes` (daily target; weekly target is `timebaseInMinutes * 5`), `numberOfVacationDaysPerYear`.
- `GET /api/person/v1/notification?page=1&per_page=25`

### Verified Extranet Limitations
1. **No Lesson Timetable / Calendar REST API:** Extranet only exposes recurring school day patterns (`MON_TUE`, `THU_FRI`, `BBC`) on the person profile. For detailed school lesson schedules, `BbcStudent` supports an optional HTTPS `.ics` timetable feed in Settings.
2. **No Institution Grade Weighting API:** Extranet's REST `/api/gradebook/v1/grade` returns individual grades; weighting/rounding rules live in the legacy GradeBook matrix. `BbcStudent` therefore never invents equal-weight GPAs and provides an authenticated `Extranet Web View` link directly to `/gradebook/show/my`.
3. **Read-only Working Hours Integration:** Time punching/editing is intentionally directed to `https://extranet.bbcag.ch/timesheet/record` inside the authenticated web fallback rather than mutating records from an unverified client.

---

## 2. BBCAG Moodle (`https://moodle.bbcag.ch`)

### Authentication
Verified via `POST https://moodle.bbcag.ch/lib/ajax/service-nologin.php?info=tool_mobile_get_public_config`:
- `enablewebservices = 1`
- `enablemobilewebservice = 1`
- `typeoflogin = 3` (embedded/browser SSO supported)
- `identityproviders`: Office 365 OIDC (`https://moodle.bbcag.ch/auth/oidc/?source=loginpage` -> `login.microsoftonline.com`, `domain_hint=bbcag.ch`)
- `showloginform = 1` (local Moodle login form also enabled)

Implemented flows:
1. **Primary (Microsoft 365 / SSO):** `ASWebAuthenticationSession` opening `https://moodle.bbcag.ch/admin/tool/mobile/launch.php?service=moodle_mobile_app&passport=<random>&urlscheme=bbcstudent`. Moodle redirects back to `bbcstudent://token=<base64(md5(wwwroot + passport):::wstoken:::privatetoken)>`, verified via MD5 before storing `wstoken` in Keychain.
2. **Fallback (Local Account):** `POST https://moodle.bbcag.ch/login/token.php` (`service=moodle_mobile_app`). Password is discarded immediately; only `wstoken` is stored.

### Verified Web Services (`POST https://moodle.bbcag.ch/webservice/rest/server.php`)
- `core_webservice_get_site_info`
- `core_enrol_get_users_courses`
- `core_course_get_contents` (sections, modules, downloadable files authenticated via `token=<wstoken>`)
- `mod_assign_get_assignments`
- `mod_forum_get_forums_by_courses` + `mod_forum_get_forum_discussions` (filtering `type == "news"` for announcements)
- `core_calendar_get_calendar_upcoming_view` & `core_calendar_get_calendar_monthly_view`
- `gradereport_overview_get_course_grades` (optional; ignored cleanly if restricted)

**Error handling rule:** Moodle returns HTTP `200 OK` even for token/permission errors inside JSON (`{"exception": "...", "errorcode": "...", "message": "..."}`). `MoodleAPIClient` inspects every response for `errorcode` before decoding DTOs.

---

## 3. Design Tokens (`https://berufsbildungscenter.ch` & `https://bbc-brandportal.webflow.io`)

Extracted directly from `berufsbildungscenter.ch`, `extranet.bbcag.ch`, and the official BBC Brand Portal («Room to Grow»):
- **Typography:** `Titillium Web` (Regular, SemiBold, Bold TTF bundled under `BbcStudent/Resources/Fonts/`)
- **Grundfarben & Interior Palette:** Purple `#302683` (`#8E84F5` dark), Pink `#AF1280` (`#E673BF` dark), Victory Green `#95C11E` / `#009640` (`#4CD980` dark), Light Blue `#4FAEE6`, Dark Blue `#2C67AE`, Mystic Blue `#0069B4`, Interior Blue `#0089B6`, Interior Green `#006B47`, Interior Red `#E8393B`
- **Purposeful 135° Brand Gradients:**
  - *Mystic Blue* (`#0069B4 -> #302683`): Dashboard Overview & Grades hero headers
  - *Victory Green* (`#009640 -> #006B47`): Working Hours hero header & progress bar
  - *Innovation Blue* (`#4FAEE6 -> #2C67AE`): Calendar active day indicators & Extranet accent
  - *Inspirational Purple* (`#AF1280 -> #302683`): Moodle Course detail headers & Moodle accent
- **Surfaces & Schreibregeln:** Softer glare-free Light (`#F4F5F8` / `#FFFFFF` / `#E6E9EF`) and Dark (`#0D0F14` / `#161922` / `#2A303E`) surfaces with `16pt` container radii, capsule pill badges (`999pt`), `3.5pt` color-coded source indicator bars, tabular numerals (`.monospacedDigit()`), and Swiss `d.M.yyyy` / `H:mm` date/time formatting without leading zeros.
