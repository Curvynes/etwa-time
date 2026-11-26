# Installing BbcStudent on Your iPhone

This guide explains how to extract the `BbcStudent` iOS source archive on a Mac, configure automatic Xcode signing with your Apple ID, deploy the app to your iPhone, and run the unit tests.

---

## 1. Archive Contents

Extracting `BbcStudent-iOS-Source.7z` produces the complete, self-contained Xcode project with zero third-party package dependencies:

- `BbcStudent/` - Native Swift 5 / SwiftUI iOS 17+ application source code, `Resources/Info.plist`, `Resources/Assets.xcassets` (app icon and colors), and bundled Titillium Web fonts (`Resources/Fonts/`).
- `BbcStudentTests/` - `XCTest` unit test suite covering domain logic, API decoding, calendar aggregation, weather/SBB transport, background refresh policy, and production hardening tests.
- `BbcStudent.xcodeproj/` - Pre-generated Xcode 15/16 project (`project.pbxproj` and shared `xcshareddata/xcschemes/BbcStudent.xcscheme`), configured with `CODE_SIGN_STYLE = Automatic`, `IPHONEOS_DEPLOYMENT_TARGET = 17.0`, and no hardcoded `DEVELOPMENT_TEAM` or user-specific `xcuserdata`.
- `INSTALL_ON_IPHONE.md` - This deployment and verification guide.

---

## 2. Requirements

- **Mac:** macOS with **Xcode 15** or **Xcode 16+** installed (from the Mac App Store or Apple Developer).
- **iPhone:** Running **iOS 17.0 or later**.
- **Cable / Connection:** USB-C or Lightning cable to connect your iPhone to your Mac (wireless debugging in Xcode can also be enabled after initial USB pairing).
- **Apple ID:** Signed in under **Xcode -> Settings -> Accounts**. Either a **free Apple ID (Personal Team)** or a **paid Apple Developer Program** account works.
- **`.7z` Extractor (macOS):** Built-in macOS Archive Utility does not open `.7z` files. Install a free extractor such as **Keka**, **The Unarchiver**, or Homebrew `p7zip` / `sevenzip`.

---

## 3. Step-by-Step Xcode Deployment to iPhone

### Step 1: Extract the `.7z` Archive on Your Mac
Unpack `BbcStudent-iOS-Source.7z` into a normal folder (for example on Desktop or in `~/Developer`):

- **GUI:** Open `BbcStudent-iOS-Source.7z` with **Keka** or **The Unarchiver**.
- **Terminal:**
  ```bash
  7z x BbcStudent-iOS-Source.7z -oBbcStudent-iOS-Source
  cd BbcStudent-iOS-Source
  ```
Verify that `BbcStudent/`, `BbcStudentTests/`, `BbcStudent.xcodeproj/`, and `INSTALL_ON_IPHONE.md` are inside the folder.

### Step 2: Open `BbcStudent.xcodeproj` in Xcode
Double-click `BbcStudent.xcodeproj` (or run `open BbcStudent.xcodeproj` in Terminal).

- The shared `BbcStudent` scheme (`BbcStudent.xcodeproj/xcshareddata/xcschemes/BbcStudent.xcscheme`) loads automatically.
- Because the app uses only native Apple iOS frameworks, Xcode does not need to download Swift packages.

### Step 3: Configure Signing & Capabilities
1. In Xcode's left Project Navigator, click the root **BbcStudent** project icon.
2. Select the **BbcStudent** target and open the **Signing & Capabilities** tab.
3. Confirm **Automatically manage signing** is checked.
4. In the **Team** dropdown, select your Apple ID / Personal Team (if empty, click **Add an Account...** or open **Xcode -> Settings -> Accounts**).
5. **Update the Bundle Identifier if prompted (required for most free Apple IDs):**
   - The default Bundle Identifiers are `ch.bbcag.student.dashboard` (`BbcStudent`) and `ch.bbcag.student.dashboard.tests` (`BbcStudentTests`).
   - Apple requires Bundle Identifiers to be globally unique across all registered developer accounts. If Xcode shows a signing error that `ch.bbcag.student.dashboard` cannot be registered to your Personal Team, change **Bundle Identifier** on **BbcStudent** to a unique reverse-DNS name of your own (for example `com.<yourname>.bbcstudent` or `ch.<yourname>.bbcstudent`).
   - Then select the **BbcStudentTests** target -> **Signing & Capabilities**, select the same **Team**, and set its **Bundle Identifier** to match (for example `com.<yourname>.bbcstudent.tests`).
6. **Verify Capabilities (`Background Modes`):**
   - Under **Signing & Capabilities** on the `BbcStudent` target, **Background Modes** appears automatically with **Background fetch** checked (configured via `UIBackgroundModes: fetch` and `BGTaskSchedulerPermittedIdentifiers: ch.bbcag.student.refresh` in `BbcStudent/Resources/Info.plist`).
   - Background Fetch is an `Info.plist`-only capability and requires no `.entitlements` file or paid portal entitlement, so it signs cleanly with both free Personal Teams and paid developer accounts.
   - Leave the `bbcstudent` URL scheme in `BbcStudent/Resources/Info.plist` unchanged, because Moodle Microsoft 365 SSO redirects back to the app via `bbcstudent://`.

#### Free Apple ID vs. Paid Apple Developer Program
- **Free Apple ID (Personal Team):** Provisioning profiles expire after **7 days**. Once expired, iOS prevents launching the app until you connect your iPhone to your Mac and run **`Cmd+R`** in Xcode again (your Keychain login tokens and cached data remain intact unless you delete the app). Apple also limits free Personal Teams to **3 active sideloaded apps** per iPhone.
- **Paid Apple Developer Program ($99/year):** App signatures remain valid for **1 year** with no 3-app cap.

### Step 4: Prepare Your iPhone
1. Connect your iPhone to your Mac with a USB-C or Lightning cable.
2. Unlock your iPhone and tap **Trust** on the "Trust This Computer?" prompt, then enter your passcode.
3. Enable **Developer Mode** on your iPhone (required on iOS 16+ / 17+):
   - Open **Settings -> Privacy & Security -> Developer Mode**.
   - Toggle **Developer Mode** on and restart your iPhone when prompted.
   - After rebooting, confirm turning on Developer Mode when asked.
4. *(Optional wireless debugging)* Once your iPhone has connected over USB, you can open **Window -> Devices and Simulators** in Xcode, select your iPhone, and enable **Connect via network** for future builds over Wi-Fi.

### Step 5: Build and Install on iPhone (`Cmd+R`)
1. In Xcode's top toolbar, confirm the **BbcStudent** scheme is selected.
2. Click the run destination selector next to the scheme and choose your physical **iPhone**.
3. Press **`Cmd+R`** (or click the **Run** play button) to compile and install `BbcStudent` onto your iPhone.

### Step 6: Trust Your Developer Certificate on First Launch
When installing with a free Personal Team or ad-hoc development profile, iOS blocks launching the app until you trust your certificate once:

1. On your iPhone, open **Settings -> General -> VPN & Device Management**.
2. Under **Developer App**, tap your Apple ID profile.
3. Tap **Trust "<Your Apple ID>"** and confirm **Trust**.
4. Open **BbcStudent** from your Home Screen (or press **`Cmd+R`** in Xcode again).
5. When prompted at runtime, allow **Notifications** (optional, for local grade/lesson/train alerts) and **Calendar access** (optional, if you want iOS/Outlook calendar sync).

---

## 4. Running Unit Tests in Xcode (`Cmd+U`)

1. In Xcode's run destination selector, choose an **iPhone Simulator** running iOS 17.0 or later (for example **iPhone 15** or **iPhone 16**).
2. Press **`Cmd+U`** (or choose **Product -> Test** from the menu bar).
3. Xcode builds `BbcStudent` and runs all tests in the `BbcStudentTests` target.

---

## 5. External Services & Credentials

`BbcStudent` contains **no compiled-in API keys, client secrets, or student passwords**. All personal accounts are signed in directly on your iPhone during first-launch onboarding or anytime under **Settings -> Connections**:

| Service | Endpoint / Mechanism | Credentials Needed |
| --- | --- | --- |
| **BBCAG Extranet** | `extranet.bbcag.ch` / `api.extranet.bbcag.ch` via OAuth 2.0 PKCE (`S256`) | Student's own BBCAG Extranet login during onboarding or **Settings -> Connections** |
| **BBCAG Moodle** | `moodle.bbcag.ch` via Microsoft 365 Mobile SSO (`bbcstudent://` callback) or local Moodle token exchange | Student's own BBCAG / Microsoft 365 account during onboarding or **Settings -> Connections** |
| **TAM Intranet** | `intranet.tam.ch/<school>/` school portal, optional `.ics` feed URL, and authenticated web sync | Student's own Sek II school TAM credentials during onboarding or **Settings -> Connections** |
| **SBB Public Transport** | Public Swiss OpenData Transport API (`transport.opendata.ch/v1/`) | None (no API key required) |
| **Weather** | Public MeteoSwiss (`app-prod-ws.meteoswiss-app.ch`) and Open-Meteo (`geocoding-api.open-meteo.com`, `api.open-meteo.com`) APIs | None (no API key required) |
| **Apple EventKit Calendars** | Native iOS `EventKit` (`NSCalendarsFullAccessUsageDescription`) reading calendars already synced in iOS Settings (e.g., iCloud or Outlook / Exchange) | Runtime iOS permission prompt during onboarding or under **Settings -> Connections** |

- Session tokens (`ExtranetToken`, `MoodleSession`) are stored exclusively in the on-device iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` so authorized background refresh checks can read tokens after first device unlock).
- `BbcStudent/Resources/Info.plist` omits `NSAllowsArbitraryLoads`, so iOS enforces strict App Transport Security (HTTPS-only connections).

---

## 6. Verification Scope (Windows Static Checks vs. macOS Xcode)

This package was prepared and statically verified on Windows (`xcodebuild` is only available on macOS):

- **Verified statically on Windows during release packaging (via the repository's `scripts/generate_xcodeproj.py` and `scripts/verify_project.py`, omitted from the `.7z` archive):**
  - Deterministic generation of `BbcStudent.xcodeproj/project.pbxproj` and `BbcStudent.xcodeproj/xcshareddata/xcschemes/BbcStudent.xcscheme` with `CODE_SIGN_STYLE = Automatic`, zero hardcoded `DEVELOPMENT_TEAM`, `IPHONEOS_DEPLOYMENT_TARGET = 17.0`, clean bundle IDs (`ch.bbcag.student.dashboard` and `ch.bbcag.student.dashboard.tests`), and `TEST_HOST` configuration.
  - `BbcStudent/Resources/Info.plist` validation: `bbcstudent` URL scheme, `UIAppFonts` matching the three bundled `TitilliumWeb-*.ttf` fonts, strict ATS HTTPS, `NSCalendarsFullAccessUsageDescription`, `NSCalendarsUsageDescription`, `UIBackgroundModes` (`fetch`), and `BGTaskSchedulerPermittedIdentifiers` (`ch.bbcag.student.refresh`).
  - `Assets.xcassets` JSON integrity and `AppIcon-1024.png` (1024x1024 PNG) validation.
  - Full `pbxproj` object/build-phase reference checks, `xcscheme` XML validation, Swift delimiter balance across all app and test files, Apple-only framework imports (zero third-party dependencies), and iOS 17 API / code hygiene rules.
- **Compiled and executed natively on macOS (your Mac + Xcode):**
  - Swift compilation (`swiftc` / `xcodebuild`), iOS 17+ SDK linking, SwiftUI runtime rendering, code signing and provisioning with your Apple ID, running `BbcStudentTests` on iOS Simulator (`Cmd+U`), and deploying to your physical iPhone (`Cmd+R`).

---

## 7. Troubleshooting

- **"Failed to register bundle identifier" in Xcode:** Change `PRODUCT_BUNDLE_IDENTIFIER` on both `BbcStudent` and `BbcStudentTests` under **Signing & Capabilities** to a unique reverse-DNS string (such as `com.<yourname>.bbcstudent` and `com.<yourname>.bbcstudent.tests`).
- **"Untrusted Developer" when opening the app on iPhone:** Go to **Settings -> General -> VPN & Device Management** on your iPhone and tap **Trust** on your Apple ID profile.
- **App stops opening after 7 days (free Apple ID):** Connect your iPhone to your Mac and run **`Cmd+R`** in Xcode again to renew the 7-day Personal Team provisioning profile.
- **Developer Mode option not visible on iPhone:** Connect your iPhone to your Mac with Xcode open first; iOS reveals **Settings -> Privacy & Security -> Developer Mode** once a development host is attached.
- **Moodle SSO stops in Safari instead of returning to BbcStudent:** Make sure `CFBundleURLSchemes` in `BbcStudent/Resources/Info.plist` still contains `bbcstudent`, or sign in using the local Moodle username/password option inside the Moodle connection sheet.
