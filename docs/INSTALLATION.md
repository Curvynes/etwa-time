# Installing `BbcStudent` on Your iPhone

Because this app is for personal use outside the App Store, you can install it either directly from **Xcode on macOS** or from **Windows/macOS via Sideloading** using an `.ipa` built by GitHub Actions.

---

## Option A — Direct Install via Xcode (macOS)

### 1. Prerequisites
- A Mac with **Xcode 16+** (or Xcode 15.4+) installed.
- An Apple ID (a **free** Apple ID works; a paid Apple Developer Program account is not required).
- Your iPhone running **iOS 17.0 or later** and a USB/USB-C cable (or paired Wi-Fi debugging).

### 2. Configure Signing & Bundle Identifier
1. Open `BbcStudent.xcodeproj` in Xcode.
2. Select the **BbcStudent** project in the left navigator, then select the **BbcStudent** target.
3. Open **Signing & Capabilities**:
   - Check **Automatically manage signing**.
   - Select your **Team** (your personal Apple ID).
   - Change **Bundle Identifier** from `ch.bbcag.student.dashboard` to a unique reverse-DNS string of your own (for example: `ch.yourname.bbcstudent`), because free Apple ID provisioning requires a globally unique bundle ID.
   - Do the same for the **BbcStudentTests** target (`ch.yourname.bbcstudent.tests`).

### 3. Enable Developer Mode & Trust Certificate on iPhone
1. Connect your iPhone to the Mac and select it as the run destination in Xcode.
2. Press **Run (`Cmd + R`)**.
3. On iPhone (**iOS 17+**):
   - If prompted, enable **Developer Mode**: **Settings -> Privacy & Security -> Developer Mode -> On** (requires reboot).
   - Trust your signing certificate: **Settings -> General -> VPN & Device Management -> Apple Development: <your email> -> Trust**.
4. Press **Run** in Xcode again to launch `BbcStudent`.

### Free vs. Paid Apple Developer Signing Limits
- **Free Apple ID:** Apps expire every **7 days** and must be re-signed/re-installed from Xcode (or auto-refreshed if using SideStore/AltStore below), and a maximum of **3 sideloaded apps** can be active simultaneously.
- **Paid Apple Developer Program ($99/yr):** Apps stay signed for **1 year** with no 3-app cap.

---

## Option B — Sideloading from Windows (GitHub Actions + SideStore / AltStore / Sideloadly)

Because Xcode only runs on macOS, this repository includes `.github/workflows/ios-build.yml`, which builds an **unsigned `BbcStudent-unsigned.ipa`** automatically on GitHub's `macos-15` runner.

### Step 1: Build the `.ipa` on GitHub
1. Push this repository to a GitHub repository (private recommended).
2. Open the **Actions** tab on GitHub and run **iOS Build, Test & Unsigned IPA** (or push a commit to `main`).
3. Once finished, download the **`BbcStudent-unsigned-ipa`** artifact and unzip it to get `BbcStudent.ipa`.

### Step 2: Sideload to Your iPhone

#### Recommended for 7-Day Auto-Refresh: **SideStore** (or **AltStore**)
- **SideStore** refreshes apps directly over Wi-Fi on your iPhone (with a WireGuard loopback VPN) after initial USB setup from Windows/macOS, so you do not need to plug your iPhone into your PC every 7 days.
- Follow SideStore/AltStore's setup guide to install SideStore/AltServer on your iPhone, then open `BbcStudent.ipa` inside SideStore/AltStore to sign it with your Apple ID and install.
- Note: Keep **Enable URL scheme `bbcstudent`** intact when signing (SideStore/AltStore/Sideloadly preserve `Info.plist` URL schemes automatically unless explicitly stripped; keep **"Remove URL schemes"** unchecked if an advanced option appears, as `bbcstudent://` is required for Moodle Office 365 SSO).

#### Alternative: **Sideloadly** (Windows & macOS)
1. Install **Sideloadly** and **iTunes** (non-Microsoft Store installer on Windows) + **iCloud** (non-Microsoft Store installer).
2. Connect your iPhone via USB, open Sideloadly, drag in `BbcStudent.ipa`, enter your Apple ID, and click **Start**.
3. On iPhone: **Settings -> General -> VPN & Device Management -> Trust**, and ensure **Developer Mode** is enabled under **Privacy & Security**.
4. Re-connect every 7 days (or enable Sideloadly Wi-Fi daemon) when using a free Apple ID.

---

## Troubleshooting

- **Moodle SSO returns to Safari instead of opening BbcStudent:** Ensure the signing tool did not change or remove `CFBundleURLSchemes` (`bbcstudent`) in `Info.plist`. You can also sign in using the **Local Moodle Username & Password** option if your account has local credentials.
- **Extranet login shows "invalid_request":** Verify your device date/time is automatic (`Europe/Zurich`) and retry; do not modify `redirect_uri` in `ExtranetAuthService.swift`.
- **Fonts look like system San Francisco instead of Titillium Web:** Confirm `TitilliumWeb-Regular.ttf`, `TitilliumWeb-SemiBold.ttf`, and `TitilliumWeb-Bold.ttf` are present in the target's **Copy Bundle Resources** phase and listed in `Info.plist` under `UIAppFonts`.
