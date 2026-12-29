# Needs Human Verification

Items intentionally left for the repository owner because they involve live hardware, local networks, authentication prompts, or secrets:

1. **Live smart-device pairing & real control actuation (Phase 8):** Stationhouse keeps controls disabled by default and implements an opt-in, authenticated dry-run executor with full audit logging. Approve and pair any real smart-home controller/device before wiring a live executor.
2. **Live LAN collector deployment:** Deploy `stationhouse-collector` using `packaging/com.stationhouse.collector.plist.example` on an always-on host per site (e.g., Mac mini or SBC) and verify firewall/Tailscale interface bindings.
3. **Live Tailscale CLI & Local AI endpoints:** Point the app/collector at real read-only endpoints once verified on your local network.
4. **Physical device installation & signing:** Open `Stationhouse.xcodeproj` in Xcode (with local `Config/Local.xcconfig` present) to sign and deploy to physical Mac/iPad/iPhone devices.
5. **Interactive iOS Simulator touch walk-through:** Verify gestures and Dynamic Type on a live booted simulator or device if desired beyond the automated iOS Simulator build gate.
