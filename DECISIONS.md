# Stationhouse — Architecture & Product Decisions

- **2026-12-29 — Stat v2 parser strategy (Phase 2):** Port the compact, frozen `GET /stat?v=2` parser (`StatV2Parser`) directly into `StationhouseKit` instead of adding a package dependency on `TelemetryDashboard`. This keeps `StationhouseKit` standalone, Foundation-only, and ensures `TelemetryDashboard` stays completely untouched.
- **2026-12-29 — Swift 6 & Foundation-only kit:** `StationhouseKit` imports Foundation only. Platform networking, Bonjour, process launching, and SwiftUI live in `StationhouseCollector` or `StationhouseUI` / app targets behind injectable protocols.
- **2026-12-29 — Golden fixture loading:** Tests load synthetic golden JSON fixtures from `Fixtures/` via `#filePath`-relative URLs so no resource bundle complications arise across SwiftPM and Xcode.
- **2026-12-29 — Simulator selection:** Use available iOS 27.3 simulators (`iPhone 18 Pro Max` and `iPad Pro 13-inch (M5)`) matching the package's `.iOS(.v27)` deployment target.
