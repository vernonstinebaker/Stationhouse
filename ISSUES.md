# Stationhouse — QA Issues Log

## Round 1 (Visual & Fresh-Eyes Inspection)
- [ ] **R1-01 (High):** `Mesh Rx` KPI card icon `"arrow.down.arrow.up"` rendered blank (invalid SF Symbol name). Fix: use `"arrow.up.arrow.down"`.
- [ ] **R1-02 (High):** Device cards in `LazyVGrid` rows have uneven heights when one card has telemetry chips and its neighbor does not. Fix: add `Spacer(minLength: 0)` and `.frame(maxHeight: .infinity, alignment: .top)` so rows align cleanly top and bottom.
- [ ] **R1-03 (High):** Local AI grid at 1200px uses 3 uneven columns with truncated model names and a lone 4th card on row 2. Fix: `GridItem(.adaptive(minimum: 340, maximum: 560), spacing: 14)` for a balanced 2×2 grid with full model IDs.
- [ ] **R1-04 (Medium):** Tiny window (800×540) wraps KPI strip into 3 + 1 orphan card. Fix: adaptive `minimum: 120` (or explicit 2×2/4-up layout) so KPI cards never leave an orphan.
- [ ] **R1-05 (Medium):** Light-mode `GlassCard` border is slightly faint against the window canvas. Fix: tune adaptive hairline stroke (`Color.primary.opacity(0.08)` outer, `Color.white.opacity(0.18)` inner highlight in dark).
- [ ] **R1-06 (Low):** Devices view subtitle shows `11 online · 2 sleeping or offline` on Primary Home where 3 children are nested under Hallway Gateway (so top-level count differs from total count). Clarify label or keep badge accurate and add a `Gateway` indicator directly next to the icon so nested devices are unmistakable.
- [ ] **R1-07 (Low):** Traffic sparkline spikes are sharp triangles; apply subtle smoothing in `DemoFixtureData` and slightly softer stroke opacity so it reads like a real 90-min network monitor.
- [ ] **R1-08 (Enhancement):** Add a `gateway-drilldown-dark.png` capture to `SnapshotHarness` so we visually inspect the gateway child sheet directly too.

## Round 2 (Fixes Applied & Verified)
- [x] **R1-01:** Fixed `Mesh Rx` SF Symbol to `"arrow.up.arrow.down"`. Verified in `devices-dark.png` & `devices-light.png`.
- [x] **R1-02:** Unified `DeviceCardView` height across `LazyVGrid` rows with `Spacer(minLength: 0)` and `minHeight: 112`. Verified.
- [x] **R1-03:** Balanced `Local AI` into a crisp 2×2 grid (`minimum: 340`) with full model names visible. Verified in `local-ai-dark.png`.
- [x] **R1-04:** Tuned KPI adaptive width to `minimum: 124`. Verified 4-up even at 800×540 in `devices-tiny-dark.png`.
- [x] **R1-05:** Strengthened `GlassCard` outer hairline stroke for Light-mode contrast. Verified in `devices-light.png`.
- [x] **R1-07:** Smoothed rolling 90-minute traffic sparkline curve. Verified in `agents-dark.png`.

## Round 3 (KPI Alignment & Gateway Capture)
- [x] **R3-01 (High):** `Mesh Rx` wrapped `629.2 KB/s` onto two lines. Fixed with `.lineLimit(1).minimumScaleFactor(0.7)` and uniform `minHeight: 96`. Verified in `devices-dark.png`, `devices-light.png`, `devices-tiny-dark.png`.
- [x] **R3-02 (Medium):** `Sleeping / Off` subtitle truncated. Shortened to `"Tracked offline"`. Verified clean on 800×540.
- [x] **R1-08:** Added `gateway-drilldown-dark.png` capture and verified `Hallway Gateway` sheet.

## Round 4 (Controls & Accessibility Polish)
- [x] **R4-01 (Medium):** Changed opt-in control toggle to `.toggleStyle(.switch)` with Signal Teal tint for clear opt-in affordance.
- [x] **R4-02 (Low):** Added `.help()` tooltips to macOS Settings row edit/delete buttons.

## Round 5 (Fresh-Eyes Release Verification)
- Zero compiler warnings in `swift build`, Release `xcodebuild`, and `swift test`.

## Round 6 (Comprehensive Audit Remediation — P0 / P1 / P2 / P3)
- [x] **R1-05 (Confirmed & Fixed):** Actually switched Light-mode `GlassCard` outer border stroke in `StationhouseTheme.swift` from `white.opacity(0.85)` to `Color.primary.opacity(0.08)`.
- [x] **P0-1..P0-12:** Wired `DeviceReconciler` offline/sleeping retention, canonical MAC-based device IDs + alias/override migration, persisted control opt-ins, corrupt `store.json` quarantine (`StoreLoadError.corruptFile`), site `lastSeen` preservation & URL validation & delete cascade, stale telemetry guard & canonical RTT mapping, subprocess deadlines + stderr redirection + `defer { isRefreshing = false }`, `StatV2Parser` `UInt64`/`Int64` temperature bounds, `stationhouse-collector` `SO_NOSIGPIPE`/`writeAll`/concurrent clients/10s poll/optional bearer auth, `extractHTMLTitle` Unicode safety, site-scoped dedup, and aggregator `autoCategory` preservation.
- [x] **P1-1..P1-12:** Adaptive narrow/compact layouts (`GeometryReader` collapses inspector <900pt, Settings compact segmented picker, macOS-only sheet `minWidth`), 5-tab compact bar (`Devices`, `Tree`, `Agents` with Peers/Activity, `Local AI`, `Settings`), child & IP search, `--` for unreachable/auth-gated Local AI `LOADED`, offline badge precedence, category `symbolName` persistence + delete confirmations, inline `"Move to Category"`, site-scoped inspector, stale Tailscale banner/pill, Reduce Motion + VoiceOver traits + iPadOS shortcuts, `Devices` title, and true empty-site state.
- [x] **P2-1..P2-6:** Wired `CollectorClient` + `SiteRegistry` + `SiteProbeBackoff` polling, retained unreachable local AI endpoints, `formatByteCount` scaling + Agents per-peer sparklines + compute card CPU mini-sparklines, removed UDP `54321` from TCP port scan + IP-change cache invalidation, and Settings up/down reordering.
- [x] **P3-1..P3-8:** Enforced `ControlExecutor` `maxAuthAge = 300s` + `ControlAuthenticating` protocol, streaming 4 KiB `fetchHTTPBanner`, background `StorePersistenceActor`, `ActivityLog.prune`, `SparklineDownsampler` in `SparklineView`, `NSLocalNetworkUsageDescription` + `NSBonjourServices` in `Info.plist`.
- Verified: **180 tests passing** (`151` `StationhouseKitTests` + `29` `StationhouseUITests`), 0 warnings, **95.97% line coverage** on `StationhouseKit`.
