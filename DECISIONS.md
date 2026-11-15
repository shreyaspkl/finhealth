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
