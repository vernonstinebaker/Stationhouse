# Needs Human Verification

Items intentionally left for the repository owner because they involve live hardware, local networks, authentication prompts, or secrets:

1. **Live smart-device pairing & real control actuation (Phase 8):** Stationhouse keeps controls disabled by default and implements an opt-in, authenticated dry-run executor with full audit logging. Approve and pair any real smart-home controller/device before wiring a live executor.
2. **Per-site collector LAN adapters & MiIO Bluetooth sub-devices:** `stationhouse-collector` now runs a live read-only `tailscale status --json` poll loop with rolling 90-minute traffic history served over loopback (`127.0.0.1:7840`). Headless mDNS/Bonjour, ARP, and MiIO LAN polling inside the collector daemon (currently performed by the macOS app) remain next for multi-site headless deployment. Additionally, unauthenticated UDP 54321 MiIO hello broadcast can detect responding hubs on the same LAN subnet, but enumerating Bluetooth child sub-devices behind a Xiaomi/Mi hub requires owner-provided encrypted MiIO token pairing (or Home Assistant integration).
3. **Physical iOS/iPadOS device installation & signing:** Open `Stationhouse.xcodeproj` in Xcode (with local `Config/Local.xcconfig` present) to sign and deploy to physical iPad/iPhone devices.
4. **Automated Gitea -> GitHub push mirror:** Both repos are pushed at the same commit; enable the recurring push-mirror rule in Gitea settings if you want automatic future syncs.
