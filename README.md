# FinHealth

A clean, offline personal net-worth tracker for India, built with Flutter. The
Android build is complete and verified. An iOS target is scaffolded from the
same Flutter codebase but has not been built or run yet, because Xcode and the
iOS Simulator require macOS — see [`docs/ios.md`](docs/ios.md).

No account, no backend, no analytics, no network calls. Financial data stays in
an app-private SQLite database on the device. Android's OS-level auto-backup and
device-transfer of app data are disabled (`allowBackup="false"`).

## What is in this MVP

- **Home** — net-worth hero amount, assets and liabilities cards, net-worth
  trend line chart, allocation donut with legend.
- **Holdings** — assets/liabilities toggle, grouped list with subtotals,
  gain/loss chips, tap to edit, swipe left to delete with undo.
- **Add / Edit** — asset/liability toggle, category picker, name, current value,
  optional invested amount (assets), notes, live Indian digit grouping and
  inline validation.
- **Settings** — System/Light/Dark theme (persisted), JSON export to the
  clipboard, delete-all with confirmation, app version, privacy note.
- **Snapshots** — every create/update/delete recomputes totals and upserts
  today's snapshot automatically.

## Requirements

- Flutter 3.50+ (Dart 3.14), Android toolchain
- Android SDK Platform 35 or 36, build-tools 35/36, JDK 17+
- An Android emulator with hardware acceleration (WHPX on Windows, KVM on Linux)
- **For iOS:** macOS + Xcode (local or cloud). Windows cannot build or run iOS.

This machine is already set up with:

| Tool | Location |
|---|---|
| Flutter SDK | `D:\dev\flutter` |
| Android SDK | `D:\Android\Sdk` |
| AVDs | `D:\Android\avd` |
| Pub cache | `D:\dev\pub-cache` |
| JDK 21 | `D:\Downloads\jdk-21.0.10_windows-x64_bin\jdk-21.0.10` |

## Start the emulator

The AVD is named `finhealth_pixel` (Pixel 7, Android 15 / API 35, Google APIs,
x86_64, WHPX acceleration).

```powershell
$env:ANDROID_HOME = 'D:\Android\Sdk'
$env:ANDROID_AVD_HOME = 'D:\Android\avd'
D:\Android\Sdk\emulator\emulator.exe -avd finhealth_pixel
```

Wait until it has finished booting:

```powershell
D:\Android\Sdk\platform-tools\adb.exe shell getprop sys.boot_completed
# 1
```

If the emulator is not accelerated, check with:

```powershell
D:\Android\Sdk\emulator\emulator.exe -accel-check
```

## Run the app

```powershell
cd D:\projects\finhealth
flutter pub get
flutter run -d emulator-5554
```

Or build and install manually:

```powershell
flutter build apk --debug
D:\Android\Sdk\platform-tools\adb.exe install -r build\app\outputs\flutter-apk\app-debug.apk
D:\Android\Sdk\platform-tools\adb.exe shell am start -n com.shreyas.finhealth/.MainActivity
```

A release APK can be produced with `flutter build apk --release`. The release
manifest has **no** `INTERNET` permission; Flutter's generated debug/profile
manifests add it only for the VM service and hot reload.

## Tests

```powershell
flutter analyze
flutter test
```

The test suite covers INR formatting (including live input grouping), the net
worth and allocation maths, and SQLite repository CRUD / snapshot / persistence
behaviour. Repository tests use `sqflite_common_ffi` with an in-memory database,
so they run on the desktop VM.

## Demo data

In a debug build, open **Settings → Load sample data**. This replaces all local
data with the sample Indian portfolio (10 entries) and six months of weekly
snapshots so the trend chart has something to show. It is hidden in release
builds.

## Project layout

```
lib/
  main.dart                 # opens the DB, injects it into Riverpod
  app.dart                  # MaterialApp, theme mode, navigation shell
  core/                     # theme, formatters, categories, empty state
  data/                     # SQLite, repositories, settings file, sample seed
  domain/                   # Entry, Snapshot, NetWorthSummary, allocation
  state/                    # Riverpod providers and async notifiers
  features/
    home/                   # dashboard, charts
    holdings/               # grouped assets/liabilities list
    entry_form/             # add/edit form
    settings/               # theme, export, delete, about
test/                       # formatters, net-worth maths, repository CRUD
screenshots/                # verified emulator captures
DECISIONS.md                # running log of trade-offs
```

## Architecture

The full layered architecture and read/write data flow are in
[`docs/architecture.png`](docs/architecture.png) (source:
[`docs/architecture.html`](docs/architecture.html)). In short:

- Flutter widgets → Riverpod providers → repositories → SQLite.
- `entries` is the source of truth for current holdings; `snapshots` stores one
  net-worth point per day for the trend.
- Every entry mutation writes the entry **and** today's snapshot in one SQLite
  transaction.

## Data model

Two SQLite tables, exactly as specified:

- `entries` — id, name, category, type (`asset`/`liability`), current value,
  optional invested amount, notes, created/updated timestamps.
- `snapshots` — `yyyy-MM-dd` primary key, total assets, total liabilities, net
  worth. One row per day, upserted inside the same transaction as entry changes.

The entry type is derived from the category, so an asset can never be saved as a
liability by mistake. Money is stored as `REAL`/`double` and displayed rounded to
two decimals (whole rupees when there are no paise).

## Screenshots

| File | Screen |
|---|---|
| `screenshots/01_home_empty.png` | Empty dashboard |
| `screenshots/02_home_with_data_light.png` | Dashboard with the sample portfolio |
| `screenshots/03_add_entry.png` | Add entry form |
| `screenshots/04_holdings_assets.png` | Holdings — assets |
| `screenshots/05_holdings_liabilities.png` | Holdings — liabilities |
| `screenshots/06_settings_light.png` | Settings, light |
| `screenshots/07_home_dark.png` | Dashboard, dark |
| `screenshots/08_settings_dark.png` | Settings, dark |
| `screenshots/09_home_allocation.png` | Allocation legend |
| `screenshots/10_small_home.png` | 720×1280 small-screen check |
| `screenshots/11_small_holdings.png` | Small-screen holdings check |

## Known limitations

- **Android only verified.** The iOS target exists in `ios/` and uses the same
  Dart code, but it has not been compiled because this machine is Windows. See
  [`docs/ios.md`](docs/ios.md) for the Mac/cloud-Mac/TestFlight paths.
- Valuations are manual; there are no live prices, bank/broker links, or SMS
  parsing.
- Single currency (INR), no goals/budgets, no biometric lock or cloud backup.
- Amounts are `double`; integer paise would be stricter for future aggregation.
- Extreme small screens (below ~280 dp) truncate long holding names; there is no
  overflow, and all amounts remain legible.
