# Stationhouse

Stationhouse is a standalone, read-only-first SwiftUI dashboard for macOS,
iPadOS and iOS that shows the devices across all of your sites: computers and
local-AI nodes, network equipment, storage, media hubs, smart-home gateways
with their connected sub-devices, and smart appliances that sleep or drop
offline.

It takes its layout cues from the TailDeck/NodeHQ dashboard: grouped device
cards for **Computers**, **Network**, **Home** and **Media** (plus your own
categories), **Devices / Agents / Activity** views, Tailscale traffic
sparklines, and a metadata-only Local AI panel.

## Relationship to TelemetryDashboard

TelemetryDashboard stays the small, lightweight telemetry viewer it is.
Stationhouse is a separate app that *reads* the existing read-only
`telemetry-agent` (macOS) and the Spark Rust agent via `GET /stat?v=2`, and
adds broader discovery, device identification, categories, multi-site support
and history. Terminal, screen sharing and file transfer are out of scope.

## Architecture

- **StationhouseKit** — Foundation-only domain models: `Site` (multi-site,
  including dormant/offline homes), `DeviceCategory` (built-in and custom),
  `DeviceClassifier` (automatic rules plus persistent manual overrides),
  `DeviceNode` and `DeviceTree` (parent/child drill-down, offline tracking),
  and `ControlCapability` (read-only by default).
- **stationhouse-collector** (planned) — one read-only collector per site for
  agentless LAN discovery and probing, Tailscale status and traffic, and Local
  AI metadata.
- **Stationhouse app** (planned) — native SwiftUI for Mac, iPad and iPhone.

See [PLAN.md](PLAN.md) for the phase-by-phase TDD plan and current status, and
[AGENTS.md](AGENTS.md) for contributor rules.

## Build and test

```sh
swift build
swift test
```

## Signing

`Local.xcconfig` is a gitignored symlink to the shared local signing file.
No team ID is stored in this repository.

## License

MIT. See [LICENSE](LICENSE).
