# Previewing Native iOS Apps on a Windows Laptop (Reusable Setup)

This repository includes two complementary preview workflows you can reuse across all future SwiftUI/iOS projects from Windows:

1. **Real Compiled iOS Simulator in the Browser (GitHub Actions + Appetize.io):** Compiles your real Swift/SwiftUI code on `macos-15`, runs `XCTest`, packages a Simulator `.app.zip`, uploads it to Appetize.io for one-click browser testing, and outputs an unsigned `.ipa` for iPhone sideloading.
2. **Instant Local UI Design Preview (`preview/`):** A lightweight HTML/CSS iPhone frame shell that runs locally on Windows to review typography, Light/Dark color tokens, spacing, and screen layouts before triggering a macOS build.

---

## 1. Real Compiled Browser Preview (Works for Any Future iOS App)

### One-Time Appetize.io Setup
1. Sign up for a free account at [appetize.io](https://appetize.io) and copy your API token.
2. In your GitHub repository: **Settings -> Secrets and variables -> Actions -> New repository secret**:
   - Name: `APPETIZE_API_TOKEN`
   - Value: `<your token>`
3. *(Optional)* After the first workflow run, copy the `publicKey` printed in the GitHub Actions job summary and add a second secret `APPETIZE_PUBLIC_KEY` so every future commit updates the exact same preview URL.

Even without `APPETIZE_API_TOKEN`, the workflow still builds and uploads `<AppName>-simulator-preview` (`<AppName>-simulator.app.zip`) as a job artifact, which you can drag-and-drop manually on Appetize.io.

### Option A: Call This Repository's Reusable Workflow from Any Future iOS Repo

Create `.github/workflows/ios.yml` in a future repository and point `uses:` to this workflow:

```yaml
name: iOS Preview & Sideload

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  ios:
    uses: <YOUR_GITHUB_USER>/<THIS_REPO>/.github/workflows/ios-build.yml@main
    with:
      project: "MyNewApp.xcodeproj"
      scheme: "MyNewApp"
      app_name: "MyNewApp"
      run_tests: "true"
    secrets:
      APPETIZE_API_TOKEN: ${{ secrets.APPETIZE_API_TOKEN }}
      APPETIZE_PUBLIC_KEY: ${{ secrets.APPETIZE_PUBLIC_KEY }}
```

### Option B: Copy-Paste Standalone Workflow Snippet

If you prefer a self-contained file for any new iOS repository, copy [`.github/workflows/ios-build.yml`](../.github/workflows/ios-build.yml) directly and change the default `project`, `scheme`, and `app_name` values.

---

## 2. Instant Local UI Preview on Windows (`preview/`)

Run the local preview server from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\preview\start-preview.ps1
```

Or directly with Python from the repository root:

```powershell
python -m http.server 4173 --bind 127.0.0.1
```

Then open: `http://127.0.0.1:4173/preview/`

### Reusing the Local Frame Shell in Future Apps
Copy the entire `preview/` directory (`ios-frame.css`, `start-preview.ps1`, and `index.html`) into any new iOS project:
- Keep `ios-frame.css` and `start-preview.ps1` unchanged.
- Replace the CSS color variables and screen templates inside `index.html` with your new app's design tokens and screens.
- Keep `preview/` outside your Xcode source target so static mockup data is never compiled into your real Swift application.
