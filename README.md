# Stationhouse

Stationhouse is a standalone, read-only-first native SwiftUI dashboard for **macOS, iPadOS, and iOS** that answers *"what is on my networks, is it up, and what is it doing?"* across multiple sites — computers and local-AI nodes, network equipment, storage, media hubs, smart-home gateways with sub-device drill-down, and smart appliances that sleep or drop offline.

<p align="center">
  <img src="docs/assets/AppIcon-1024.png" width="128" alt="Stationhouse App Icon">
</p>

## Screenshots (Synthetic Golden Fixtures)

| Devices (Dark) | Devices (Light) |
|---|---|
| ![Devices Dark](docs/screenshots/devices-dark.png) | ![Devices Light](docs/screenshots/devices-light.png) |

| Agents & Mesh Traffic | Local AI (Metadata Only) |
|---|---|
| ![Agents & Mesh](docs/screenshots/agents-dark.png) | ![Local AI](docs/screenshots/local-ai-dark.png) |

| Dormant Site Resilience | Gateway Drill-Down |
|---|---|
| ![Dormant Site](docs/screenshots/devices-dormant-dark.png) | ![Gateway Drill-Down](docs/screenshots/gateway-drilldown-dark.png) |

| Settings — Sites | Settings — Controls (Dry-Run Seam) |
|---|---|
| ![Settings Sites](docs/screenshots/settings-sites-dark.png) | ![Settings Controls](docs/screenshots/settings-controls-dark.png) |

## What's Included

- **`StationhouseKit`** (Foundation-only, Swift 6 strict concurrency)
  - Persistent versioned JSON store (`StationhouseStore`, `DiskStoreFile`, `InMemoryStoreFile`) with ISO-8601 dates and forward-compatible decoding.
  - Data-driven, priority-ordered `ClassificationRule` engine with custom categories, category reordering, and persistent manual overrides that survive rediscovery.
  - Frozen `GET /stat?v=2` parser (`StatV2Parser`) compatible with existing telemetry agents — missing values (`-`) remain `nil` and render as `--`.
  - Metadata-only `LocalAIProbe` for llama.cpp, Ollama, vLLM, and OpenAI-compatible MLX servers (strictly `GET` metadata paths; never loads or wakes a model).
  - `TailscaleStatus` parser, `TrafficSampler` (safe against counter resets), and fixed-capacity 90-minute `RingBuffer`.
  - `LANProber`, `ReachabilityTracker`, `ApplianceSleepStateMachine`, `GatewayAdapter`, and read-only `GET`-only `CollectorAPI`.
  - `SiteRegistry`, `SiteProbeBackoff`, and `MultiSiteAggregator` (namespaced IDs, dormant site preservation and auto-resume).
  - `ActivityLog` (bounded state-change feed), `SparklineDownsampler`, `WidgetSnapshotDTO`, and isolated `AuthenticatedControlExecutor` (disabled by default, dry-run audited).
- **`stationhouse-collector`** — minimal read-only loopback HTTP collector serving `/health`, `/snapshot`, and `/history` (example launchd plist in `packaging/`).
- **`StationhouseUI` & `StationhouseApp`** — adaptive macOS/iPadOS sidebar shell and iOS `TabView`, Light & Dark glass card design system (`DESIGN.md`), Settings following the `llmchat-mac-settings-ui` pattern (labeled Add buttons, shared Add/Edit dialogs, visible pencil/trash row actions), and `--snapshot-dir` headless screenshot harness.

## How to Build & Test

```sh
swift build
swift test

# Build a complete, signed macOS Stationhouse.app bundle (embedded frameworks + AppIcon.icns)
./scripts/build_app_bundle.sh build
open build/Stationhouse.app

# Launch with synthetic golden fixtures instead of live probes
open build/Stationhouse.app --args --demo

# Run the read-only collector on loopback (default 127.0.0.1:7840)
swift run stationhouse-collector

# Capture synthetic-fixture screenshots
swift run StationhouseApp --snapshot-dir /tmp/stationhouse-shots

# Xcode 27 JSON project gates
xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseApp -configuration Release -sdk macosx -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseUI -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Live Data Sources (No New Node-Agent)

Stationhouse launches in **Live · Read-Only** mode by default and does **not** install or require a new agent on your nodes:
- **Tailscale CLI (`tailscale status --json`):** real peer names, OS, Direct/Relay/Offline path, exit-node flags, and rolling 90-minute Rx/Tx traffic sparklines (with per-peer mini-sparklines).
- **Kernel ARP + full IEEE OUI database (`oui.csv`, 37,971 entries):** identifies wired/Wi-Fi LAN vendors (`Xiaomi / Imilab`, `OrangePi (Xunlong)`, `Lierda IoT`, `TP-Link`, `Synology`, etc.) without misclassifying unknown hosts as switches.
- **Bonjour/mDNS & read-only MiIO hello broadcast:** browses `_airplay._tcp`, `_raop._tcp`, `_hap._tcp`, `_matter._tcp`, `_miio._udp`, `_googlecast._tcp`, `_smb._tcp`, `_ipp._tcp`, `_sparkesp32._tcp`, and sends only the unauthenticated 32-byte UDP 54321 MiIO hello packet (never commands or token requests).
- **Local AI metadata endpoints (`GET` only):** probes `http://127.0.0.1:5801/v1/models` (LLMServerPlus/MLX), `11434/api/tags` + `/api/ps` (Ollama), and `8080/health` + `/props` (llama.cpp). Never sends prompts or loads/wakes a model.
- **Existing telemetry agents (`GET /stat?v=2`):** optional configured endpoints (does not modify `TelemetryDashboard`).
- **Persistence:** saves sites, categories, and manual overrides to `~/Library/Application Support/Stationhouse/store.json`.
- Pass `--demo` to view synthetic golden fixtures instead.

## Honest Strengths & Current Limitations

**Strengths:**
- Fast, deterministic, Foundation-only core with **180 Swift Testing test functions** across `StationhouseKitTests` (151) and `StationhouseUITests` (29), including parameterized cases (**95.97% line coverage** on `StationhouseKit` via `llvm-cov`).
- Cross-protocol deduplication (`DeviceDeduplicator`) merges devices seen across wired/Wi-Fi ARP, Bonjour/mDNS, Tailscale (`TailscaleIPs` + DNS), and Local AI without duplicating cards.
- 31 specific hardware artwork profiles (`DeviceArtworkMatcher` + `DeviceArtworkView`).
- Red-team hardened ([REDTEAM.md](REDTEAM.md)): bounded socket timeouts, strict ARP buffer bounds, bounded audit logs, and concurrent refresh guards.
- Strict read-only defaults verified by unit tests and mutation checks.
- Clean separation from `TelemetryDashboard` (zero modifications made to it).
- All public fixtures, screenshots, and docs use 100% synthetic data.

**Limitations / Requires Human Verification (`NEEDS_HUMAN.md`):**
- Live smart-device pairing and hardware actuation are intentionally not enabled; Phase 8 implements the opt-in authenticated dry-run seam only.
- `stationhouse-collector` runs a live read-only `tailscale status --json` poll loop and rolling traffic history on loopback (`127.0.0.1:7840`), while headless mDNS/ARP/MiIO LAN polling inside the collector daemon remains to be wired (the macOS app directly performs those probes today). Enumerating Bluetooth child sub-devices behind a Xiaomi/Mi hub requires encrypted MiIO token pairing or Home Assistant integration.
- On-device/signed deployment to physical iOS/iPadOS devices requires your signing credentials.
- If no Gitea push-mirror token was available unattended, creating the GitHub push mirror requires one-time setup in Gitea settings.

## Signing

No Apple Developer Team ID is committed in this repository. `Config/Signing.xcconfig` contains `#include? "Local.xcconfig"`, and `Config/Local.xcconfig` is a gitignored symlink to the shared local signing file. See `Config/Local.xcconfig.example`.

## Docs

- [PLAN.md](PLAN.md) — Phase-by-phase TDD plan and status ledger
- [DESIGN.md](DESIGN.md) — Visual design system and refinements
- [DECISIONS.md](DECISIONS.md) — Architecture decisions
- [ISSUES.md](ISSUES.md) — 5-round QA & polish log
- [PROGRESS.md](PROGRESS.md) — Chronological build log
- [NEEDS_HUMAN.md](NEEDS_HUMAN.md) — Live hardware, pairing, and optional setup items

## License

MIT. See [LICENSE](LICENSE).
