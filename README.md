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

# Run the read-only collector on loopback (default 127.0.0.1:7840)
swift run stationhouse-collector

# Run the app and capture synthetic-fixture screenshots
swift run StationhouseApp --snapshot-dir /tmp/stationhouse-shots

# Xcode 27 JSON project gates
xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseApp -configuration Release -sdk macosx -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseUI -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Honest Strengths & Current Limitations

**Strengths:**
- Fast, deterministic, Foundation-only core with **86 Swift Testing cases across 13 suites** and zero compiler warnings.
- Strict read-only defaults verified by unit tests and mutation checks.
- Clean separation from `TelemetryDashboard` (zero modifications made to it).
- All public fixtures, screenshots, and docs use 100% synthetic data.

**Limitations / Requires Human Verification (`NEEDS_HUMAN.md`):**
- Live smart-device pairing and hardware actuation are intentionally not enabled; Phase 8 implements the opt-in authenticated dry-run seam only.
- Live LAN mDNS/Bonjour discovery, live `tailscale status --json` execution, and on-device/signed deployment require the owner's local network, hardware, and signing credentials.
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
