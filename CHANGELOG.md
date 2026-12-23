# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- In-app update downloads (client 1.6.0): after the manual update check finds a newer version, “设置 → 应用更新” can download the APK inside the app, showing progress and falling back across the `gh-proxy.com`, `ghproxy.net` and GitHub Release HTTPS mirrors published in `updates/android.json`. The downloader verifies the byte size and SHA-256 before offering “安装新版本”, which hands the verified package to the Android system installer for confirmation; a “改用浏览器下载” fallback and explicit unknown-sources permission guidance remain. The release workflow now publishes mirror addresses alongside the APK hash and size.
- Flutter Android client (`client/`) with a pure-Dart local conversion engine: MTZ reading, package mapping, icon normalization, HNT packaging, preview rendering, self-verification, local job history and share/export.
- Cloud-synced Flutter migration strategies (client 1.3.0): `strategy/manifest.json` and `strategy/xiaomi_to_honor.json` are published in the repository, and the client checks them over HTTPS at launch or on demand, verifies size, SHA-256 and the Xiaomi→HONOR direction, caches the result, and applies it to the next job without reinstalling the app. `scripts/publish_strategy.ps1` publishes a new version; the bundled strategy remains the offline fallback. The release APK requests `INTERNET` only for this HTTPS strategy sync; theme files are never uploaded.
- GitHub Actions Android release workflow (`.github/workflows/android-release.yml`): pushes to `main` analyze and build a release APK and upload it as a workflow artifact; matching `v*` tags also publish a GitHub Release and commit the generated `updates/android.json` update manifest back to `main`.
- In-app update check (client 1.4.0): “设置 → 应用更新” reads `updates/android.json` over HTTPS (raw.githubusercontent.com with a jsDelivr fallback), validates its fields, compares versions and opens the GitHub Release download page in the system browser when a newer version is available. Downloading and installing the APK remain manual; the app never silently downloads or installs an update.
- Deterministic archive output (stable timestamps and ordering).
- External data directory override via `--data-dir` / `THEMESHIFT_DATA`.
- Unit and end-to-end test suite built on the standard library.

### Changed

- Added a top-right "任务列表" shortcut to completed and failed tasks (client 1.5.1): tapping it archives the current result and returns straight to the recent-task list without switching tabs. The current task scroll position is reset, and opening a history item restores its details; both controller and widget/golden tests cover the round trip.
- Simplified the Flutter client flow and reduced screen clutter (client 1.5.0): the "移植" page is now a single page — after picking an `.mtz`, the detected direction and the primary "开始移植" button appear immediately. Icon margin, dry-run and metadata are folded into "图标与输出" / "主题信息" accordions, and platform selection appears only when the engine offers multiple routes. The "任务" page shows only the active task or recent history with details in expandable sections; "平台能力" became a concise "设置" page for strategy sync and app updates. Tabs are now 移植 / 任务 / 设置, and the mobile screenshots were regenerated.
- Flutter client exported files now use ASCII-only names: `<ascii-title>_honor_icons.hnt` and `<ascii-title>_honor_icon_mapping.txt`. The title fragment keeps ASCII letters, digits, `.`, `-` and `_`, and falls back to `theme` when a Chinese-only title leaves nothing; metadata inside the theme still keeps the original Chinese title.
- Flutter client release builds (local script and GitHub Actions) now share a committed public debug keystore (`client/android/app/debug.keystore`), so locally built and CI-built sideload APKs have the same signature and can install over one another. This certificate is not intended for store distribution; production signing still needs a private keystore outside the repository.
- Flutter client 1.4.0 (`1.4.0+5`) updates the in-app version and the release notes; the update manifest is read at user request only, while migration strategies keep syncing automatically at launch.
- Unified the Flutter Android client on Forui's stock `FTheme.neutral.light.touch` theme. All pages now use Forui widgets and theme tokens only; the custom Material palette, text styles and hand-styled components were removed, and the mobile screenshots were regenerated from the Forui UI.
- Flutter dry-run now validates the icon margin (while still skipping target image normalization and output self-checks).
- Flutter job and history JSON records use a temporary file plus platform-aware replacement instead of writing directly to the final path.
- Flutter ZIP reader now resolves per-entry ZIP64 sizes and offsets from central-directory extra fields instead of rejecting all ZIP64 entries.

### Fixed

- Flutter icon downscaling now premultiplies alpha before filtering and restores straight alpha afterwards, preventing dark fringes around transparent edges.
- Flutter file picks using `content://` streams are now copied through a size-limited cache; partial files, replaced selections, completed/failed jobs and stale startup cache files are cleaned up.
- Flutter output publication now stages both artifacts, preflights destinations, backs up existing files and rolls back on failure instead of deleting the previous outputs first. Theme and report remain two individually atomic files, not a cross-file transaction.
- Flutter output self-check counts missing DOS attributes in both the outer and inner ZIP archives and reports the real count when `icons` is missing.
- Golden-test font discovery no longer hard-codes the Flutter SDK path; the regenerated result golden reflects the corrected image bytes.

## [1.2.0] - 2026-11-01

### Added

- Adjustable icon margin: Web slider and `--icon-margin`, with capability-driven bounds, server-side validation and a read-back safe-area check.
- Faster icon generation: parallel icon rendering (overridable via the HONOR profile's `icon.workers`), PNG encoding without the slow `optimize` filter search, streamed ZIP entries and a cheaper read-back verification.

### Changed

- Split the Web workspace into grouped steps (文件与方向 → 图标设置 → 任务结果) and moved platform capabilities into a dialog, so each screen stays focused instead of stacking every panel on one page.
- Restyled the Web UI in an iOS-like flat language: `#f2f2f7` grouped background, white cards with hairline separators, system typography, a single blue accent and no gradients, glass blur or layered shadows; paddings and type sizes were tightened to fit more information per screen.

### Fixed

- Generated `.hnt` entries now record Windows/DOS file attributes (`create_system = 0`, attribute byte `0x20`); self-verification rejects archives without them. Packages built by 1.1.0 still need to be regenerated.
- Folders are now written as explicit ZIP directory entries with the DOS directory attribute (`0x10`), ordered before their contents, instead of relying on implicit paths.
- Fixed jagged icon curves: the canvas no longer uses the icon as a paste mask (which squared alpha and collapsed antialiasing); large reductions now use area averaging instead of ringing Lanczos.
- HONOR browser mapping now accepts both Xiaomi browser packages (`com.android.browser`, `com.miui.browser`) for the target `com.honor.browser`.
- Removed the incorrect Mi Home → HONOR MagicHome (`com.hihonor.magichome`) alias.
- Added Xiaomi Music (`com.miui.player`) mappings to HONOR Music (`com.hihonor.music`, `com.hihonor.cloudmusic`), and kept Mi Home (`com.xiaomi.smarthome`) under its own package instead of dropping it.

## [1.1.0] - 2026-11-01

### Added

- Optional local Web workspace: FastAPI/Uvicorn API and zero-build HTML/CSS/JavaScript UI.
- Upload, capability-driven platform choices, metadata overrides, dry-run analysis, task progress, downloads and cleanup.
- Bounded in-process conversion queue with private task directories, result expiry and download leases.
- Schema v2 independent reader/writer roles per vendor; schema v1 remains compatible.
- Versioned neutral IR resource modules and injectable module transformers for future non-icon migration.
- Generic named build checks, API integration tests, multipart lifecycle tests and an optional real-browser smoke script.

### Changed

- CLI and Web share the transport-independent MigrationService.
- Output validation failures return exit code 5 and do not publish a new artifact.
- Explicit work directories now contain isolated per-run subdirectories, avoiding concurrent cleanup collisions.
- Xiaomi metadata preserves optional version, English title and descriptions.

### Security

- Bounded archive/image decoding, portable path/alias checks, ZIP-bomb limits and damaged-input error handling.
- Same-origin request checks, upload quotas, immediate multipart spool cleanup on errors/cancellation, and safe artifact-only downloads.

Only Xiaomi → HONOR icons are currently implemented; reverse directions, other vendors and full-theme modules are extension points, not shipped conversions.

## [1.0.0] - 2026-11-01

### Added

- One-click migration from Xiaomi `.mtz` icon themes to HONOR `.hnt` icon themes.
- HONOR icon canvas normalization: 192x192 canvas, 172x172 content area.
- HONOR preview rendering: `icon_small.jpg` (510x345, 3x2),
  `icon_small_1.jpg` (640x640, 2x2), `preview_icons_0/1.jpg` (1080x2160).
- `description.xml` writer with UTF-8 (no BOM), Unix line endings and
  `extraContentFlag = "5"`.
- Data-driven system package mapping, third-party package passthrough and
  optional target package allow-list (`--packages`).
- Extensible platform layer: new platforms are added through JSON profiles,
  JSON mappings and a `module:Class` implementation reference.
