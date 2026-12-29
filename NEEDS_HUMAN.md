# Needs Human Verification

Items intentionally left for the repository owner because they involve live hardware, local networks, authentication prompts, or secrets:

1. **Live smart-device pairing & real control actuation (Phase 8):** Stationhouse keeps controls disabled by default and implements an opt-in, authenticated dry-run executor with full audit logging. Approve and pair any real smart-home controller/device before wiring a live executor.
2. **Per-site collector loop:** `stationhouse-collector` provides the loopback read-only HTTP API shell (`/health`, `/snapshot`, `/history`) and example launchd plist (`packaging/com.stationhouse.collector.plist.example`). Wiring live mDNS/Bonjour and gateway polling into the collector daemon loop is next for multi-site headless collection.
3. **Physical iOS/iPadOS device installation & signing:** Open `Stationhouse.xcodeproj` in Xcode (with local `Config/Local.xcconfig` present) to sign and deploy to physical iPad/iPhone devices.
4. **Automated Gitea -> GitHub push mirror:** Both repos are pushed at the same commit; enable the recurring push-mirror rule in Gitea settings if you want automatic future syncs.
