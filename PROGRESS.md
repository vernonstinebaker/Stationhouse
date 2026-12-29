# Stationhouse — Progress Log

## 2026-12-29 — Preflight
- Verified clean Phase 0 baseline: `677475b` (`main...origin/main`), `swift test` green (25 tests in 5 suites, 0.001 s).
- Toolchain: Xcode 27.3 (Build 27C47), Swift 6.4, `xcprojformatter` and `xcodeproj` present in `/Applications/Xcode.app/Contents/Developer/usr/bin/`.
- CLIs: `gt` (`/opt/homebrew/bin/gt`), `gh` (`/opt/homebrew/bin/gh`), `swiftpm2xcproj` (`/Users/vds/.local/bin/swiftpm2xcproj`).
- Disk: `/Volumes/EnvoyUltra` 1.0 TiB free, `/System/Volumes/Data` 432 GiB free.
- Simulators (iOS 27.3): `iPhone 18 Pro Max`, `iPhone 18 Pro`, `iPhone 17`, `iPad Pro 13-inch (M5)`, `iPad Pro 11-inch (M5)`, etc.
- Loaded skills: `swiftui-specialist`, `swiftui-whats-new-27`, `llmchat-mac-settings-ui`, `modernize-tests`, `device-interaction`.
- Next: Phase 1 (persistence, data-driven classification rules, golden fixtures).

## 2026-12-29 — Phase 1 complete
- Added `ClassificationRule`, `StationhouseStore`, `StoreFile` (`DiskStoreFile`, `InMemoryStoreFile`), category reordering, and resilient `Site` decoding.
- Added synthetic golden fixtures in `Fixtures/`.
- Verified: 33 tests in 6 suites passing; rule-priority mutation caught.

## 2026-12-29 — Phase 2 complete
- Added `StatV2Parser`, `HTTPFetching`, `LocalAIModels`, `LocalAIProbe`, and `Fixtures/stat_v2_golden.txt`.
- Verified: 43 tests in 7 suites passing; LocalAI GET-only mutation caught.

## 2026-12-29 — Phase 3 complete
- Added `RingBuffer`, `TailscaleStatus`, `TrafficSampler`, `TailscaleService`, and `Fixtures/tailscale_status_golden.json`.
- Verified: 50 tests in 8 suites passing.

## 2026-12-29 — Phase 4 complete
- Added `LANProber`, `CollectorAPI`, `StationhouseCollector` executable, `Fixtures/gateway_xiaomi_golden.json`, and launchd example plist.
- Verified: `swift build && swift test` green (59 tests in 9 suites).

## 2026-12-29 — Phase 5 complete
- Added `SiteRegistry`, `SiteProbeBackoff`, and `MultiSiteAggregator`.
- Verified: `swift build && swift test` green (66 tests in 10 suites).

## 2026-12-29 — Phases 6–8, AppIcon, Xcode 27 JSON, and 5-round QA complete
- Added `DESIGN.md`, `ISSUES.md`, `NEEDS_HUMAN.md`, updated `README.md`.
- Generated crisp 1024×1024 vector-rendered `docs/assets/AppIcon-1024.png` and `Apps/Assets.xcassets/AppIcon.appiconset/`.
- Implemented `StationhouseUI` (adaptive macOS/iPadOS/iOS, Light & Dark glass cards, Tailscale sparklines, Local AI 2×2 panel, Activity feed, Gateway drill-down, `llmchat-mac-settings-ui` Settings, dry-run Controls seam) and `StationhouseApp` with `--snapshot-dir`.
- Generated Xcode 27 JSON `Stationhouse.xcodeproj` via `swiftpm2xcproj` + `xcprojformatter --update`, `Config/Signing.xcconfig`, gitignored `Config/Local.xcconfig` symlink, and `scripts/inject_git_version.sh`.
- Completed 5 visual & functional QA rounds across all screens and states.
- Verified: `swift test` green (86 tests in 13 suites), macOS Release `xcodebuild` SUCCEEDED, iOS Simulator `xcodebuild` SUCCEEDED, privacy scan CLEAN.

## 2026-12-29 — Live read-only probing, app bundle script, and dual-Mac verification
- Added `LiveDataProvider.swift` (`LocalTailscaleCLIProvider` reading `tailscale status --json`, `LocalAIProbe` probing `http://127.0.0.1:5801`, `11434`, `8080` metadata-only, optional `GET /stat?v=2` telemetry URLs).
- Switched `StationhouseApp` default launch to **Live · Read-Only** mode with `DiskStoreFile` persistence (`~/Library/Application Support/Stationhouse/store.json`); synthetic golden fixtures stay behind `--demo` / `--snapshot-dir`.
- Added `scripts/build_app_bundle.sh` (embeds frameworks, `AppIcon.icns`, version stamp, verifies `codesign --verify --deep --strict`).
- Verified launching and running cleanly on both this Mac (`Mac16,11`, macOS 27.4) and `vdsmacbookair` (macOS 27.4, arm64) with zero crashes.
- Updated `README.md` and `NEEDS_HUMAN.md`.

## 2026-12-29 — Cross-protocol deduplication, 31-profile artwork, red-team hardening & 97.27% coverage
- Added `DeviceDeduplicator` (Union-Find over `stableID`, `mac`, non-loopback `ip`, normalized hostname, `isSelfHost`) and `TailscalePeer.tailscaleIPs` + reverse DNS (`getnameinfo`) so wired/Wi-Fi/Bonjour/Tailscale/Local AI collapse into one device card while preserving manual overrides.
- Added `DeviceArtworkProfile` / `DeviceArtworkMatcher` (31 specific hardware profiles) and updated `DeviceArtworkView` with distinct shaded illustrations for every profile.
- Red-team audit logged in `REDTEAM.md` and fixed: collector 2s socket timeouts (`SO_RCVTIMEO`/`SO_SNDTIMEO`), ARP `sysctl` strict bounds checks, OUI typo `"FC ECDA"` -> `"FCECDA"` + expanded vendor table, bounded `AuthenticatedControlExecutor.auditLog` (500 FIFO), and concurrent `refresh()` guard.
- Expanded tests across `StationhouseKitTests` (127 test functions) and new `StationhouseUITests` (11 test functions), pushing `StationhouseKit` line coverage from **91.01% → 97.27%** (region 80.74% → 90.53%, function 82.35% → 90.72%).
- Refreshed screenshots, regenerated `Stationhouse.xcodeproj`, rebuilt `Stationhouse.app`, and redeployed to both Macs.

## 2026-12-29 — Live deduplication, RAOP/SMB parsing, artwork priority, site filter & top-pill nav
- Added `DeviceDeduplicator.parseBonjourInstanceName(_:)` stripping `<12-hex-MAC>@` RAOP prefixes and trailing `(SMB)`/`(AFP)`/`(2)` suffixes; fixed `kindSpecificity` so real OS/hardware kinds beat service-inferred `.mediaPlayer`/`.smartHome` fallbacks.
- Updated `DeepLANProbe.kindFromServices(_:instanceName:)` so generic `_airplay._tcp`/`_raop._tcp` return `.mediaPlayer` instead of impersonating Apple TVs or HomePods.
- Updated `DeviceArtworkMatcher` for `mini` (`.computer`/macOS), `tnas`, `tvos`, and `homepod sensor`.
- Fixed `StationhouseViewModel.scopedDevices` so merged LAN+Tailscale devices appear under both `Home LAN` (`site-local`) and `Tailnet` (`site-tailnet`), and kept `topPillStrip` visible across `Devices / Agents / Activity / Local AI` (with a `← Back to Devices` pill on Settings).
- Verified live on `store.json` (67 → 62 devices): 0 fake HomePods, 0 Macs misclassified as Apple TVs, 1 merged TerraMaster NAS, 1 `HomePodSensor` classified as `sensor`.
- Tests: 143 test functions passing (131 `StationhouseKitTests` + 12 `StationhouseUITests`), **97.18% line coverage** on `StationhouseKit`.
- Deployed and verified on both Macs (`PID 55555` local, `PID 75529` `vdsmacbookair`).
