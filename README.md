# FinTrack

A clean, offline personal net-worth tracker for India, built with Flutter. The
Android build is complete and verified. An iOS target is scaffolded from the
same Flutter codebase but has not been built or run yet, because Xcode and the
iOS Simulator require macOS — see [`docs/ios.md`](docs/ios.md).

No account, no backend, no analytics, no network calls. Financial data stays in
an app-private SQLite database on the device. Android's OS-level auto-backup and
device-transfer of app data are disabled (`allowBackup="false"`).

## v1.1 status

Phases **0–5** are implemented: DB v2 migration, effective values, the pure
calculation engine, file backup/restore, the category-driven entry form, and the
upgraded Holdings screen. **Phase 6 onward is still pending**: Home ranges and
masking, Insights, reminders/notifications, and the new icon/splash. The app
still runs end-to-end on the v1.0.0 data it upgrades in place.

## What is in this build

- **Home** - a single balance-sheet card with equally weighted rows: net worth,
  I will get, I need to pay and this month's budget, each opening its tab, plus
  quick-add buttons for an expense, a holding or money owed.
- **Holdings** — the net-worth dashboard: hero amount, trend chart and allocation
  donut, with tappable Assets/Liabilities cards that open the searchable lists
  (seven sort modes, owner/purpose/stale filters, grouped subtotals, effective
  values, FD/RD/metal/loan details, stale markers, "Still correct", annualised
  p.a. after one year, swipe delete with undo).
- **Owed** — a separate lending/borrowing ledger: who owes you and whom you owe,
  with a party, description, optional due date, partial payments, open/settled
  filters, per-person totals, search and four sort modes. Deliberately excluded
  from net worth, allocation and snapshots.
- **Budget** — a month-by-month planner: monthly income, **Left = income −
  spent − planned**, a progress bar, then a colour-coded Spent/Planned switch
  with one list at a time. Plain description + amount rows, large tappable
  icons, a prominent add action, month arrows, undo on delete and over-budget
  highlighting. Stored per month and kept out of holdings and net worth.
- **Privacy toggle** — the eye in every main app bar masks amounts as `₹••••`
  across Home, Holdings, the holdings lists, Budget and Owed. The preference is
  stored in settings and survives reloads.
- **First-run tour** — a five-step walkthrough of the app's purpose and every
  tab, with Skip; replay it from Settings → App tour. It is remembered per
  device (SQLite settings) and deliberately excluded from backups.
- **Add / Edit** — category-driven form with FD/RD auto-calculation, loan
  EMI/tenure calculator, gold/silver by grams with a shared rate sheet, tags,
  reminders, notes, live Indian grouping and inline validation.
- **Backup** — export a JSON file through the system picker and restore one
  transactionally, including legacy v1 JSON.
- **Settings** — System/Light/Dark theme (persisted), monthly expenses and
  targets storage, file backup/restore, delete-all, runtime app version.
- **Snapshots** — every create/update/delete recomputes effective totals and
  upserts today's snapshot; the snapshot also refreshes on app start and after a
  metal-rate change.
- **Not in this build yet:** Insights, Home trend ranges and masking, local
  maturity notifications, launcher icon/splash, production signing.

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

## Web app (iPhone PWA)

FinTrack also builds as an installable web app (PWA) from the same Dart code.
This is the only way to use FinTrack on an iPhone without a Mac: open the URL
in Safari, add it to the Home Screen, and it runs full-screen and offline.

```powershell
# Build into build\web (local CanvasKit, custom offline worker, precache list)
powershell -ExecutionPolicy Bypass -File scripts\build_web.ps1

# For a GitHub Pages project site, build against the repo path instead:
powershell -ExecutionPolicy Bypass -File scripts\build_web.ps1 -BaseHref /finhealth/

# Serve the build locally (the service worker requires http(s), localhost is exempt)
cd build\web
python -m http.server 8080 --bind 127.0.0.1
```

The build script runs `flutter build web --release --no-web-resources-cdn
--base-href <path>`, strips Flutter's self-unregistering bootstrap service
worker, and writes `precache-manifest.json` for the custom worker.

Web storage is SQLite compiled to WebAssembly (`sqflite_common_ffi_web`) with
the database persisted in IndexedDB, so the schema, migrations and repositories
are identical to Android. Theme and `last_backup_at` live in the `settings`
table on web; Android keeps `finhealth_theme.txt`.

### Install on iPhone

**URL: https://shreyaspkl.github.io/finhealth/**

1. Open that URL in **Safari** (not an in-app browser). The first load is the
   largest one; later launches come from the offline cache.
2. Tap **Share** → **Add to Home Screen** → **Add**.
3. Keep **Open as Web App** turned on (the default on iOS 26 and later).
4. Launch FinTrack from the Home Screen, not from that Safari tab.

**Do not change this URL after installing:** a different domain or path means
different browser storage, and the app will appear empty.

### Deploying an update

```powershell
powershell -ExecutionPolicy Bypass -File scripts\deploy-web.ps1 `
  -RepoUrl https://github.com/shreyaspkl/finhealth.git
```

The script runs `flutter analyze` and `flutter test`, builds against
`/finhealth/`, and force-pushes the build to the `gh-pages` branch (GitHub
Pages serves that branch). It refuses to report success if the push fails.
Every build gets a cache name derived from the bundle hash, so an installed app
picks up the new version on the next launch instead of serving stale JavaScript.
GitHub Pages serves files with `max-age=600` and does not support custom
headers, so allow up to ten minutes for a deploy to become visible.

The repository is **public** because GitHub Pages on the free plan requires it.
That exposes the app's source, not your data: everything stays in the browser.
Anyone with the URL can load the app shell; there is no login and no server-side
data.

### Repository branches

- `master` — the full source: `lib/`, `web/`, `scripts/`, tests and docs.
- `gh-pages` — the compiled site GitHub Pages serves. It is written only by
  `scripts\deploy-web.ps1`; do not edit it by hand.

### Web limitations (by design)

- Safari tabs and the installed Home Screen app use **separate storage**. Enter
  data only in the installed app, or move it with a backup file.
- iOS may evict site data from an unused Safari tab. Home Screen apps are
  generally exempt, but there is no guarantee, so back up regularly.
- No push or local notifications on web. Reminder UI is hidden; use the backup
  nudge on Home instead.
- No sync with the Android app. Export a backup on one device and import it on
  the other.
- Offline works only after one successful online visit.
- The app is public at its URL (there are no secrets and no server-side data),
  but it has no login. Anyone with the link can load the app shell; your data
  never leaves the device.

## Tests

```powershell
flutter analyze
flutter test
```

The test suite covers INR formatting (including live input grouping), the net
worth and allocation maths, FD/RD/loan/returns/health-score calculations, the
v1→v2→v3→v4 migrations, the owed ledger, the monthly budget planner, the backup
round trip (including v2 files without the newer tables), and SQLite repository
CRUD / persistence. There are currently **106 tests**. Repository tests use
`sqflite_common_ffi` with an in-memory database, so they run on the desktop VM.

## Demo data

In a debug build, open **Settings → Load sample data**. This replaces all local
data with a richer Indian portfolio (14 entries), 12 months of monthly
snapshots, gold/silver rates, allocation targets, monthly expenses, four owed
records and a sample budget month so every implemented feature is visible. It is
hidden in release builds.

## Project layout

```
lib/
  main.dart                 # opens the DB, injects it into Riverpod
  app.dart                  # MaterialApp, theme mode, navigation shell
  core/                     # theme, formatters, categories, dates, constants
  data/                     # SQLite v4, migrations, repositories, backup, sample
  domain/                   # models + pure FD/RD/loan/returns/health/trend maths
  state/                    # Riverpod providers and async notifiers
  features/
    home/                   # dashboard, charts (v1.1 upgrades pending)
    holdings/               # search/sort/filter, stale states, details
    budget/                 # month planner: salary, spent/planned rows
    owed/                   # lending/borrowing ledger, payments, settle, undo
    entry_form/             # category-driven add/edit form
    settings/               # backup, theme, metal-rate sheet, about
test/                       # formatters, maths, migration, backup, repository
screenshots/                # v1.0 captures + v1.1_phase5 review captures
docs/                       # architecture and iOS notes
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

SQLite v4 (migrated in place from v1/v2/v3 without recreating tables):

- `entries` — id, name, category, type (`asset`/`liability`), cached current
  value, optional invested amount, notes, timestamps, plus value mode
  (`manual`/`weight`/`accrual`), value-confirmed date, start/maturity dates,
  interest rate, RD instalment, grams, EMI, reminder flag and owner/purpose tags.
- `snapshots` — `yyyy-MM-dd` primary key, total assets, total liabilities, net
  worth. One row per day, upserted inside the same transaction as entry changes.
- `rates` — metal (`gold`/`silver`), rupees per gram, updated timestamp.
- `settings` — JSON-encoded preference values (targets, expenses, masking,
  notification switch, real-asset exclusion).
- `owed` — separate lending/borrowing ledger: direction (`receivable`/`payable`),
  party, optional description, amount, paid amount, status
  (`open`/`settled`), created timestamp, optional due date and settled
  timestamp. It is intentionally **not** part of net worth, allocation or
  snapshots; the tab shows its own totals.
- `budget_months` — `YYYY-MM` primary key, monthly income for that month, timestamps.
- `budget_items` — description, amount, kind (`spent`/`planned`), month,
  created timestamp and sort order. Budget rows are a separate planner: they
  never touch holdings, snapshots or net worth.

The source of truth for display/totals is `effectiveValue(entry, rates, today)`:
manual uses the cached value, weight uses grams × rate, and FD/RD accrue. The
entry type is derived from the category. Money is stored as `REAL`/`double` and
displayed rounded (whole rupees when there are no paise). The theme choice stays
in `finhealth_theme.txt`.

## Screenshots

v1.0 baseline captures:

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

v1.1 Phase 5 review captures (`screenshots/v1.1_phase5/`):

| File | Screen |
|---|---|
| `01_add_fd_auto.png` | FD auto-calculation, reminder and maturity estimate |
| `02_add_loan_emi.png` | Loan EMI → payoff calculation |
| `03_add_loan_months.png` | Loan months → EMI calculation |
| `04_add_gold_weight.png` | Gold by grams with rate and live value |
| `05_holdings_default.png` | Default grouped holdings with stale rows |
| `06_holdings_sorted.png` | Flat value sort |
| `07_holdings_filtered_stale.png` | Stale filter and actions |
| `08_holdings_stale_scroll.png` | Metals, crypto and real assets |
| `09_holdings_liabilities.png` | Liabilities with loan payoff |
| `10_search_no_results.png` | Search empty state |
| `11_settings_backup.png` | Backup/restore settings |

Web PWA review captures (`screenshots/web/`, Playwright WebKit, iPhone 14
profile):

| File | Screen |
|---|---|
| `review-install-guide.png` | iOS install guide |
| `review-install-warning.png` | "Continue in browser anyway" warning |
| `pwa-home.png` | Home, empty, after the guide |
| `review-home-data.png` | Home with the Android-exported portfolio |
| `review-holdings.png` / `review-holdings-full.png` | Holdings, top and full list |
| `review-add-form.png` | Add entry form |
| `review-settings-light.png` | Settings, light (web backup rows) |
| `review-settings-dark.png` | Settings, dark |
| `review-home-dark.png` | Home, dark |
| `offline-home.png` | Reload with the browser offline |
| `desktop-width.png` | 480 px centred column on a wide window |

Owed ledger captures (`screenshots/web/`, Playwright WebKit, iPhone 14 profile):

| File | Screen |
|---|---|
| `owed-empty.png` | Owed tab, empty state |
| `owed-form-receivable.png` | New record: owed to me, with description |
| `owed-form-payable.png` | New record: I owe |
| `owed-list.png` | Grouped list, partial payment, net position |
| `owed-dark.png` | Owed tab, dark mode |

Budget planner captures (`screenshots/web/`, Playwright WebKit, iPhone 14 profile):

| File | Screen |
|---|---|
| `budget-empty.png` | Budget tab, empty month, salary prompt |
| `budget-data.png` | Salary ₹85,000, spent ₹8,000, planned ₹18,000, left ₹59,000 |
| `budget-dark.png` | Budget tab, dark mode |

Overview and tour captures (`screenshots/web/`, iPhone 14 profile):

| File | Screen |
|---|---|
| `tour-welcome.png` | First-run tour, page 1 |
| `tour-home.png` | Tour explaining the Home tiles |
| `home-overview.png` | New Home tiles with real data |
| `home-dark.png` | Home overview, dark mode |
| `holdings-overview.png` | Holdings dashboard with tappable Assets/Liabilities |
| `holdings-assets.png` | Assets list opened from the dashboard |
| `budget-planned.png` | Budget planned list |
| `privacy-hidden.png` | Home with amounts hidden by the eye toggle |
| `holdings-hidden.png` | Holdings dashboard with amounts hidden |

## Known limitations

- **Android only verified on device.** The iOS target exists in `ios/` and uses
  the same Dart code, but it has not been compiled because this machine is
  Windows. See [`docs/ios.md`](docs/ios.md) for the Mac/cloud-Mac/TestFlight
  paths.
- **The phone experience is verified in Playwright WebKit, not on an iPhone.**
  The deployed PWA at https://shreyaspkl.github.io/finhealth/ was checked for
  shell, manifest, icons, same-origin requests and byte-identical assets, but
  the boot/offline run on the live origin and all on-device behaviour (Home
  Screen install, safe areas, keyboard, storage eviction) still need a real
  iPhone. GitHub Pages was throttled to ~17 KB/s from the build machine, which
  is why the live boot test could not finish here.
- Valuations are manual; there are no live prices, bank/broker links, or SMS
  parsing. Metal rates are user-entered.
- Single currency (INR). No goals/budgets, biometric lock or cloud backup.
- Amounts are `double`; integer paise would be stricter for future aggregation.
- Extreme small screens (below ~280 dp) truncate long holding names; there is no
  overflow, and all amounts remain legible.
- Backup JSON is unencrypted; the restore UI warns about this.
- Insights, Home range/masking upgrades, local notifications and the launcher
  icon/splash are Phase 6+ work and are not in this build yet.
- Debug/profile APKs still include Flutter's tooling `INTERNET` permission; the
  release manifest does not.
