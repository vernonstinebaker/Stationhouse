# AGENTS.md — Stationhouse

Guidance for agents working in this repository. Read `PLAN.md` before changing
code; its **Session Recovery & Status Ledger** at the top is the authoritative
work state. This project inherits the shared Swift conventions in
`../AGENTS.md` (which takes precedence only where this file is silent).

## Purpose and boundaries

Stationhouse is a **standalone**, read-only-first SwiftUI dashboard for
macOS, iPadOS and iOS that shows every device across multiple sites: computers
and local-AI nodes, network equipment, storage, media hubs, smart-home
gateways and their sub-devices, and smart appliances. It is inspired by the
TailDeck/NodeHQ dashboard layout (grouped cards for Computers, Network, Home
and Media; Devices / Agents / Activity views; Tailscale traffic sparklines; a
metadata-only Local AI panel).

- **TelemetryDashboard stays untouched and lean.** Do not add features to
  `../TelemetryDashboard`, its menu-bar app, or its widgets as part of this
  project. Stationhouse may *read* the existing read-only `telemetry-agent`
  (macOS) and the Spark Rust agent through the frozen `GET /stat?v=2`
  contract, and reuse `TelemetryDashboardKit` parsing ideas, but it is a
  separate app and repository.
- **Read-only first.** Discovery, probing and polling use read-only requests
  only. Local AI probes read metadata (`/v1/models`, `/api/tags`, `/props`,
  health) and must never send a prompt or load/wake a model.
- **One read-only collector per site.** A per-site `stationhouse-collector`
  (planned) runs on one always-on host per site and serves a snapshot and
  rolling history. Do not add a new agent to every device; reuse existing
  telemetry agents.
- **Controls are a later, opt-in, authenticated seam.** Smart-device actions
  (for example lights on/off) are modelled by `ControlCapability`, disabled by
  default, and always require authentication. Do not implement control actions
  before the controls phase in `PLAN.md`, and never expose them without an
  explicit auth boundary.
- **Out of scope:** SSH/terminal, screen sharing, file transfer, clipboard sync.
- **Multi-site.** Sites (homes, apartments, remote VPS hosts) may be offline or
  dormant for long periods. Never delete a site or its last-known devices
  because it is unreachable.

## Layout (current and planned)

| Path | Responsibility |
|---|---|
| `Sources/StationhouseKit/` | Foundation-only domain models, classification, tree and reachability logic. No SwiftUI, AppKit/UIKit or Network framework, so `swift test` runs without a simulator. |
| `Tests/StationhouseKitTests/` | Swift Testing suites mirroring the source files. |
| `Fixtures/` (planned, Phase 1) | Synthetic golden JSON only. |
| `Sources/StationhouseCollector/` (planned) | Per-site read-only collector executable. |
| `Apps/` (planned, Phase 6) | SwiftUI app targets for macOS, iPadOS and iOS, plus the Xcode JSON project. |
| `PLAN.md` | Phase-by-phase TDD plan and status ledger. |

## Architecture rules

1. `StationhouseKit` imports Foundation only. Platform networking (Network
   framework, Bonjour), process launching and UI live in collector or app
   targets behind injectable protocols with fakes.
2. View models are `@MainActor @Observable final class` types, never
   `ObservableObject`. Swift 6 language mode and strict concurrency.
3. One primary type per file; the file name matches the type. Tests mirror the
   source path.
4. Domain models are `Codable` and `Sendable`. Missing metrics stay `nil` and
   render as `--`; never coerce a missing value to zero.
5. No force-unwraps except on static test fixtures. Never log device data,
   URLs, credentials or anything secret-like.
6. Device identity is stable across launches and rediscovery; never key a
   saved device or a manual category override on a DHCP IP address.
7. A manual category override is never overwritten by automatic discovery.

## Mac SwiftUI Settings UI pattern

Follow the LLMServerPlus settings pattern on macOS: a labeled **Add** button
under each list (Sites, Categories, Collectors), one dialog used for both
**Add** and **Edit**, and visible **pencil** and **trash** actions on each row.
Do not rely on swipe-only actions and do not use a bare toolbar `+`. See the
`llmchat-mac-settings-ui` skill.

## Signing (Local.xcconfig)

Never embed an Apple Developer Team ID in any tracked file. `Local.xcconfig`
in the repository root is a gitignored symlink to the shared machine-wide
`/Users/vds/Config/Local.xcconfig`; never open, print or commit its contents.
When the Xcode project is created (Phase 6), follow the fleet convention in
`../AGENTS.md`: a committed `Config/Signing.xcconfig` containing only
`#include? "Local.xcconfig"`, wire every build configuration to it, keep
`DEVELOPMENT_TEAM` out of `project.xcproj`, and pass
`DEVELOPMENT_TEAM=...` to `xcodebuild` for CLI builds when needed. Unsigned
gate builds use `CODE_SIGNING_ALLOWED=NO`.

## TDD workflow

For every behaviour or bug fix:

1. Write the named Swift Testing case (or fixture) first.
2. Run it and confirm it fails for the intended reason (Red).
3. Implement the smallest change that makes it pass (Green).
4. Re-run the focused test, then `swift build` and `swift test`.
5. Update the task checkbox, the Status Ledger and the progress log in
   `PLAN.md`.

Tests use fakes and synthetic fixtures only: generic site labels such as
"Primary Home", "Apartment A", "Apartment B" and "Remote VPS". Never commit
real secrets, credentials, Apple team IDs, private IP addresses, real tailnet
names, real hostnames or personal addresses.

## Files and scratch

- Put temporary files, scratch output and clones in `/tmp` and delete them
  when finished. Never create `~/work`.
- Do not leave backup files (`*.bak`, `*.orig`, copies) behind.
- Do not commit, push, reset, clean or delete files unless asked. Treat
  unfamiliar files as the owner's work.

## Session recovery protocol

1. Read this file, then the **Session Recovery & Status Ledger** at the top of
   `PLAN.md`.
2. Run `git status -sb` and `git log -5 --oneline`; compare with the ledger's
   last verified commit. Uncommitted changes belong to the interrupted step:
   inspect them, finish or repair that step, and do not discard them blindly.
3. Run `swift test` to establish the baseline.
4. Work on one phase/step at a time, in order, using the TDD loop.
5. Before ending, handing off, or when a session may be interrupted, update
   the Status Ledger (current phase, next step, last verified commit, last
   verification, blockers), the step checkboxes and the append-only progress
   log, then commit if asked.

## Gates

```sh
swift build
swift test
# From Phase 6, unsigned app builds:
# xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseMac -sdk macosx -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
# xcodebuild -project Stationhouse.xcodeproj -scheme StationhouseiOS -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Definition of done

A step is done when its tests were written first and pass, `swift test` is
green, `PLAN.md` matches reality, no secret or private network detail is in
tracked files, and any unverified UI claim is named as unverified.
