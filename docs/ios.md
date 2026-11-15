# Running FinHealth on iOS

The iOS target is now scaffolded in `ios/`:

- Bundle ID: `com.shreyas.finhealth`
- Display name: `FinHealth`
- Deployment target: iOS 15.0 (iPhone 14 runs iOS 16+)
- Flutter code is shared; `sqflite` has a native iOS implementation

**It has not been compiled or run yet.** This PC is Windows, and Apple's
toolchain only runs on macOS. On Windows, Flutter does not expose an iOS build
command at all:

```text
$ flutter build ios
Could not find a subcommand named "ios" for "flutter build".
```

There is also no legal/official iOS Simulator for Windows.

## What is required

| Goal | What you need |
|---|---|
| Run on an iPhone 14 **simulator** | macOS + Xcode (local Mac, or a cloud Mac) |
| Install on a **physical iPhone 14**, free route | macOS + Xcode + free Apple ID, USB cable; app expires after 7 days |
| Install on a **physical iPhone 14**, reliable route | Apple Developer Program ($99/year) + TestFlight or ad-hoc signing |
| Build an installable `.ipa` without owning a Mac | A macOS CI service plus Apple signing credentials |

## Option A — Cloud Mac + iPhone 14 Simulator (recommended for a first iOS test)

Services such as MacinCloud, MacStadium, or Scaleway Mac mini give you a remote
macOS desktop with Xcode. A few hours is enough for a first run.

1. Install Flutter on the Mac (or use the preinstalled one) and Xcode from the
   App Store.
2. Copy/clone this project to the Mac.
3. From the project directory:

   ```bash
   flutter pub get
   flutter run -d "iPhone 14"
   ```

   If Xcode reports unresolved plugins, let Flutter regenerate the Pods:

   ```bash
   cd ios
   pod install
   cd ..
   flutter run -d "iPhone 14"
   ```

4. Xcode will open the iOS Simulator with an iPhone 14. The app uses the same
   SQLite schema and data flow as Android; only the sandbox path differs.

This verifies layout, charts, forms, theme, and local persistence on iOS without
an Apple Developer account because the Simulator does not require signing.

## Option B — macOS CI build + browser simulator

If you do not want to rent a Mac, push the repo to GitHub and use a macOS runner
to produce a **Simulator** build:

```yaml
# sketch — GitHub Actions
name: iOS simulator build
on: workflow_dispatch
jobs:
  ios:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
          flutter-version: 3.50.0
      - run: flutter pub get
      - run: flutter build ios --simulator --debug
      - run: |
          cd build/ios/iphonesimulator
          zip -r FinHealth-simulator.zip Runner.app
      - uses: actions/upload-artifact@v4
        with:
          name: FinHealth-iOS-Simulator
          path: build/ios/iphonesimulator/FinHealth-simulator.zip
```

The resulting `Runner.app` can be uploaded to a browser-based iOS simulator
service such as Appetize.io (account and plan limits apply). This is useful for
interactive UI review, but it is still a simulator build — not an installable
iPhone app.

A macOS CI runner **cannot** produce an installable `.ipa` for a physical iPhone
without Apple signing certificates and provisioning profiles.

## Option C — Physical iPhone 14

### Free Apple ID (7-day build)

Requires a Mac with Xcode and the iPhone connected by USB:

1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select the `Runner` target → **Signing & Capabilities**.
3. Choose your personal team (free Apple ID).
4. Change the bundle identifier if Xcode says it is already taken, e.g.
   `com.shreyas.finhealth.<yourname>`.
5. Select the iPhone 14 as the run destination and press Run.
6. On the iPhone: **Settings → Privacy & Security → Developer Mode → On**, then
   trust the developer certificate.
7. The app works for 7 days; re-run from Xcode to renew it.

### Apple Developer Program + TestFlight (recommended for regular use)

With the paid program:

1. Register the bundle ID `com.shreyas.finhealth` in the Apple Developer portal.
2. Create the app in App Store Connect.
3. In Xcode, select the paid team and archive:
   `Product → Archive → Distribute App → App Store Connect → Upload`.
4. Install **TestFlight** on the iPhone 14 and accept the build.

This is the reliable route for a finance app: no cable, no 7-day expiry, and
proper code signing. It can also be automated from CI with an App Store Connect
API key and distribution certificate.

### Sideloading tools on Windows

Tools like AltStore/Sideloadly can re-sign an IPA with a free Apple ID on
Windows. They are unofficial, require an IPA, and are fragile across iOS
updates. I would not recommend this route for financial data.

## iOS-specific notes

- **Data location:** inside the app's iOS container, managed by `sqflite`
  (`Library/Application Support/...` on iOS). The Dart repositories and schema
  are unchanged.
- **Backup:** unlike Android, iOS has **not** yet been configured to exclude the
  SQLite file from iCloud/iTunes backup. If "data never leaves the device" must
  also be literal on iOS, add `NSURLIsExcludedFromBackupKey` to the database and
  theme file via a small Swift platform channel (or a suitable package), then
  verify on a Mac. This is the one iOS privacy gap still open.
- **Network:** the app makes no network calls and needs no ATS exceptions.
- **Signing:** the iOS target is unsigned until a team is selected in Xcode.
- **App icon:** still the default Flutter icon; same as the Android MVP.
- **Platform behavior:** Material widgets, `NavigationBar`, `Dismissible`,
  dialogs, snackbars, clipboard export, and `fl_chart` are all shared Flutter
  code and work on iOS. The status bar style is already handled by the theme.

## What I need to take it further

To actually build and verify iOS, I need one of:

1. Access to a Mac (physical or cloud) with Xcode, **or**
2. A GitHub repo + macOS CI run (for a simulator build only), and for a physical
   iPhone, an Apple Developer account/team with signing credentials.

Without one of those, I can only keep the iOS target source-ready; I cannot
honestly claim it builds or runs.
