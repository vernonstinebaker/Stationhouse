# Stationhouse — Red-Team Audit & Hardening Log

Date: 2026-12-29

## Findings & Mitigations Implemented

| ID | Severity | Area | Finding | Mitigation |
|---|---|---|---|---|
| RT-01 | **High** | `StationhouseCollector` | Single-threaded TCP accept loop had no socket read/write timeouts (`SO_RCVTIMEO` / `SO_SNDTIMEO`), allowing a slow/stalled client (slowloris) to block the collector indefinitely. | Added 2-second `SO_RCVTIMEO` and `SO_SNDTIMEO` via `setsockopt` on every accepted client FD in `Sources/StationhouseCollector/main.swift`. |
| RT-02 | **High** | `DeepLANProbe.readARPTable()` | Raw `sysctl(NET_RT_DUMP)` pointer walks assumed `rtm_msglen`, `sockaddr`, `sockaddr_in`, `sockaddr_dl`, and trailing 6-byte MAC slice were always within buffer bounds. | Added strict bounds checks (`headerSize`, `msgEnd`, `saMinSize`, `sockaddr_in`/`sockaddr_dl` sizes, `offset + 6 <= msgEnd`, and monotonic `nextPtr > saPtr`). |
| RT-03 | **High** | `StationhouseViewModel` / Live Discovery | Devices discovered via Tailscale, wired/Wi-Fi ARP, Bonjour/mDNS, and Local AI were appended separately, producing duplicate cards for the same physical machine. | Added `DeviceDeduplicator` (Union-Find over `stableID`, `mac`, non-loopback `ip`, normalized hostname, and `isSelfHost`) plus `TailscalePeer.tailscaleIPs` and reverse DNS (`getnameinfo`) so multi-interface devices collapse into one node while preserving manual overrides. |
| RT-04 | **Medium** | `AuthenticatedControlExecutor` | `auditLog` array grew without bound under repeated rejected or dry-run control attempts. | Added `maxAuditEntries` (default `500`) with FIFO eviction in `ControlExecutor.swift`. |
| RT-05 | **Medium** | `StationhouseViewModel.refresh()` | Overlapping `refresh()` calls (manual `⌘R` colliding with the 10-second poll timer) could race and overwrite newer state. | Added `guard !isRefreshing else { return }` concurrency gate at entry to `refresh()`. |
| RT-06 | **Medium** | `DeepLANProbe.vendorHint()` | Built-in OUI table contained a whitespace typo (`"FC ECDA"` instead of `"FCECDA"`), silently breaking Ubiquiti matching. | Fixed key to `"FCECDA"` and expanded table with common SBC, networking, NAS, IoT, and media OUIs. |
| RT-07 | **Low** | `DeviceDeduplicator` | Generic hostnames (`localhost`, `router`, `gateway`) or loopback IPs (`127.0.0.1`, `::1`) could falsely merge unrelated devices. | Added explicit generic-name blocklist, minimum 3-char length check, and loopback/unspecified/broadcast rejection. |

## Remaining / Residual Risks (Tracked)

- **Headless collector daemon loop:** `stationhouse-collector` currently serves the read-only HTTP shell (`/health`, `/snapshot`, `/history`) on loopback only; wiring live `DeepLANProbe` / `TailscaleService` into a background loop with rate-limiting and concurrency cap is the next step for headless multi-site collection.
- **IPv6 neighbor table (`NDP`):** `DeepLANProbe.readARPTable()` currently queries `AF_INET` ARP entries only; adding `AF_INET6` neighbor discovery will catch IPv6-only Matter/Thread devices.
- **TLS / auth on non-loopback collectors:** When collectors move off loopback onto a LAN interface (even read-only), enforce Tailscale interface binding or mTLS/bearer auth.
- **Real BLE discovery:** CoreBluetooth scanning requires user permission prompts and should live behind an explicit opt-in toggle.
- **Full IEEE OUI CSV:** Bundling the full `oui.csv` (from `BonjourScanner`) would cover obscure IoT vendors beyond the built-in common table.
- **App Sandbox / Hardened Runtime:** Currently ad-hoc signed for local dual-Mac verification; enable hardened runtime + notarization for wider distribution.
