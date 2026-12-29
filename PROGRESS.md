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

## 2026-12-29 — IEEE OUI DB, read-only MiIO discovery, ARP fix, UI polish & collector poll loop
- Bundled full public IEEE `oui.csv` (37,971 entries) in `Sources/StationhouseUI/Resources/oui.csv` and copied into `Contents/Resources/oui.csv` by `scripts/build_app_bundle.sh`; added thread-safe `OUIDatabase` with quoted CSV parsing and vendor shortening (`Xiaomi / Imilab`, `OrangePi (Xunlong)`, `Lierda IoT`, `TP-Link`, etc.).
- Fixed `DeepLANProbe.vendorHint(forMAC:)` to consult `OUIDatabase.shared` first (also correcting the old hardcoded `6C3B6B` typo to `Routerboard.com`). Added `_miio._udp` and `_googlecast._tcp` to Bonjour browse, plus strictly read-only UDP 54321 32-byte hello broadcast `discoverMiIODevices`.
- Scoped `readARPTable()` to `#if os(macOS)` so iOS Simulator builds cleanly (`IOS BUILD SUCCEEDED`).
- Fixed ARP default classification in `StationhouseViewModel` (unknown hosts default to `.unknown`/`.genericNode` instead of `.hub`/`.networkSwitch`; `.1` -> `.router`; Xiaomi/Imilab/Lumi/Aqara/Mijia -> `.bluetoothController`; Xunlong/OrangePi/Radxa/Raspberry -> `.singleBoardComputer`). Expanded `ClassificationRule` (`vendor-home`) and `DeviceArtworkMatcher` (`imilab/lumi/mijia/miio`, `xunlong`). Added MiIO observation section `3b` and fixed unused `siteID` warning.
- UI polish: fixed Light-mode active state contrast on the floating left rail and top pill strip (`StationhousePalette.accent`), removed duplicate inner headers on `LocalAIView`/`AgentsView`/`ActivityView`, added per-peer mini-sparklines with `AGGREGATE TRAFFIC` divider in the Tailscale inspector, and added inline 3pt CPU/GPU utilization bars on compute cards.
- Wired live read-only `tailscale status --json` poll loop and rolling 90-minute `TrafficSampler` history into `Sources/StationhouseCollector/main.swift` via thread-safe `SnapshotBox`.
- Verified: `swift test --enable-code-coverage` green — **149 tests passing** (`133` in `StationhouseKitTests` across 17 suites + `16` in `StationhouseUITests`), 0 warnings, **96.68% line coverage** on `StationhouseKit` (`2123/2196` lines).
- Verified live `store.json` (`63` devices): `0` ARP hosts misclassified as `hub` (down from `31`), `network` reduced `31 → 8` (genuine routers/APs), `3` Xiaomi/IoT devices recognized under `home`, `3` SBCs recognized (including OrangePi/Xunlong). MiIO broadcast returned `0` responses on this run (noted in `NEEDS_HUMAN.md`).
- Deployed signed `Stationhouse.app` cleanly via `tar` (preserving `.framework` symlinks) to both Macs (`LOCAL CODESIGN OK` PID `70813`, secondary Mac `MBA CODESIGN OK` PID `77171`).
- Recaptured all 14 screenshots in `docs/screenshots/` and visually verified Light/Dark Devices, Local AI, Agents, and Activity.

## 2026-12-29 — Network labels, scrollable Tailscale list, Topology Tree, lazy port scanner & multi-node AI
- Added `ScannedPort` & `PortCatalog` (`Sources/StationhouseKit/ScannedPort.swift`) covering common homelab, network, telemetry (`:5280`), LLMServerPlus (`:5801`), Decision Model (`:5812`), TensorFold (`:8888`/`:8889`), Ollama (`:11434`), llama.cpp (`:8080`), and MiIO (`:54321`) ports.
- Extended `LocalAIBackendKind` with `.tensorFold` and `.healthJSON`, added backwards-compatible `hostDeviceID` and `authRequired` fields, and enhanced `LocalAIProbe` (strictly `GET`-only) to handle `401/403` + `200 /health` (auth-protected TensorFold/OpenAI servers) and `404` + `/health` JSON `model` field (decision servers).
- Added `DeviceDeduplicator.mergeWithMetadata` returning unioned IP addresses and Bonjour services per merged device.
- Upgraded `DeepLANProbe`: `"Private Wi-Fi"` & `isVirtualBridgeIP` / `isLocallyAdministeredMAC` helpers, read-only `scanPorts(host:ports:)` with `fetchHTTPBanner(host:port:)` (`<title>` / `Server:` header).
- Upgraded `LiveDataProvider`: probes local + online macOS/Linux Tailscale peers concurrently (`GET`-only) for AI services (`:5801`, `:8888`, `:8889`, `:5812`, `:11434`, `:8080`) and `GET /stat?v=2` (`:5280`).
- Improved ARP naming in `StationhouseViewModel` (`Virtual Bridge`, `Private Wi-Fi`, `<Vendor> Router (.1)`, `<Vendor> Mesh / AP`, `ASUS Device`).
- Added `TopologyTreeView` (`.tree` tab, `⌘2`) with multi-root site/device disclosure tree, AI services & served models, Bonjour services, sub-devices, open ports, inline `Scan`/`Rescan`, and `Expand All`/`Collapse All`.
- Fixed `DevicesView` Tailscale inspector to remove `.prefix(5)`, add `Online Only` / `Showing All` toggle, and wrap peers in a dedicated scrollable list; added `DeviceInspectorSheet` & card context menu `Scan Ports`; added `Auth Required` badge in `LocalAIView` and `Local models` card.
- Verified: `swift test --enable-code-coverage` green — **158 tests passing** (`140` in `StationhouseKitTests` + `18` in `StationhouseUITests`), 0 warnings, **96.44% line coverage** on `StationhouseKit` (`2354/2441` lines).
- Verified live `store.json` (`62` devices): `TP-Link Router (.1)` + 5× `TP-Link Mesh / AP`, 2× `Virtual Bridge`, `ASUS Device (.28)`, and 11× `Private Wi-Fi` (randomized MAC).
- Rebuilt Xcode 27 JSON project, signed macOS bundle (`LOCAL CODESIGN OK` PID `83321`, secondary Mac `MBA CODESIGN OK` PID `78567`), and `IOS BUILD SUCCEEDED`.
- Recaptured 15 screenshots (including new `tree-dark.png`) and visually inspected `tree-dark.png`, `devices-dark.png`, and `devices-light.png`.

## 2026-12-29 — Full Audit Remediation (P0 / P1 / P2 / P3)
- **Milestone 1 (`c4c4df8`):** Added `DeviceReconciler`, schema-v2 `StationhouseStore` (`deviceIDAliases`, `controlOptIns`, `activityEvents`), `DiskStoreFile` corrupt-file quarantine (`StoreLoadError.corruptFile`), canonical MAC-based device IDs & override migration, site `lastSeen` preservation + URL validation + delete cascade, stale telemetry guards & canonical RTT mapping, `StatV2Parser` `UInt64`/`Int64` temperature overflow fix, `extractHTMLTitle` Unicode safety, site-scoped dedup, and `MultiSiteAggregator`/`SiteRegistry` `autoCategory` preservation.
- **Milestone 2 (`de9d0fd`):** Hardened `LocalTailscaleCLIProvider` & `stationhouse-collector` (stderr->nullDevice, 5s deadlines, Linux CLI paths, `SO_NOSIGPIPE`/`MSG_NOSIGNAL`, `writeAll` loop, 16-slot concurrent client queue, 10s poll interval = 90 min, optional `STATIONHOUSE_BIND_HOST` & constant-time `STATIONHOUSE_BEARER_TOKEN`).
- **Milestone 3 (`9688853`):** Added `CollectorClient` + wired `SiteRegistry`/`SiteProbeBackoff` multi-site polling into `StationhouseViewModel`, retained unreachable local AI endpoints (`local-self` fallback), per-peer AI backoff, concurrent reverse DNS + TCP RTT probes, `formatByteCount` scaling, Agents per-peer sparklines, compute card CPU history, IP-change port cache invalidation, removed UDP `54321` from TCP scan, and added Settings up/down reorder chevrons.
- **Milestone 4 (`11a4ae8`):** Adaptive compact/narrow layouts (`GeometryReader` inspector collapse <900pt, Settings compact picker, `minWidth: 720`, macOS-only sheet `minWidth`), 5-tab compact `TabView`, child/IP search, `--` for unreachable/auth-gated Local AI `LOADED`, offline badge precedence, category `symbolName` persistence + delete confirmations, inline `"Move to Category"`, site-scoped inspector, stale Tailscale banner/pill, Reduce Motion + VoiceOver traits + iPadOS shortcuts, `Devices` title, `primary.opacity(0.08)` Light border, and true empty-site state.
- **Milestone 5:** Enforced `AuthenticatedControlExecutor` `maxAuthAge = 300s` + `ControlAuthenticating` / `DryRunStubAuthenticator`, streaming 4 KiB `fetchHTTPBanner`, background `StorePersistenceActor`, `ActivityLog.prune`, `SparklineDownsampler` in `SparklineView`, `NSLocalNetworkUsageDescription` + `NSBonjourServices` in `scripts/build_app_bundle.sh` `Info.plist`, and synced `ISSUES.md`, `DESIGN.md`, `PLAN.md`, `README.md`, `NEEDS_HUMAN.md`.
- Verified: **180 tests passing** (`151` kit + `29` UI), 0 warnings, **95.97% line coverage** on `StationhouseKit` (`2597/2706` lines).

## 2026-12-29 — Fix `DeviceReconciler` duplicate online/sleeping entries + Hide Offline filter
- Root cause: When P0-2 introduced canonical `mac-<hex>` IDs, `DeviceReconciler.reconcile` checked only raw `prev.id` against `incoming.map(\.id)`, so pre-P0-2 `arp-<mac>`, `mdns-<name>`, and `ts-<id>` entries lingered as `sleeping`/`offline` duplicates alongside their live `mac-<hex>` replacements (99 devices, 37 duplicate-name groups).
- Fixed `DeviceReconciler.reconcile(previous:incoming:aliases:at:sleepGraceSeconds:)` to deduplicate against `aliases`, `arp-`→`mac-`, canonical hostname, and non-generic exact name within the same site bucket (while keeping distinct `localhost` Tailscale iOS peers separate), and deduplicate `previous` itself preferring canonical `mac-` and most-recently-seen entries.
- Wired `aliases: deviceIDAliases` in `StationhouseViewModel.applyDiscoveryCycle` and `pollConfiguredCollectors`.
- Added `hideOfflineDevices` toggle (`"Hide Offline"` / `"Offline Hidden"` pill on `Devices` and `Tree` + compact site menu item), hiding `.offline` devices while keeping `.online` and `.sleeping` visible.
- Verified: **182 tests passing** (`152` kit + `30` UI), 0 warnings, **95.89% line coverage** on `StationhouseKit` (`2680/2795` lines).
- Verified live `store.json` after dual-Mac deploy (`LOCAL CODESIGN OK` PID `27060`, secondary Mac `MBA CODESIGN OK` PID `82466`): **99 → 62 devices**, duplicate-name groups **37 → 1** (only the 5 distinct Tailscale iOS `localhost` peers).

## 2026-12-29 — Remove redundant top view-switcher pills
- Removed the duplicate view-switcher pill group and `"Back to Devices"` pill from `DashboardRootView.topPillStrip` so the floating left sidebar is the single navigation control.
- Kept category filter pills (`All / Computers / Network / Home / Media`) on `Devices` and the `"Hide Offline"` toggle pill on `Devices`/`Tree`; hid the strip entirely on `Agents`, `Activity`, `Local AI`, and `Settings`.
- Recaptured all 15 screenshots and visually inspected `devices-dark.png`, `devices-light.png`, and `local-ai-dark.png`.

## 2026-12-29 — Search clear button, pill alignment, live counts, Smart Home label & scroll reset
- Added inline `xmark.circle.fill` clear button inside the search/filter box when non-empty.
- Aligned `topPillStrip` with category filter pills flush-left (`All`, `Computers`, `Network`, `Smart Home`, `Media` with live tabular device counts via `deviceCount(forCategoryID:)`) and `Hide Offline` flush-right.
- Renamed built-in `Home` category display name to `Smart Home` (keeping `id: "home"` unchanged; auto-migrates existing live store labels).
- Added `ScrollViewReader` scroll-to-top reset when switching categories or sites, plus contextual empty-state titles and quick recovery buttons (`Clear Search`, `Show Offline`, `Show All Sites`).
- Verified: **183 tests passing** (`152` kit + `31` UI), 0 warnings; visually inspected updated `devices-dark.png` and `devices-light.png`.

## 2026-12-29 — Shared Tailscale peer path classifier (`This device` / `Direct` / `Peer relay` / `DERP` / `Idle` / `Offline`)
- Expanded `TailscalePeerPath` in `Sources/StationhouseKit/TailscaleStatus.swift` with `.thisDevice`, `.direct`, `.peerRelay(String)`, `.derp(String)`, `.idle`, and `.offline` plus a single `displayLabel` property used across all views (`"This device"`, `"Direct"`, `"Peer relay · <host>"`, `"DERP · <REGION>"`/`"DERP"`, `"Idle"`, `"Offline"`).
- Decoded `PeerRelay` on `TailscalePeer`, added `extractHost(fromPeerRelay:)`, and resolved matching peer hostnames inside `TailscaleStatus.decode(from:)`. Marked `Self` with `isSelf = true`.
- Wired `peer.path.displayLabel` into `StationhouseViewModel`, `DevicesView` (removed duplicate `pathLabel`), and `AgentsAndAIViews` (also fixed `GlassCard` wrapping so each peer's sparkline sits inside the same card).
- Verified: **185 tests passing** (`154` kit + `31` UI), 0 warnings, **95.68% line coverage** on `StationhouseKit` (`2789/2915` lines); inspected updated `agents-dark.png` and `devices-dark.png`.

## 2026-12-29 — Session Peak RAM tracking (`MemoryPeakTracker`, high-water warnings & Reset Peak)
- Added `Sources/StationhouseKit/MemoryPeakTracker.swift` (`MemoryPressureLevel`, `MemoryPeakRecord`, `MemoryPeakTracker`) tracking rolling session high-water RAM usage per canonical device ID (`>=85%` `.elevated`, `>=95%` `.critical`), ignoring `nil` `memUsedMB`, preserving `totalMB` if later samples omit it, keeping the timestamp of when the peak was first reached, and supporting `reset(deviceID:)`, `resetAll()`, and `prune(keepingDeviceIDs:)`.
- Added `DashboardFormatting.formatMemoryMB(_:)` in `Sources/StationhouseKit/DashboardHelpers.swift` (`nil` → `--`, `<1024` → `M`, `>=1024` → `%.1fG`).
- Wired `memoryPeakTracker` and `memoryPeaksByDevice` into `StationhouseViewModel` (seeded in demo mode including elevated 4 GB `vps-edge` peak, updated in `applyDiscoveryCycle`, pruned in `pruneStaleCaches`/`deleteSite`, exposed `resetMemoryPeak(for:)`).
- Updated `DevicesView`: `DeviceCardView` shows formatted `MEM` and a semantic `PK` line when pressure is elevated/critical or peak exceeds current usage; `DeviceInspectorSheet` adds a **Memory & Session Peak** card with current/peak usage, `High`/`Critical` badge, relative timestamp, and **`Reset Peak`** button.
- Added `Tests/StationhouseKitTests/MemoryPeakTrackerTests.swift` and `resetMemoryPeakClearsTrackedDevicePeak` in `Tests/StationhouseUITests/AuditP1UITests.swift`.
- Verified: **192 tests passing** (`160` kit across 19 suites + `32` UI across 4 suites), 0 warnings, **95.94% line coverage** on `StationhouseKit` (`2,833/2,953` lines); `Stationhouse.xcodeproj` regenerated; iOS Simulator (`StationhouseUI`) `BUILD SUCCEEDED`; signed macOS Release bundle verified on both Macs (`LOCAL CODESIGN OK`, `MBA CODESIGN OK`).

## 2026-12-29 — Adaptive two-cadence, power- and visibility-aware polling
- Added `Sources/StationhouseKit/PollingPolicy.swift` (`PollingContext`, `PollingCadence`, `PollingPolicy`) defining four tiers: Active+AC (`10s` fast / `60s` LAN), Active+Battery/LPM (`15s` fast / `60s` LAN), Hidden+AC (`30s` fast / `180s` LAN), Hidden+Battery/LPM (paused, `60s` check).
- Added `Sources/StationhouseUI/PowerStateReader.swift` reading `ProcessInfo.processInfo.isLowPowerModeEnabled` and macOS `IOKit.ps` (`kIOPSBatteryPowerValue`, safely returning `false` on desktop Macs without batteries).
- Updated `Sources/StationhouseUI/LiveDataProvider.swift` to cache ARP, Bonjour, MiIO, and RTT results (`lanCapturedAt`, `didRunLANDiscovery`) so fast telemetry/Tailscale ticks skip heavy LAN sweeps without dropping LAN-only devices from `DeviceReconciler`.
- Updated `Sources/StationhouseUI/StationhouseViewModel.swift` (`isAppActive`, `activePollingCadence`, `setAppActive(_:)`, adaptive `startLivePolling()`, manual `refresh(forceLANDiscovery: true)`), and wired `@Environment(\.scenePhase)` in `Sources/StationhouseApp/StationhouseApp.swift`.
- Added `Tests/StationhouseKitTests/PollingPolicyTests.swift` and `setAppActiveUpdatesPollingCadenceAndFlag` in `Tests/StationhouseUITests/AuditP1UITests.swift`.
- Verified: **195 tests passing** (`162` kit across 20 suites + `33` UI across 4 suites), 0 warnings, **95.98% line coverage** on `StationhouseKit` (`2,862/2,982` lines); `Stationhouse.xcodeproj` regenerated; iOS Simulator (`StationhouseUI`) `BUILD SUCCEEDED`; signed macOS Release bundle verified on both Macs (`LOCAL CODESIGN OK`, `MBA CODESIGN OK`).

## 2026-12-29 — Dual-homed self-host merging (`getifaddrs`) & Apple Mobile port `62078`
- Added `LocalHostAddresses` and `DeepLANProbe.readLocalInterfaceAddresses()` (`getifaddrs`, skipping loopback & link-local IPv4; macOS `AF_LINK` MAC extraction via `sockaddr_dl`).
- Attached `localHostAddresses` to `LiveProbeResult` in `LiveDataProvider.probe(...)`.
- Updated `StationhouseViewModel.refresh(...)` to include local interface IPs on the Tailscale `selfPeer` observation and mark matching local ARP entries with `isSelfHost: true` so dual-homed Ethernet + Private Wi-Fi interfaces collapse into `This device` (retaining the non-private canonical MAC ID).
- Added TCP port `62078` (`Apple Mobile (lockdownd)`) to `PortCatalog.defaultPorts` and `PortCatalog.serviceName(for:)` in `Sources/StationhouseKit/ScannedPort.swift`.
- Added TDD tests: `dualHomedLocalPrivateWiFiInterfaceMergesIntoSelfHost`, `portCatalogLabelsAndScannedPortCodableRoundTrip` assertions, and `localInterfaceAddressesExcludesLoopbackAndLinkLocal`.
- Verified: **197 tests passing** (`163` kit across 20 suites + `34` UI across 4 suites), 0 warnings, **95.98% line coverage** on `StationhouseKit` (`2,863/2,983` lines); iOS Simulator (`StationhouseUI`) `BUILD SUCCEEDED`; signed macOS Release bundle verified on both Macs (`LOCAL CODESIGN OK`, `MBA CODESIGN OK`).
