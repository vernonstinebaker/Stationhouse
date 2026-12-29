# Stationhouse — Active TDD Plan

This file is the single source of truth for implementation. Read `AGENTS.md`
first. Do not start work from chat history, and do not treat an unchecked task
as done.

## 1. Session Recovery & Status Ledger — read this first

| Field | Value |
|---|---|
| Status | `done` |
| Current phase | Phases 0–8 & 5-Round QA Polish: **Complete** |
| Next step | Ready for live-hardware items listed in `NEEDS_HUMAN.md` |
| Last verified commit | See `git log -1` |
| Build/Test gate | `swift build && swift test`; `xcodebuild` macOS Release & iOS Simulator gates |
| Last verification | 2026-12-29: Adaptive two-cadence power- & visibility-aware polling (`PollingPolicy`, `PowerStateReader`, cached LAN discovery, `scenePhase` pause) — 195 tests passing (95.98% `StationhouseKit` line coverage), 0 warnings; iOS Simulator & dual-Mac Release builds verified |
| Files currently dirty | None expected after final commit |
| Blockers | None (live hardware/pairing deferred to `NEEDS_HUMAN.md`) |

**Status values:** `not_started` · `in_progress` · `blocked` · `phase_complete` · `done`.

### Active decisions

- Stationhouse is a **standalone** SwiftUI app (macOS, iPadOS, iOS). TelemetryDashboard and its menu-bar app stay lean and are not modified.
- Existing read-only agents are reused: macOS `telemetry-agent` and the Spark Rust agent via the frozen `GET /stat?v=2` contract.
- One read-only **per-site collector** (`stationhouse-collector`) does agentless discovery/probing; no new agent on every device.
- Read-only first. Smart-device controls come last (Phase 8), opt-in and behind an explicit authenticated seam.
- Out of scope: SSH/terminal, screen sharing, file transfer, clipboard sync.
- Categories: built-in Computers, Network, Home, Media; users can add categories and manually re-categorize; manual overrides survive rediscovery.
- Multiple sites: homes/apartments may be dormant or offline for long periods and must remain visible with last-known data.
- Swift 6 language mode, Swift Testing, Foundation-only `StationhouseKit`. Xcode project uses the JSON `project.xcproj` format when created in Phase 6.
- Swift is the default for the collector too (fleet convention); Rust/Zig only by explicit owner decision.

### Agent handoff / recovery protocol

If a previous session crashed or was lost mid-phase:

1. Read `AGENTS.md`, then this ledger.
2. Run `git status -sb` and `git log -5 --oneline`. Compare HEAD with **Last verified commit**.
3. If the tree is dirty, the changes belong to the interrupted step. Inspect the diff, identify the step from the unchecked boxes of the current phase, and finish or repair it. Do not discard changes without understanding them.
4. Run `swift test` to establish the baseline. If it fails, fix the interrupted step before starting anything new.
5. Continue with **Next step**, one step at a time, following the TDD loop in section 6.
6. Before stopping or handing off: tick completed steps, update every ledger field (status, current phase, next step, last verified commit, last verification, dirty files, blockers), append a dated progress-log entry, and commit if the owner asked for commits.

## 2. Product vision and scope

A native dashboard that answers "what is on my networks, is it up, and what is
it doing?" across every site, in the style of the TailDeck dashboard:

- Grouped, glass-style device cards under **Computers**, **Network**, **Home**, **Media**, plus user-defined categories.
- **Devices / Agents / Activity** views.
- Tailscale peer status with Direct vs. relay path, latency, and live Tx/Rx traffic sparklines (sampled about every 10 s, rolling ~90 min).
- A **Local AI** panel showing loaded models and metadata for LLMServerPlus/MLX, vLLM, llama.cpp and Ollama, read from metadata endpoints only (never loading or waking a model).
- Drill-down from a gateway (for example a Xiaomi Bluetooth controller) to its connected sub-devices.
- Devices that sleep or go offline (refrigerator, microwave oven, air fryer) stay visible with a sleeping/offline badge and last-seen time.
- A site switcher for multiple homes/apartments and remote VPS hosts, including sites that are dormant until visited.
- Settings to manage sites, categories and manual re-categorization.

Out of scope: SSH/terminal, screen sharing/control, file transfer, clipboard.

## 3. Environment and device coverage

| Group | Examples to cover | Primary source |
|---|---|---|
| Computers and AI nodes | Mac mini, MacBook Air, DGX Spark (vLLM / llama.cpp), iPhone/iPad, remote VPS hosts | `telemetry-agent` / Spark Rust `/stat?v=2`, Tailscale status, Local AI metadata |
| Infrastructure and storage | OrangePi (RISC-V), Radxa, TerraMaster NAS, hubs, routers | Existing Linux agents where installed, collector probes (mDNS, ICMP/TCP, HTTP), router/NAS adapters |
| Media hubs | Apple TV, HomePod, Alexa | mDNS/Bonjour (`_airplay._tcp`, `_raop._tcp`), reachability |
| Smart home and gateways | Xiaomi Bluetooth controller/gateway and its connected sub-devices; lights, sensors | Gateway adapter, Home Assistant adapter (optional), parent/child tree |
| Smart appliances | Refrigerator, microwave oven, air fryer (sleep/go offline) | Gateway/cloud/LAN adapter; last-seen state machine; `isTrackWhenOffline` |
| Sites | Primary home; secondary apartments that may be unpowered until visited (for example apartments in other cities); remote VPS hosts | Per-site collectors, direct Tailscale nodes |

## 4. Architecture and anti-sprawl strategy

```
Apple clients (Stationhouse app: macOS / iPadOS / iOS)
        |  read-only snapshots + history
        v
Per-site collector (stationhouse-collector, one always-on host per site)
   |-- existing telemetry agents: GET /stat?v=2 (macOS telemetry-agent, Spark Rust agent)
   |-- optional read-only agent endpoints: GET /ai (metadata only), GET /tailscale
   |-- tailscale status --json (peers, Direct/relay, RxBytes/TxBytes every ~10 s)
   |-- agentless LAN discovery: mDNS/Bonjour, ARP/neighbour table, ICMP/TCP, HTTP
   |-- adapters: router, NAS, media hubs, Xiaomi gateway (+ children), Home Assistant
        ^
        |  (later, Phase 8) opt-in authenticated control seam, isolated from read paths
```

- **Reuse, don't multiply agents.** Computers keep their existing telemetry agents. Linux/RISC-V hosts without an agent can be probed agentlessly or served by the existing Rust agent compiled for that target.
- **Collector placement.** Primary home: the always-on Mac mini. Secondary homes: optional small always-on host (OrangePi/Radxa) or the app probing directly when present on that LAN. Remote VPS hosts: direct `/stat?v=2` or Tailscale status, no collector required.
- **Security.** Collectors bind to loopback/Tailscale interfaces only, serve read-only endpoints, and never log secrets. Controls, if ever enabled, require authentication and an audit log.
- **Kit boundary.** All parsing, classification, persistence and state machines live in Foundation-only `StationhouseKit` so `swift test` needs no simulator or network.

## 5. Phase-by-phase TDD roadmap

Each phase lists Objective, TDD tests to write first (Red), Implementation deliverables (Green), Verification commands, Exit criteria, and Deployment / incremental value.

### Phase 0 — Foundation & Domain Kit — Complete

- [x] **0.1 Repository skeleton.** `AGENTS.md`, `README.md`, `LICENSE`, `.gitignore`, `Package.swift`, gitignored `Local.xcconfig` symlink.
- [x] **0.2 Domain models.** `Site`/`SiteKind`/`SiteConnectivity`/`SiteReachability`, `DeviceCategory` with built-ins, `CategoryAssignment`/`ClassificationHints`/`DeviceKind`, `DeviceClassifier`, `DeviceNode`/`DeviceReachability`/`DeviceCapability`, `DeviceTree`, `ControlCapability`.
- [x] **0.3 Unit tests.** Multi-site dormant/offline handling and resume; automatic classification, custom categories, manual override preservation and persistence; gateway parent/child drill-down; offline-tracked sleeping appliances; read-only default control guards.
- [x] **0.4 Plan.** This phase-by-phase TDD plan.

Verification: `swift build && swift test` green (25 tests).

### Phase 1 — Persistence, Category Rules & Fixture Golden Tests

**Objective.** Persist sites, devices, categories and overrides locally, and make classification rules data-driven and golden-tested.

**TDD tests to write first (Red).**
- [x] 1.1 `store_round_trips_sites_devices_classifier` — encode/decode a `StationhouseStore` snapshot with ISO-8601 dates.
- [x] 1.2 `store_writes_atomically_and_loads_missing_file_as_empty`.
- [x] 1.3 `store_tolerates_unknown_future_fields_without_data_loss`.
- [x] 1.4 `rules_load_from_golden_fixture` — `Fixtures/classification_rules_golden.json`.
- [x] 1.5 `rules_priority_order_is_deterministic`.
- [x] 1.6 `manual_override_survives_store_reload_and_rediscovery`.
- [x] 1.7 `category_crud_persists_custom_categories_and_order`.
- [x] 1.8 `snapshot_golden_fixture_matches_encoded_output` — `Fixtures/store_snapshot_golden.json`.

**Implementation deliverables (Green).** `StationhouseStore` (versioned Codable document), `StoreFile` atomic JSON read/write behind a protocol with an in-memory fake, `ClassificationRule` list replacing hardcoded tables in `DeviceClassifier` (keep behaviour), category ordering/rename persistence, synthetic fixtures in `Fixtures/`.

**Verification.** `swift build && swift test`.

**Exit criteria.** All new tests green; golden fixtures synthetic only; ledger updated.

**Deployment / incremental value.** Stable on-disk model that later phases and the app share; no user-visible app yet.

### Phase 2 — Existing Telemetry & Local AI Adapter Layer

**Objective.** Read existing telemetry agents and local AI servers without changing them.

**TDD tests to write first (Red).**
- [x] 2.1 `stat_v2_parser_matches_telemetrydashboard_golden` — reuse the frozen stat v2 golden lines as synthetic fixtures.
- [x] 2.2 `stat_v2_missing_metric_dash_stays_nil`.
- [x] 2.3 `stat_v2_stale_after_threshold`.
- [x] 2.4 `ai_probe_llamacpp_reads_props_and_health_metadata`.
- [x] 2.5 `ai_probe_ollama_reads_tags_and_ps`.
- [x] 2.6 `ai_probe_vllm_handles_plain_text_health_and_v1_models`.
- [x] 2.7 `ai_probe_openai_compatible_mlx_uses_v1_models`.
- [x] 2.8 `ai_probe_never_sends_generation_requests` — fake transport records methods/paths; only GET metadata paths allowed.
- [x] 2.9 `ai_probe_unreachable_backend_reports_unknown_not_crash`.
- [x] 2.10 `multiple_backends_reported_side_by_side`.

**Implementation deliverables (Green).** `StatV2Parser`/`StatV2Snapshot` compatible with `TelemetryDashboardKit` (decide: copy the small parser or depend on the TelemetryDashboard package; record the choice in the ledger), `HTTPFetching` protocol + fake, `LocalAIProbe` with backend detection (llama.cpp, Ollama, vLLM, OpenAI-compatible MLX/LLMServerPlus), `LocalAIStatus` model, multi-backend aggregation.

**Verification.** `swift build && swift test`; optional manual read-only probe against a local server only if the owner asks.

**Exit criteria.** Parsers and probes green on fixtures; no request can load a model.

**Deployment / incremental value.** Stationhouse can describe computers and AI nodes from data already served today.

### Phase 3 — Tailscale Mesh & Traffic Sparkline Collector

**Objective.** Turn `tailscale status --json` samples into peer status and traffic sparklines.

**TDD tests to write first (Red).**
- [x] 3.1 `tailscale_status_parses_golden_fixture` — synthetic `Fixtures/tailscale_status_golden.json` with fake names.
- [x] 3.2 `peer_path_direct_vs_relay_vs_offline`.
- [x] 3.3 `exit_node_flag_detected`.
- [x] 3.4 `traffic_delta_between_samples_computes_rate`.
- [x] 3.5 `traffic_counter_reset_does_not_produce_negative_rate`.
- [x] 3.6 `ring_buffer_keeps_rolling_90_minutes_at_10s`.
- [x] 3.7 `missing_tailscale_binary_reports_unavailable`.

**Implementation deliverables (Green).** `TailscaleStatus` decoder, `TailscaleStatusProviding` protocol (process-backed implementation isolated outside the Kit or behind the protocol), `TrafficSampler`, fixed-capacity `RingBuffer`, peer-to-`DeviceNode` mapping.

**Verification.** `swift build && swift test`.

**Exit criteria.** Parsing and sampling green on fixtures; no live tailnet data committed.

**Deployment / incremental value.** Tailscale traffic sidebar data model ready for the UI.

### Phase 4 — Per-Site LAN Prober & Gateway Drill-Down

**Objective.** Agentless discovery and probing for one site, including gateways and sleeping appliances.

**TDD tests to write first (Red).**
- [x] 4.1 `mdns_records_map_to_device_hints` (fake browser).
- [x] 4.2 `probe_results_merge_by_stable_identity_not_ip`.
- [x] 4.3 `reachability_timeout_marks_offline_after_n_failures`.
- [x] 4.4 `appliance_sleep_state_machine_online_sleeping_offline_with_last_seen`.
- [x] 4.5 `tracked_offline_appliance_remains_in_snapshot`.
- [x] 4.6 `gateway_adapter_builds_parent_child_tree` — synthetic Xiaomi-style gateway fixture.
- [x] 4.7 `nas_router_media_adapters_classify_into_expected_categories`.
- [x] 4.8 `snapshot_api_is_read_only_get_only`.
- [x] 4.9 `prober_never_sends_write_methods`.

**Implementation deliverables (Green).** `stationhouse-collector` executable target, discovery/probe protocols with fakes, adapters (mDNS, ping/TCP, router, NAS, media, Bluetooth gateway, optional Home Assistant), appliance reachability state machine, snapshot + rolling history JSON API (read-only), launchd example in `packaging/` (not auto-installed).

**Verification.** `swift build && swift test`; collector starts on a loopback test port in tests.

**Exit criteria.** Collector produces a site snapshot from fakes; read-only guarantees tested.

**Deployment / incremental value.** First runnable service: one site's devices, categories and drill-down available over HTTP on the LAN/tailnet.

### Phase 5 — Multi-Site Aggregation & Offline-Site Resilience

**Objective.** Combine several site collectors plus direct VPS/Tailscale nodes, and present dormant/offline sites gracefully.

**TDD tests to write first (Red).**
- [x] 5.1 `aggregate_merges_sites_without_id_collisions`.
- [x] 5.2 `unreachable_site_keeps_last_known_snapshot_and_marks_offline`.
- [x] 5.3 `dormant_site_stays_dormant_until_successful_contact`.
- [x] 5.4 `dormant_site_resumes_automatically_when_online`.
- [x] 5.5 `site_probe_backoff_limits_traffic_to_offline_sites`.
- [x] 5.6 `direct_vps_node_without_collector_appears_under_remote_site`.
- [x] 5.7 `manual_overrides_apply_across_sites`.

**Implementation deliverables (Green).** `SiteRegistry`, `MultiSiteAggregator`, last-known snapshot cache per site, backoff policy, clock injection for tests.

**Verification.** `swift build && swift test`.

**Exit criteria.** Multi-site behaviour green, including dormant secondary homes.

**Deployment / incremental value.** One coherent view of all homes and remote hosts.

### Phase 6 — Native SwiftUI App Shell (macOS, iPadOS, iOS)

**Objective.** The standalone app UI following the TailDeck layout.

**TDD tests to write first (Red).**
- [x] 6.1 `dashboard_view_model_groups_devices_by_effective_category`.
- [x] 6.2 `category_tabs_include_custom_categories_in_sort_order`.
- [x] 6.3 `site_switcher_lists_dormant_sites_with_badge`.
- [x] 6.4 `device_card_shows_last_seen_for_tracked_offline_device`.
- [x] 6.5 `gateway_detail_lists_children`.
- [x] 6.6 `settings_add_edit_site_uses_same_dialog_model`.
- [x] 6.7 `settings_recategorize_sets_manual_override`.
- [x] 6.8 `local_ai_panel_formats_missing_values_as_dash`.

**Implementation deliverables (Green).** `Stationhouse.xcodeproj` in JSON `project.xcproj` format (via `swiftpm2xcproj`), Mac/iOS app targets, fleet `Config/Signing.xcconfig` optional include and gitignored `Config/Local.xcconfig` symlink, date-based `Inject Git Version` phase, `StationhouseUI` shared views: categorized glass cards, Devices / Agents / Activity views, site switcher, Tailscale traffic sidebar, Local AI panel, gateway drill-down detail, Settings for Sites, Categories and re-categorization using the labeled Add button under each list, shared Add/Edit dialog, and pencil/trash row actions.

**Verification.** `swift build && swift test`; unsigned `xcodebuild` gates for macOS and iOS Simulator with `CODE_SIGNING_ALLOWED=NO`. UI checks on simulator/device only with the `device-interaction` procedure; name anything unverified.

**Exit criteria.** Apps build unsigned; view-model tests green; settings follow the required pattern.

**Deployment / incremental value.** First installable app showing real or fixture data; deploy to devices only when the owner asks.

### Phase 7 — Activity Feed, History & Polish

**Objective.** History and activity, adaptive layouts, optional widgets.

**TDD tests to write first (Red).**
- [x] 7.1 `activity_log_records_state_changes_only`.
- [x] 7.2 `activity_log_is_bounded`.
- [x] 7.3 `sparkline_downsamples_rolling_90_minutes`.
- [x] 7.4 `offline_and_sleeping_badges_derive_from_reachability`.
- [x] 7.5 `widget_snapshot_round_trips_through_app_group_dto` (if widgets are chosen).

**Implementation deliverables (Green).** `ActivityEvent` log, history store, sparklines, badges, iPhone/iPad adaptive layouts, optional WidgetKit extension (widgets read snapshots only).

**Verification.** `swift build && swift test` plus unsigned `xcodebuild` gates.

**Exit criteria.** Tests green; polish items verified or marked unverified.

**Deployment / incremental value.** Useful day-to-day monitoring with history.

### Phase 8 — Opt-In Authenticated Smart-Device Controls

**Objective.** Optional controls (for example lights on/off) without weakening the read-only default.

**TDD tests to write first (Red).**
- [x] 8.1 `controls_disabled_by_default_for_all_devices`.
- [x] 8.2 `control_request_rejected_without_authentication`.
- [x] 8.3 `control_request_rejected_for_device_without_capability`.
- [x] 8.4 `control_request_rejected_for_unsupported_action`.
- [x] 8.5 `every_control_attempt_is_audited`.
- [x] 8.6 `dry_run_executor_records_without_sending`.
- [x] 8.7 `read_only_endpoints_cannot_reach_control_executor`.

**Implementation deliverables (Green).** Authenticated control seam separate from read paths, capability gating, audit log, dry-run/test executor, per-device opt-in UI. Requires explicit owner approval before enabling any real device action.

**Verification.** `swift build && swift test`.

**Exit criteria.** All guards green; controls remain off unless explicitly enabled.

**Deployment / incremental value.** Safe path to smart-device control.

## 6. Mandatory TDD loop

1. Add the named Swift Testing case or fixture first.
2. Run only that test and confirm it fails for the intended reason.
3. Implement the smallest change that makes it pass.
4. Re-run the focused test, then `swift build` and `swift test`.
5. Update the step checkbox, the Status Ledger, and the append-only progress log.

Focused run example: `swift test --filter DeviceClassifierTests`.

## 7. Progress log (append-only)

### 2026-12-29 — Phase 0 foundation

- Created the repository skeleton with fleet conventions absorbed from TelemetryDashboard and `../AGENTS.md`: MIT license, Swift 6 package, Swift Testing, Status Ledger / Resume-here style plan, Local.xcconfig signing rule.
- Added `StationhouseKit` domain models and unit tests for multi-site dormant/offline handling, classification with custom categories and manual overrides, gateway drill-down, offline-tracked appliances, and read-only control defaults.
- `swift build` and `swift test` green (25 tests in 5 suites). Next: Phase 1, step 1.1.

### 2026-12-29 — Phase 1 persistence, category rules, golden fixtures

- Added `ClassificationRule`, `StationhouseStore`, and `StoreFile` (`StorePersisting`, `DiskStoreFile`, `InMemoryStoreFile`).
- Updated `DeviceClassifier` to evaluate priority-ordered `ClassificationRule` values and support `reorderCategories(ids:)`.
- Added resilient `Site.init(from:)` defaulting optional fields like `sortOrder` for forward/backward compatibility.
- Added synthetic golden fixtures `Fixtures/classification_rules_golden.json` and `Fixtures/store_snapshot_golden.json`.
- `swift test` green (33 tests in 6 suites); mutation check on rule priority sort caught. Next: Phase 2, step 2.1.

### 2026-12-29 — Phase 2 telemetry & Local AI adapter layer

- Added `StatV2Parser`/`StatV2Snapshot`, `HTTPFetching`/`URLSessionHTTPFetcher`, `LocalAIModels`, and `LocalAIProbe` (llama.cpp, Ollama, vLLM, OpenAI-compatible MLX).
- Added `Fixtures/stat_v2_golden.txt` and `TelemetryAndLocalAIAdapterTests`.
- Restored `DeviceClassifier.swift` Phase 1 changes that had been reverted by the earlier mutation check checkout.
- `swift test` green (43 tests in 7 suites); mutation check on `LocalAIProbe` GET-only invariant caught. Next: Phase 3, step 3.1.

### 2026-12-29 — Phase 3 Tailscale mesh & traffic sparkline collector

- Added `RingBuffer`, `TailscaleStatus`/`TailscalePeer`/`TailscalePeerPath`, `TrafficSampler`/`TrafficSample`, and `TailscaleService`/`TailscaleStatusProviding`.
- Added synthetic `Fixtures/tailscale_status_golden.json` (RFC 5737 / `.example.invalid` only) and `TailscaleAndTrafficTests`.
- `swift test` green (50 tests in 8 suites). Next: Phase 4, step 4.1.

### 2026-12-29 — Phase 4 per-site LAN prober & collector

- Added `LANProber` (mDNS hints, stable-identity merge, `ReachabilityTracker`, `ApplianceSleepStateMachine`, `GatewayAdapter`, `SiteSnapshot`), `CollectorAPI` (read-only GET-only router), `Sources/StationhouseCollector/main.swift` loopback server, and `packaging/com.stationhouse.collector.plist.example`.
- Added synthetic `Fixtures/gateway_xiaomi_golden.json` and `LANProberAndCollectorTests`.
- `swift build && swift test` green (59 tests in 9 suites). Next: Phase 5, step 5.1.

### 2026-12-29 — Phase 5 multi-site aggregation & offline-site resilience

- Added `SiteRegistry`, `SiteProbeBackoff`, and `MultiSiteAggregator` (namespaced IDs, last-known snapshots, dormant preservation/resume, direct VPS nodes, cross-site manual overrides).
- Added `MultiSiteAggregationTests`.
- `swift build && swift test` green (66 tests in 10 suites). Next: Phase 6, step 6.1.

### 2026-12-29 — Phases 6–8, QA polish, and Xcode 27 JSON project

- Implemented `DashboardHelpers`, `ActivityLog`/`SparklineDownsampler`/`WidgetSnapshotDTO`, `AuthenticatedControlExecutor` (dry-run, audited, isolated from read paths), `StationhouseUI`, and `StationhouseApp`.
- Generated `docs/assets/AppIcon-1024.png` and `Apps/Assets.xcassets/AppIcon.appiconset/`.
- Generated `Stationhouse.xcodeproj` (`project.xcproj` JSON format), `Config/Signing.xcconfig`, and `scripts/inject_git_version.sh`.
- Completed 5 visual QA rounds (`ISSUES.md`); `swift test` green (86 tests in 13 suites), macOS Release & iOS Simulator `xcodebuild` both succeeded.
- Privacy scan CLEAN across tracked files. Ready for publish & portfolio.
