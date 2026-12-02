# Decisions

Running log of choices and trade-offs for the FinHealth MVP.

## Environment

- **Flutter SDK installed at `D:\dev\flutter`.** The machine's C: drive had ~18 GB free, so the SDK, Android SDK (`D:\Android\Sdk`), AVDs (`D:\Android\avd`) and the pub cache (`D:\dev\pub-cache`) live on D:.
- **Android API 35 (Google APIs, x86_64)** system image, Pixel 7 AVD named `finhealth_pixel`. The CPU is an AMD Ryzen 7 4800H (x86_64) and Hyper-V/WHPX is enabled, so an x86_64 image with hardware acceleration is used.
- **Project location: `D:\projects\finhealth`.** Kept off C: for the same disk-space reason.

## Application

- **Money is stored as `double`** (SQLite `REAL`) and rounded only for display. Integer paise would be stricter and avoids binary floating-point drift; that is the right migration for a later round, but overkill for a manual-entry MVP.
- **`type` is derived from the category**, not chosen independently by the user. The column is still written so the schema matches the spec and raw SQL totals stay simple. This makes an asset/liability category mix-up impossible.
- **Totals are computed twice, deliberately:** SQL `SUM` for the daily snapshot (one source of truth for the chart) and in Dart from the loaded entry list for the dashboard cards. They use the same rule (`type = 'asset'` vs `'liability'`), so they agree; this avoids extra DB round-trips on every rebuild.
- **Snapshots are written inside the same SQLite transaction as the entry change.** A create/update/delete and today's snapshot either both commit or neither does.
- **Theme preference is stored in a small text file** next to the database (`finhealth_theme.txt`). This avoids adding `shared_preferences` and avoids a third SQLite table. The spec's data model stays at two tables.
- **JSON export copies to the clipboard** rather than writing a file. The spec allows either. A clipboard export is actually usable on an unrooted phone/emulator (an app-private file path is not reachable without `adb`).
- **`fl_chart`, `intl`, `uuid` used exactly as specified.** `sqflite_common_ffi` is a **dev dependency only**, so repository tests can run on the desktop Dart VM with an in-memory SQLite database instead of requiring the emulator.
- **Display precision:** headline and card amounts are shown as whole rupees with Indian grouping; the form keeps up to two decimals while typing. Values are rounded to 2 decimals before display. This is the convention Indian finance apps use and keeps dashboards readable.
- **No router package:** three tabs use an `IndexedStack` behind a Material 3 `NavigationBar`; the form is a pushed route. State is preserved across tab switches.
- **App version is a constant** (`1.0.0+1`) matching `pubspec.yaml`, shown in Settings. Reading it at runtime would require `package_info_plus` for one label; not worth a dependency in the MVP.
- **Debug-only sample data** is gated with `kDebugMode`, so release builds cannot seed fake financial data.
- **No network permission in the release manifest.** Flutter's generated `debug`/`profile` manifests contain `INTERNET` for the Dart VM service / hot reload; the main manifest does not, and the app makes no network calls. The release APK was built and checked with `aapt2 dump badging`: it declares no `INTERNET` permission.
- **OS backup is disabled** with `android:allowBackup="false"` and `android:fullBackupContent="false"`, so the “Your data stays on this device” statement is literal. This also blocks Android device-transfer of the database. The manual JSON export is the only intentional way data leaves the app.
- **Flutter 3.50's template imports `package:material_ui/material_ui.dart`** rather than `package:flutter/material.dart`. That is the current first-party Material package, so the app follows the template instead of fighting it.
- **Holdings uses an app-bar `+` action, not a floating button.** A FAB covered the bottom rows of the grouped list. Home keeps the required extended FAB, and the empty states in Holdings have their own call to action.
- **Paise-aware display:** amounts are rounded to 2 decimals; whole-rupee values render without decimals (`₹12,45,300`), while values with paise render with two (`₹1,234.50`). This keeps the dashboard calm without silently dropping paise.
- **Responsive holding rows:** name + amount share the first line and category + gain chip share the second. On narrow layouts (<340 dp) the chip drops the gain amount and shows the signed arrow + percentage, so names are not squeezed to nothing.
- **Sample history trends up to today:** back-dated liabilities are slightly higher than today's and assets grow from ~80%, so the demo chart ends at the real current net worth instead of dipping on the last point.
- **iOS target scaffolded, not verified.** `flutter create --platforms=ios` generated the Xcode project with bundle ID `com.shreyas.finhealth`, display name FinHealth, and deployment target iOS 15.0. Windows has no `flutter build ios` command and no iOS Simulator, so it could not be compiled here. The shared code is platform-agnostic and `sqflite` supports iOS; the open item is iOS backup exclusion (Android has it) and Mac/Apple signing.
- **iOS backup caveat:** iOS still needs `NSURLIsExcludedFromBackupKey` on the database/theme files to match Android's `allowBackup="false"`. This is documented in `docs/ios.md` and should be added when a Mac is available for testing.


---

## v1.1 audit (Phase 0)

**Verified baseline:** package `com.shreyas.finhealth`, version `1.0.0+1`, minSdk 24, target/compileSdk 36, debug-signed release APK, `allowBackup=false`, no `INTERNET` in the release manifest. `flutter analyze` clean; 27 tests pass. Emulator `finhealth_pixel` boots and the v1.0.0 app is installed. DB schema is v1 with `entries` + `snapshots`; snapshots are upserted in the same transaction as entry writes. Theme is in `finhealth_theme.txt`. Export copies JSON to the clipboard. Sample data is debug-only. Screens: Home, Holdings, Add/Edit, Settings; 3-tab bottom bar. Material imports use `package:material_ui/material_ui.dart` (Flutter 3.50 template), not `flutter/material.dart`.

**Gaps against the v1.1 plan:**
- DB has no v2 columns, `rates` or `settings` tables and no `onUpgrade`.
- Totals/snapshots still use `current_value` only; no `effectiveValue`.
- No backup file/restore, file picker, runtime app version, insights, notifications, search/filter/stale logic, masking, FD/RD/loan/metal fields, tags, icon/splash.
- Release is signed with the debug key; v1.1 must keep that signature for in-place upgrade. Phase 10 remains on hold.
- iOS folder exists from earlier work. It is **not touched** in v1.1.
- The v1.0.0 APK is at `C:\Users\Shreyas\Downloads\FinHealth-1.0.0.apk` for the upgrade test.

## v1.1 Phase 1 — data foundations

- **DB v2 is an in-place migration, never a recreate.** `onUpgrade` uses `ALTER TABLE entries ADD COLUMN` for all new fields, creates `rates` and `settings`, and backfills `value_updated_at = updated_at`. A fresh v2 install uses the same final schema; a schema-comparison test checks both paths. Verified on the emulator with the v1.0.0 data: 10 entries and 27 snapshots survived, all became `value_mode='manual'`, and `value_updated_at` matched `updated_at`.
- **Effective values are computed in Dart, not SQL.** `EntryRepository` loads entries + rates inside the write transaction, calls `NetWorthSummary.fromEntries` (which uses `effectiveValue`), then writes the snapshot. This keeps FD/RD/weight logic out of SQL and makes it unit-testable.
- **Today's snapshot is refreshed on app start and after a rate change.** `main()` runs `refreshTodaySnapshot()` before `runApp`; `RatesNotifier.setRate` triggers the same refresh. This closes the drift gap for accrual and metal-weight entries.
- **FD uses quarterly compounding** (`P = principal`, `(1 + r/400)^(4t)`, `t = days/365`, capped at maturity). Indian banks may differ slightly; the UI labels accrual values as estimated.
- **RD assumes the first instalment is deposited on `start_date`**, then monthly on the same day (clamped at month end), compounding quarterly per instalment. `effectiveInvested` for RD grows with instalments paid.
- **Theme stays in `finhealth_theme.txt`.** It was not migrated to SQLite, per the plan.
- **App version is read at runtime** via `package_info_plus` (with compile-time constants as a fallback). Settings shows `1.1.0 (2)`.
- **Kotlin incremental compilation is disabled** (`kotlin.incremental=false`) because the Windows build repeatedly failed while closing the plugin's incremental cache. This is a build-environment workaround, not app behavior.
- **A fresh install creates a zero snapshot on first start** because the startup refresh always runs. The first entry save overwrites today's row, so no spurious trend point survives once the user starts.

## v1.1 Phase 2 — calculation engine

- **FD/RD vector chosen and independently verified.** FD: ₹1,00,000 at 7% for 1 year = **₹1,07,185.90** (quarterly compounding). RD: ₹5,000/month at 7% for 12 months (15 Jan 2025 → 15 Jan 2026) = **₹62,320.04**; the same RD at 15 Jul 2025 (7 instalments paid) = **₹35,611.21** with invested ₹35,000. Tests use ±₹1 tolerance. These figures were checked with an independent Python calculation, not only by the Dart implementation.
- **RD first instalment is on the start date**, monthly thereafter, each compounding quarterly from its deposit date. The maturity date caps the value.
- **Loan vector:** ₹10,00,000 at 9% for 240 months → EMI **₹8,997.26**; reverse from that EMI returns exactly 240 months. EMI ≤ monthly interest returns a warning and no payoff date. Payoff date uses `ceil(months)` so the date is the month the loan finishes.
- **CAGR/XIRR are pure functions.** The standard spreadsheet XIRR vector returns **0.373362535**; ₹1,00,000 → ₹1,21,000 over exactly 2 years returns **10.00%**. Holdings under 365 days are never annualised, and portfolio XIRR reports how many investments were used.
- **Trend ranges are step functions.** The series starts at the range boundary with the last earlier snapshot (if one exists), includes sparse snapshots, and always replaces today with the live effective net worth. If a 1Y range has no snapshot before the boundary, it starts at the first in-range point rather than inventing a value at the boundary.
- **Month-on-month change includes contributions**, not just market movement. It uses the last snapshot on or before the same day one month earlier; percentage is hidden if that base is ≤ 0.
- **Health score:** emergency 40% (≥6 months full, linear to 0), debt-to-asset 30% (≤20% full, ≥60% zero), diversification 30% (largest investable group ≤50% full, ≥90% zero). Missing monthly expenses drops and rescales the emergency component; no liabilities gets full debt marks; no investable assets skips diversification. Real assets are excluded from investable allocation by default.
- **Staleness:** manual entries use `value_updated_at`; weight entries use the metal rate timestamp; accrual entries are never stale. Missing metal rates count as stale.
- **Allocation vs target** compares actual effective investable percentages with targets, reports drift in percentage points, flags ≥5 pp and converts drift to rupees against the investable total.


## v1.1 Phases 3–5 — backup, form v2 and holdings

### Phase 3 — backup and restore
- **Real file backup via SAF (file_picker 13).** `saveFile` writes the JSON through the system document picker; `pickFile` reads it. No storage permission is required. The old clipboard export is removed.
- **Format v2:** `app`, `schemaVersion: 2`, `appVersion`, `exportedAt`, `entries`, `snapshots`, `rates`, `settings`. Legacy v1 clipboard files (`app: 'FinHealth'`, no schemaVersion) import with defaults.
- **Validation happens before any write.** Unknown app, malformed JSON, duplicate IDs, malformed rows and future schema versions are rejected with friendly messages; existing data is untouched.
- **Restore is one transaction** (delete entries/snapshots/rates/settings, insert backup rows), then today's snapshot is recomputed from effective values. The theme text file is deliberately not touched. A warning states backups are unencrypted.
- **Round-trip, legacy, corrupt and newer-schema cases are unit-tested**; export and restore were exercised on the emulator through the actual Android file picker.

### Phase 4 — entry form v2
- **FD/RD default to auto-calculate; gold/silver default to by-weight.** Manual remains available for every category. The form is still one screen with category-driven sections.
- **FD/RD** show principal/instalment, rate, start/maturity, live accrued value, estimated maturity and reminder switch. Values are labelled "Estimated"; banks can round differently.
- **Loans** support either entering the EMI or the months left; the other value, payoff date and total interest update live. An EMI that cannot cover monthly interest shows a warning and blocks saving.
- **Gold/silver** weight mode shows grams, the shared metal rate, invested amount, start date and live value. The rate sheet is shared with Settings (to be wired into Settings in a later phase).
- **Tags** (Owner, Purpose) and notes live under a collapsed "More details" section. Editing only tags/notes preserves `value_updated_at`.
- **Value confirmation** changes only when value-related fields change. A stale marker can be cleared from Holdings without editing the value.
- **Validation:** name and positive value, required principal/instalment, rate 0–100, maturity after start, positive grams/months, metal rate present, loan warning. Amount fields keep live Indian grouping.

### Phase 5 — holdings
- **Search/sort/filter:** app-bar search (name, category, notes, owner/purpose labels), seven sort modes, owner/purpose/stale filters, active filter chips and a dedicated no-results state. Default remains grouped with subtotals; other sorts are flat.
- **Row details:** FD/RD show rate and maturity; metals show grams and rate/g; loans show EMI and payoff; other entries show category. Annualised p.a. is shown only after 365 days. Dates use compact `d MMM yy` labels to avoid truncation.
- **Stale rules:** manual uses `value_updated_at`; weight uses the metal rate timestamp; accrual is never stale. Stale rows use a soft amber clock and an action: "Still correct" for manual, "Update rate" for weight (more correct than confirming a value whose rate is old).
- **Sample data v2** now has 14 entries, 2 metal rates (silver deliberately 45 days old), 13 monthly snapshots, allocation targets, monthly expenses, tags and stale manual rows. Accrual/weight entries cache effective values at seed time; the snapshot is generated from effective totals.
- **Screenshots for the Phase 5 review stop** are in `screenshots/v1.1_phase5/`.


## Web PWA — Phase 0 audit and spike

- **Actual repo baseline is v1.1 Phases 0–5, not the full v1.1.** Insights, masking, trend ranges and local notifications do not exist yet. The web build therefore implements parity for the screens/features that actually exist (Home, Holdings, Add/Edit, Settings, backup, FD/RD/loans/metals, tags). The plan's Insights/masking/notification items are recorded as not applicable yet rather than invented for web.
- **Web storage decision: `sqflite_common_ffi_web` 1.2.2 with IndexedDB.** It keeps the same SQL, schema and v1→v2 migrations. The worker (`sqflite_sw.js`, 262,764 bytes) and `sqlite3.wasm` (748,686 bytes) ship in `web/` and are served from our own origin. The app sets `databaseFactory = databaseFactoryFfiWeb` before opening the DB.
- **Wasm provenance:** GitHub throttled the setup download to ~100 B/s. The exact 748,686-byte `sqlite3-3.6.0/sqlite3.wasm` release asset was fetched through a build-time mirror (`ghfast.top`); SHA-256 `13D3F11D05B39BA0618A7115FB41640A5D48B6300F5D3F325F554B42BD6688A4`. It is served locally at runtime; no runtime request goes to GitHub or the mirror.
- **Spike verified in Playwright WebKit with an iPhone 14 profile:** the app loaded, opened the DB, created the IndexedDB database `sqflite_databases`, persisted it across a reload, rendered ₹ correctly, and produced no console/page errors. Screenshots: `screenshots/web/spike-first-load.png`, `screenshots/web/spike-reload.png`.
- **Theme storage split:** Android keeps the existing `finhealth_theme.txt`; web stores the theme in the SQLite `settings` table (`theme_mode`). Conditional imports keep `dart:io` out of the web build and keep Android behavior unchanged.
- **Web platform added only.** `flutter create --platforms web .`; `ios/` was not touched.
- **Web build command:** `flutter build web --release --no-web-resources-cdn --base-href /` (3.2 MB `main.dart.js`, local CanvasKit, local sqflite wasm/worker).
- **Playwright tooling:** npm/npx are blocked by the PowerShell execution policy, so commands run via `cmd /c`. WebKit installed successfully. `web_tests/` holds the tooling; `node_modules` is ignored.
- **Not done yet:** web backup download/import abstraction, iOS install guide, PWA icon/manifest polish, service worker/offline verification, app-wide max-width shell, any remaining web parity fixes.


## Web PWA — Phase 1 platform abstraction

- **One gate per concern, no UI-level `kIsWeb`:**
  - `data/web_database.dart` installs the IndexedDB SQLite factory on web, no-op on Android.
  - `data/settings_store.dart` selects the Android text file or the web `settings` table implementation.
  - `data/backup_files.dart` selects FilePicker on Android or Blob/FilePicker on web.
  - `core/platform_features.dart` hides notification-related UI on web.
- **Backup on web:** Blob + object URL + anchor download for export, and `file_picker` in-memory bytes for import. `last_backup_at` is stored in the SQLite settings table after a successful export and displayed on web Settings; Android still uses the file picker and does not show the web nudge.
- **Theme on web:** `theme_mode` is stored in the `settings` table; Android still uses `finhealth_theme.txt`.
- **Notifications:** the app has no notification plugin yet (v1.1 Phase 8 was never implemented), so there is nothing to no-op. The per-entry reminder switch is hidden when `supportsLocalNotifications` is false; existing reminder data remains in the schema.
- **Verified in Playwright WebKit (iPhone 14 profile):** added a ₹2,40,000 savings entry through the real form, reloaded, and it persisted; switched light/dark and the theme survived reload; exported a backup (1 entry, 1 snapshot) and re-imported it with the real restore dialog. No console or page errors. Screenshots in `screenshots/web/`.
- **Android regression:** 76 tests pass, `flutter analyze` clean, release APK builds. No Android behaviour was changed.
- **Not done yet:** max-width shell, web PWA manifest/icon/iOS install guide, service-worker offline verification, full Playwright flow suite.


## Web PWA — Phase 2 web parity

- **Shared backup action:** `features/settings/backup_actions.dart` now owns export (JSON → platform saver → `last_backup_at` → snackbar) so Settings and the Home nudge cannot drift apart. Android keeps the same `file_picker` save dialog and the same wording.
- **`last_backup_at` on `AppSettings`:** stored as ISO-8601 in the settings table/JSON and included in backups, so restoring on another device carries the date. Android does not display it.
- **Wide-window layout:** `_AppViewport` in `app.dart` centres the phone UI in a 480 px column when the window is at least 600 px wide on web. Below that the phone layout is untouched; Android never hits this path.
- **Parity scope:** the repo has no Insights screen, masked-amounts toggle in the app bar, trend-range switch or notification service yet (v1.1 Phases 6–8 were not implemented). Those flows are therefore not part of web parity; nothing was invented to fill the gap.
- **Verified in Playwright WebKit (iPhone 14):** add entry, reload persistence, light/dark persistence, export download, restore dialog, and a backup round trip all pass with no console errors.

## Web PWA — Phase 3 shell and iOS touches

- **Icons:** one SVG source (`assets/branding/icon.html`) is rendered to a 1024 px PNG with headless Chrome, then downscaled with `System.Drawing` by `scripts/generate_web_icons.ps1` into 512/192 any + maskable, a 180 px `apple-touch-icon.png` and the favicon. The art is full-bleed (no transparency) because iOS applies its own mask; the maskable variants use the same full-bleed art.
- **Manifest:** `name`/`short_name` FinHealth, `display: standalone`, `id`/`start_url`/`scope` = `./`, portrait, light background `#F5F7F6`, theme `#0F6B5C`. Relative `./` values keep install and scope correct for both `/` and `/<repo>/` base hrefs.
- **Shell (`web/index.html`):** iOS tags (`apple-mobile-web-app-capable`, title, `status-bar-style=default`), `viewport-fit=cover`, light/dark `theme-color`, safe-area padding on `body`, `overscroll-behavior: none`, no tap highlight or touch callout, and a CSS-only pulsing dot removed on `flutter-first-frame` (15 s failsafe).
- **Service worker:** Flutter 3.50's generated worker unregisters itself, so `scripts/build_web.ps1` strips `serviceWorkerSettings` from the generated `flutter_bootstrap.js`, deletes `flutter_service_worker.js`, and `index.html` registers the hand-written `service_worker.js`. It precaches `precache-manifest.json` (45 entries: shell, main.dart.js, CanvasKit, sqlite wasm/worker, icons, version.json), cache-first for assets, network-first for navigation with an offline `index.html` fallback, and old caches are pruned. Cache name `finhealth-v2` because v1 missed `version.json?cachebuster=…`.
- **Install guide:** shown only when the UA is iOS (including iPadOS desktop UA with touch) **and** Safari **and** not `display-mode: standalone`. "Continue in browser anyway" reveals a one-line warning and a second button; dismissal is remembered in `sessionStorage` only. Desktop, Android Chrome and standalone launches never see it.
- **Backup nudge:** on web only, Home shows one line — "Last backup: never / N days ago · Back up now" — when entries exist and the last backup is missing or ≥30 days old. Settings shows "Last backup: <date>" on web and both screens warn that backup files are unencrypted.
- **Offline + network audit (WebKit):** after one online load the worker controls the page, an offline reload still renders Home, and the recorded request origins contain only the app origin (no CanvasKit, font, or script CDN requests).
- **Fonts:** no remote font is loaded and ₹ renders correctly from the system font, so no font asset was added. This is a deliberate deviation from the plan's "bundle a font" item: bundling only matters if the platform font lacks the glyph, which iOS and Android system fonts do not. Recorded here instead of adding a ~300 KB unused asset.
- **Verified in WebKit vs real iPhone:** Playwright WebKit is not iOS Safari. Screenshot flows, offline reload, storage persistence and the Android-exported backup import are automated. Standalone status-bar/safe areas, the real Add to Home Screen sheet, the on-screen keyboard covering fields, and iOS storage eviction can only be confirmed on a device (checklist in the plan, section 11).
- **Seed for review:** the review data came from `web_tests/android-backup.json`, exported by the Android release build (10 holdings, 27 snapshots, ₹27,20,000). Restore on web reported "Restored 10 holdings and 27 snapshots".


## Web PWA — Phase 4 self-hosting, offline and update safety

- **Host decision: GitHub Pages.** It is free for **public** repositories on GitHub Free; Pages for private repositories requires a paid plan. The site is therefore public and the source is public. There is no server-side data, so nothing private is published beyond the code.
- **URL shape:** `https://<user>.github.io/<repo>/`, so the build must use `--base-href /<repo>/`. `scripts/build_web.ps1 -BaseHref /finhealth/` does this. The manifest uses relative `./` values for `id`, `start_url` and `scope`, so it resolves to the deployed path automatically.
- **Verified locally at `/finhealth/`** (served with `python -m http.server` from a parent directory): manifest `scope`/`start_url` resolve to `/finhealth/`, the service worker scope is `/finhealth/`, offline reload works, the entry survives a full browser-profile restart (persistent WebKit profile), and every request stayed on the serving origin.
- **`.nojekyll`** is copied into the build so GitHub Pages serves the compiled output verbatim instead of running Jekyll.
- **Update safety (important):** Pages ignores `_headers`, so files are served with its default `max-age=600`. A cache-first worker with a fixed cache name would keep serving the previous `main.dart.js` indefinitely. `build_web.ps1` now derives the cache name from a SHA-256 of the compiled bundle (`finhealth-<8 hex>`), so every deploy changes the worker bytes, installs a fresh cache and deletes the previous one. Navigation stays network-first with an offline `index.html` fallback, so `index.html` picks up a new deploy within Pages' 10-minute window.
- **Network audit is enforced:** `web_tests/phase4_check.js` records every request origin and fails unless it is exactly the app origin. It also asserts the manifest scope, service-worker scope, offline reload, restart persistence and that the exported backup contains the entry.
- **Pages limits (free):** 1 GB published site, ~100 GB/month soft bandwidth, ~10 builds/hour. This build is ~8 MB, so size is not a concern.
- **Not verified:** TLS, real GitHub Pages headers/CDN behaviour and the installed-app flow require the deploy and a real iPhone.

## Web PWA — Phase 5 test hardening

- **Large data:** `web_tests/phase5_check.js` generates a 200-holding backup with 36 monthly snapshots (3 years), imports it through the real restore dialog, and asserts the net worth. Import took ~5.6 s, a full reload with the data took ~7.5 s, and holdings render correctly.
- **Storage headroom:** `navigator.storage.estimate()` reported ~44 MB used of a 1 GB quota in WebKit. That number includes the CanvasKit and sqlite wasm caches, not just the database, so a real portfolio is far below it.
- **Bad file handling:** a JSON file with the wrong `app` marker is rejected with "This file is not a FinHealth backup." and no data change — the suite re-exports afterwards and still counts 200 entries.
- **Android-export → web-import** was verified earlier in the review pass with the real backup from the release APK (10 holdings, 27 snapshots, ₹27,20,000). It is kept as `web_tests/android-backup.json`.
- **Coverage note:** Playwright cannot drive every Flutter widget (no wheel in mobile WebKit, canvas-rendered lists, semantics needed for text). Verified flows are add, persistence, theme, export, restore, bad-file rejection, offline, restart, install guide and the layout captures; delete-with-undo, search/sort and masking/Insights are either untested here or absent from the repo.


## Web PWA — Phase 6 deployment

- **Live URL: https://shreyaspkl.github.io/finhealth/** (GitHub Pages, `gh-pages` branch, base path `/finhealth/`). This URL is now fixed: changing the domain or path would give the installed app a different browser storage and make it look empty.
- **Repository `shreyaspkl/finhealth` is public**, which is required for Pages on GitHub Free. The source is public; the data is not — everything stays in the browser, and there is no server-side store or login.
- **Deploy command:** `scripts\deploy-web.ps1 -RepoUrl https://github.com/shreyaspkl/finhealth.git`. It runs `flutter analyze` + `flutter test`, builds with `-BaseHref /finhealth/`, publishes `build/web` to `gh-pages`, and now aborts if the git push fails (a native-command failure previously printed a success line).
- **Update path:** every build injects a cache name derived from `main.dart.js` (`finhealth-0b930f86` for this deploy), so a new deploy changes the worker bytes and installs a fresh cache. Pages serves `Cache-Control: max-age=600` and does not support custom headers, so a deploy can take up to ten minutes to appear.
- **Verified live from this machine:** `/finhealth/` shell with the correct `<base href>`, title, apple-touch-icon, manifest `scope`/`start_url` resolving to the deployed path, 4 icons, published worker cache name identical to the local build, every request same-origin, no console errors. The published `main.dart.js` was downloaded in full and is **byte-identical** to the local build (`SHA-256 0B930F86…6D605D`), so the deployed app is exactly the bundle that passed the local suite.
- **Not verified live (yet):** the Flutter boot and service-worker install on the deployed origin. GitHub Pages is throttled to ~17 KB/s from this machine (the same route throttled GitHub release downloads earlier), so a browser first load takes many minutes. The identical bundle passed those checks locally at `/finhealth/` (`web_tests/phase4_check.js`).
- **Re-run the live check from a normal connection:** `set FH_BASE_URL=https://shreyaspkl.github.io/finhealth/` then `node web_tests/live_smoke.js`. It checks the shell, manifest, boot, service-worker scope and an offline reload.
- **Real-device checklist remains the user's** (plan section 11): Add to Home Screen, standalone status bar/safe areas, keyboard behaviour over amount fields, force-quit persistence, aeroplane-mode launch, backup export to Files and Android-backup import.


## Owed ledger — separate from net worth (2026-11)

- **Why a separate table:** lending and borrowing is a cash-flow relationship,
  not a valuation. Reusing `entries` would have added receivables to Assets,
  payables to Liabilities, allocation, snapshots, the health score and every
  existing total. `owed` is its own table and its own Riverpod notifier, so the
  Home screen, trends and backups keep their exact previous meaning.
- **Explicit product decision:** owed balances do **not** feed net worth. The tab
  shows its own "Owed to me / I owe / Net" card. An opt-in "include in net
  worth" toggle was deliberately not built; if it is wanted later it must be an
  explicit setting with a clear label, not a silent change.
- **Schema v3 is additive:** `CREATE TABLE IF NOT EXISTS owed(...)` in both
  `createV3Schema` (fresh) and `migrateV2ToV3` (upgrade). Existing entries,
  snapshots, rates and settings are untouched; a v2 database keeps its rows. A
  migration test opens a real v2 file, upgrades it and compares the resulting
  column definitions with a fresh v3 database.
- **Partial payments:** `paid_amount` is stored rather than rewriting `amount`,
  so the original agreement stays visible. `balance = max(amount - paid, 0)`.
  Settling sets `paid_amount = amount`, `status = settled` and `settled_at`;
  reopening clears `settled_at` but keeps the paid amount, which can then be
  edited.
- **Backup format is now `schemaVersion: 3`:** `owed` is exported and restored;
  v1 and v2 files still import (a missing `owed` list means "no records"), and a
  v3+ file is rejected as newer. Import validates direction/status/amount and
  duplicate ids before writing, inside the same replace-everything transaction.
  "Delete all data" and the debug sample loader clear the ledger too.
- **UI:** grouped per person in each direction, totals per person and overall,
  open/settled split, search across name and description, four sort modes,
  overdue/due-in-days chips, payment dialog, edit, reopen, delete with undo.
- **Web parity:** no platform-specific code; the SQLite-in-IndexedDB path,
  backup download/import and the 480 px shell needed no changes. Verified in
  Playwright WebKit and Android.


## Budget planner — simple rows, not an expense tracker (2026-12)

- **Shape decided with the user:** every row is just a description and an
  amount. No categories, no notes, no split transactions. Rows are either
  **Spent** or **Planned**, so the same screen answers "where did it go" and
  "where is the rest supposed to go".
- **Left = salary − spent − planned.** Chosen by the user over "salary − spent":
  planned money is committed, so it should not look available. Negative values
  show "Over by ₹…" in the error colour and a full progress bar.
- **Why not reuse `entries`:** budget rows are plans and cash-flow, not
  valuations. Keeping them in `budget_months` / `budget_items` leaves Home,
  allocation, snapshots, health score and every existing total untouched.
- **Schema v4 is additive:** `budget_months(month TEXT PK, salary, timestamps)`
  and `budget_items(id, month, kind, label, amount, created_at, sort_order)`
  with an index on `month`. Both `createV4Schema` and `migrateV3ToV4` use the
  same `CREATE TABLE IF NOT EXISTS` statements; a migration test opens a real
  v3 file, upgrades it, writes budget rows and compares the schema with a fresh
  v4 database.
- **Per-month isolation:** rows carry the `YYYY-MM` key, so deleting a month
  removes only that month's salary and rows. The selected month lives in its own
  Riverpod notifier, defaulting to the current month; the screen rebuilds when
  it changes.
- **Backup is now `schemaVersion: 4`:** exports/imports `budgetMonths` and
  `budgetItems`, still accepts v1–v3 files (missing lists mean "no budget"), and
  validates month keys, kinds, amounts, labels and duplicate ids. Restore,
  delete-all and the debug sample loader cover the tables.
- **No fake actuals:** the app has no expense feed, so "Spent" is only what the
  user typed. Nothing claims to be synced from bank data. No recurring rows, no
  auto-rollover: a future month starts empty on purpose.
- **Five tabs:** Home, Holdings, Budget, Owed, Settings. This is the practical
  maximum for the Material bottom bar on a 390 px phone; labels still fit.
- **Web parity:** pure Dart and the same SQL on both platforms; no conditional
  imports were needed. Verified in Playwright WebKit and on the Android emulator
  with a real v3→v4 upgrade.


## Budget row sheet — keyboard handling (1.3.1)

- **Bug:** the add/edit sheet padded itself by `viewInsets.bottom` but had no
  scroll view, so with the OS keyboard open the content was pushed past the top
  of the screen and the focused field was not visible while typing.
- **Fix:** the sheet now applies the keyboard inset once (outer
  `AnimatedPadding`), keeps a scrollable body inside a `Column(mainAxisSize.min)`
  + `Flexible` + `SingleChildScrollView`, and caps its height at
  `screen − keyboard − safe top`. The column shrink-wraps when there is room, so
  the sheet stays compact with the keyboard closed, and becomes scrollable when
  it does not. Both fields also set `scrollPadding` so focus scrolls them into
  view.
- **Verified on the Android emulator with the soft keyboard enabled:** the sheet
  sits above the keyboard, both fields and "Save row" are visible, typing keeps
  the field on screen, and the row saves (`screenshots/budget-keyboard.png`,
  `budget-keyboard-filled.png`, `android-1.3.1-budget-saved.png`).
- **Regression test:** `budget_screen_test.dart` simulates a 300 px keyboard
  inset in a 390×664 viewport and asserts both text fields stay fully on screen.


## Budget row editor moved from a bottom sheet to a page (1.3.2)

- **Why:** on iOS, focusing a text field inside a modal bottom sheet makes
  Safari pan/scroll the whole page (Flutter web reports no keyboard insets), so
  the entire canvas — including the field being edited — was pushed off-screen.
  Android looked fine because `adjustResize` + insets behaved as expected.
- **Fix:** `BudgetItemScreen` replaces the sheet. It is a normal route with the
  form near the top, a Save action in the app bar and a Save button in the form,
  all inside a scroll view. There is far less page to pan, so the fields stay
  visible above the iOS keyboard.
- **Shell hardening:** `web/index.html` pins the document (`position: fixed;
  inset: 0; overflow: hidden`) and resets `scrollTo(0,0)` on focus/scroll, so
  the Flutter canvas cannot be scrolled away on iOS.
- **Verified:** Android emulator with the on-screen keyboard — fields, app-bar
  Save and Save button all visible, row saved; WebKit suite still passes;
  widget test simulates a 300 px inset and asserts both fields stay on screen.
  Website now reports 1.3.2 (6).
- **Not verified:** real iPhone — the change is designed for the iOS panning
  behaviour but only the user can confirm it on the device.


## Backup import hardening, income label and tab order (1.4.0)

- **Reported bug:** export produced a valid JSON, but restoring that same file
  did nothing. The web round trip already worked, so the failure was the OS file
  picker: import used `FileType.custom` + `allowedExtensions: ['json']`, and
  iOS/Android providers often hand a downloaded backup back with a generic type,
  leaving it greyed out (or returning null) — no dialog, no error, "nothing
  happens".
- **Fix:** import now uses `FileType.any`; the content is validated by
  `BackupService.parse`. Bytes are read via `PlatformFile.readAsBytes()` with a
  fallback to `File(path)` (some providers only expose a URI path). Empty or
  unreadable files now throw `BackupFileReadException`, and the screen shows
  "Could not read that file…", "That file is not a text backup…" or the existing
  JSON/FinHealth messages instead of failing silently. Export is unchanged.
- **Verified:** WebKit exports a v4 file containing holdings, an owed record and
  a budget row, deletes nothing, re-imports that exact file and confirms the
  dialog, "Restored 10 holdings…", ₹27,20,000 on Home, the budget row and the
  owed record (`web_tests/backup_roundtrip_check.js`). On the Android emulator
  the exported 5.59 kB file was picked from Downloads (both files selectable)
  and restored; Budget then showed the restored row. Screenshots:
  `android-saf-pick.png`, `android-restore-dialog.png`,
  `android-1.4.0-budget.png`.
- **Budget copy:** "Salary" is now **Monthly income** in the summary, the edit
  dialog and the empty prompt, so the field works for any income. The DB column
  stays `salary` (no migration needed for a label change); the model documents
  that it means monthly income.
- **Tab order:** Home · Budget · Owed · Holdings · Settings. Settings stays last
  so the app remains configurable; the previous order was Home · Holdings ·
  Budget · Owed · Settings.
- **Not verified:** a real iPhone import. The picker change directly targets the
  greyed-out/nil-result behaviour, and the failure path now always shows a
  message, so a repeat attempt will either import or say why.


## Home overview, Holdings dashboard and first-run tour (1.5.0)

- **Information architecture:** the old Home dashboard (hero, trend, allocation)
  moved to **Holdings**, which is where the detail belongs. The Home tab is now
  an overview of five tiles — net worth, owed position, this month's budget,
  spend and holdings count — each of which opens the tab that owns the number.
  Assets and Liabilities on the Holdings dashboard are tappable and push the
  existing searchable list (`HoldingsListScreen`) pre-filtered to that type.
- **Navigation state** moved from `_AppShellState` to
  `state/navigation.dart` (`AppTab` + `selectedTabProvider`), so tiles and quick
  actions can switch tabs. Tab order stays Home · Budget · Owed · Holdings ·
  Settings.
- **Current-month budget tile** uses a dedicated `currentMonthBudgetProvider`
  instead of the Budget tab's browsed month, so Home always reflects today. It
  is invalidated whenever budget rows change, a backup is restored or all data
  is deleted.
- **Quick add** on Home pushes the real editors: the holding form, the budget
  row page (Spent, current month) and the owed form. No duplicate add flows.
- **First-run tour:** five pages (purpose, Home, Budget, Owed, Holdings) with
  Skip and Next, shown after the iOS install guide and before the shell. The
  completion flag lives in the SQLite `settings` table under `tour_completed`
  and is device-local: excluded from backup export and re-applied after a
  restore, so importing a backup does not re-show the tour, while a fresh
  install does. Delete-all clears it, which intentionally brings the tour back.
  Settings → About → App tour replays it without touching the flag.
- **Tests:** 105 total, including tour navigation/skip, tile values, and tile →
  tab navigation. All Playwright scripts now dismiss the tour on first launch;
  `home_check.js` covers tour → Home tiles → Budget tab → Holdings dashboard →
  assets list → reload (tour stays dismissed) → dark mode.
- **Verified:** web (WebKit) and Android emulator; APK 1.5.0 installed over
  1.4.0 with data intact. Screenshots: `home-overview.png`,
  `holdings-overview.png`, `holdings-assets.png`, `tour-welcome.png`,
  `home-dark.png`, `android-1.5.0-tour.png`, `android-1.5.0-home.png`,
  `android-1.5.0-holdings.png`.


## Budget clarity, coloured tabs and amount privacy (1.6.0)

- **Budget redesign:** the month selector uses filled-tonal arrows; the summary
  card holds income (tap anywhere to edit), a large **Left / Over by** figure and
  a progress bar. The duplicated Spent/Planned stats were removed; instead a
  colour-coded **Spent / Planned switch** (teal vs amber, with counts and totals)
  shows one list at a time. Rows have 42 px tinted icon tiles, larger amounts,
  and the add action is a labelled FAB that disappears on an empty list so it
  cannot cover the empty-state button. All helper/disclaimer text under the list
  was removed (the tour covers the explanation).
- **Colour in the tabs:** each destination has its own accent (Home teal, Budget
  blue, Owed amber, Holdings green, Settings grey); the nav indicator tint
  follows the selected tab, and Home tiles use tinted icon bubbles.
- **Amount privacy (eye):** `amounts_hidden` already existed in `AppSettings`
  but had no UI. A shared `PrivacyButton` sits in Home, Budget, Owed, Holdings
  and the holdings list app bars and flips that setting. `MaskedInr`/`MaskedLabel`
  widgets read a single `amountsHiddenProvider`, so Home tiles, Holdings hero +
  chart axes/tooltips/allocation, the holdings list totals/gains, Budget summary
  and rows, and Owed totals/rows all render `₹••••`. The choice persists in
  SQLite settings, travels through backups, and is verified after reload.
- **Tests:** 106 total (privacy test on Home asserts values disappear and the
  caption changes). Playwright: `budget_check.js` now seeds a month through a
  real backup import (UI add buttons are not exposed to semantics reliably),
  `privacy_check.js` covers toggle → Holdings masked → reload → toggle back.
- **Verified:** WebKit and Android emulator; screenshots `budget-data.png`,
  `budget-planned.png`, `privacy-hidden.png`, `holdings-hidden.png`,
  `android-1.6.0-*.png`.


## Rebrand to FinTrack and Home tidy-up (1.7.0)

- **Product name is now FinTrack** in every user-facing place: app bar, tour,
  install guide, Settings privacy line, backup dialog titles and messages,
  Android `android:label`, PWA manifest (`name`, `short_name`), page title,
  description, apple-mobile-web-app-title and README/docs.
- **Internal identifiers deliberately unchanged** so existing installs keep
  their data and updates: Flutter package `finhealth`, applicationId
  `com.shreyas.finhealth`, database `finhealth.db`, settings keys, and the
  backup `app` marker `finhealth` (old apps can still read new backups and the
  parser still accepts `FinHealth`). Backup file names are now
  `fintrack-backup-<date>.json`; content and compatibility are unchanged.
- **New logo:** white "F" with a mint rising track on a deep-teal gradient,
  defined in `assets/branding/icon.html` and generated by
  `scripts/generate_web_icons.ps1` into PWA 192/512 + maskable, the 180 px
  Apple touch icon, favicon, Android mipmaps 48–192 (previously the stock
  Flutter icon) and `assets/branding/fintrack-logo.png` used in the Home app
  bar and the tour/install guide.
- **Home:** the duplicate Spent tile is gone (Budget already owns that number);
  Home now shows Net worth, Owed, This month, and a full-width Holdings tile.
  "Overview" is replaced by a larger welcome line — "Welcome to FinTrack" on a
  fresh install, "Welcome back" once there is data — with the date underneath.
- **Verified:** 106 tests, WebKit suites (tour, Home tiles, privacy, Budget,
  offline, backup), Android emulator install over 1.6.0 with data intact.
  Screenshots: `home-overview.png`, `tour-welcome.png`,
  `android-1.7.0-home.png`.


## Import reliability, plain-English owed wording and a balanced Home (1.7.1)

- **Backup import flakiness:** the system/file picker can resolve before the
  chosen file is readable (iOS iCloud download, Android content providers), which
  made the first attempts silently do nothing. `readPickedFile` now retries the
  read for ~3 s, the Android/iOS path still falls back to the cached file path,
  and the UI now says "No file selected…" when the picker returns nothing and a
  clear message when the bytes stay unreadable. Selecting the file once and
  tapping Restore should now work first time.
- **Owed wording:** directions are "I will get" and "I need to pay" everywhere
  (tabs, summary, form labels, empty states, Home rows), replacing "Owed to me /
  I owe". Net reads "… to receive / to pay". Internals still use
  `receivable`/`payable`.
- **Budget:** "Left" already subtracted planned amounts; the summary now states
  the formula ("Income - spent - planned") under the figure so it is obvious.
  The row editor is labelled **Add expense / Add planned expense / Save
  expense**, the FAB reads **Add expense / Add planned**, and the Home quick
  action is **Expense** instead of "Budget row".
- **Home layout:** the duplicated Holdings tile is gone (net worth opens the same
  dashboard), and the hero net-worth tile is replaced by a single card of four
  equal rows — net worth, I will get, I need to pay, this month — so no metric is
  visually privileged. Quick add is Expense · Holding · Money.
- **Verified:** 106 tests, WebKit suites (Home, privacy, Budget, Owed, backup
  round-trip incl. v4), Android emulator install over 1.7.0. Screenshots
  `home-overview.png`, `owed-list.png`, `budget-data.png`, `android-1.7.1-*.png`.


## Import: readable bytes and a paste fallback (1.7.2)

- **Root cause found with the user's actual backup (6.7 KB, schema 4):** the JSON
  was valid and imported in WebKit, so the failure was the OS/file-picker path
  returning a file whose bytes the app could not read — not the backup itself.
- **Web/PWA:** import no longer uses `file_picker` at all. It creates a plain
  `<input type="file">` and reads the selected File with `FileReader`
  (`readAsArrayBuffer`), i.e. the normal browser upload path, with a cancel
  event and a focus-based cancel fallback. This is the path that was unreliable
  inside the installed iOS web app.
- **Android/iOS native:** byte reads retry for ~3 s (iCloud downloads, provider
  caches), then fall back to the cached path; failures now say what to do.
- **Paste backup text:** Settings → Data → "Paste backup text" accepts the JSON
  text directly and runs the same confirm/restore flow, so a hostile picker can
  never block a restore.
- **Verified:** the attached `finhealth-backup-20261202-1246.json` imports on
  WebKit (dialog + "Restored 6 holdings, 3 snapshots, 6 owed records and 1
  budget row") and on the Android emulator through the system picker
  (`android-1.7.2-restored.png`). The paste path was exercised in WebKit too.
- **Also verified:** settings file accidentally truncated by a generation script
  during development; restored from git and re-applied, so the tree is intact.

