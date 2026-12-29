import Foundation
import StationhouseKit

/// 100% synthetic golden fixture dataset used for previews, tests, and public
/// screenshots. Contains zero real hostnames, LAN/tailnet IPs, or personal data.
public enum DemoFixtureData {
    public static let referenceDate: Date = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    public static func sites() -> [Site] {
        [
            Site(
                id: "site-primary",
                name: "Primary Home",
                kind: .home,
                connectivity: .online,
                lastSeen: referenceDate,
                collectorEndpoint: URL(string: "http://collector-primary.example:7840"),
                sortOrder: 0
            ),
            Site(
                id: "site-apt-a",
                name: "Apartment A",
                kind: .home,
                connectivity: .dormant,
                lastSeen: referenceDate.addingTimeInterval(-86_400 * 12),
                collectorEndpoint: URL(string: "http://collector-apt-a.example:7840"),
                sortOrder: 1
            ),
            Site(
                id: "site-vps",
                name: "Remote VPS",
                kind: .remoteCloud,
                connectivity: .online,
                lastSeen: referenceDate,
                collectorEndpoint: nil,
                sortOrder: 2
            )
        ]
    }

    public static func devices() -> [DeviceNode] {
        [
            // Primary Home — Computers
            DeviceNode(
                id: "dev-desk-mini",
                siteID: "site-primary",
                name: "Desk Mini",
                hardware: "Mac mini · Always-on collector",
                kind: .computer,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true,
                capabilities: [.readOnlyTelemetry, .tailscalePeer, .localAI]
            ),
            DeviceNode(
                id: "dev-spark",
                siteID: "site-primary",
                name: "Compute Node",
                hardware: "DGX Spark · vLLM & llama.cpp",
                kind: .server,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true,
                capabilities: [.readOnlyTelemetry, .tailscalePeer, .localAI]
            ),
            DeviceNode(
                id: "dev-nas",
                siteID: "site-primary",
                name: "Home NAS",
                hardware: "4-Bay Storage",
                kind: .nas,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true
            ),
            DeviceNode(
                id: "dev-sbc",
                siteID: "site-primary",
                name: "Lab SBC",
                hardware: "RISC-V Board",
                kind: .singleBoardComputer,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                lastSeen: referenceDate
            ),
            // Primary Home — Network
            DeviceNode(
                id: "dev-router",
                siteID: "site-primary",
                name: "Core Router",
                hardware: "Dual-WAN Gateway",
                kind: .router,
                autoCategory: DeviceCategory.network.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true
            ),
            DeviceNode(
                id: "dev-ap",
                siteID: "site-primary",
                name: "Study Access Point",
                hardware: "Wi-Fi 7 AP",
                kind: .accessPoint,
                autoCategory: DeviceCategory.network.id,
                reachability: .online,
                lastSeen: referenceDate
            ),
            // Primary Home — Home & Gateway drill-down
            DeviceNode(
                id: "gw-hallway",
                siteID: "site-primary",
                name: "Hallway Gateway",
                hardware: "Bluetooth Mesh Controller",
                kind: .bluetoothController,
                autoCategory: DeviceCategory.home.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true
            ),
            DeviceNode(
                id: "sub-temp",
                siteID: "site-primary",
                parentID: "gw-hallway",
                name: "Living Room Climate",
                hardware: "Temp & Humidity Sensor",
                kind: .sensor,
                autoCategory: DeviceCategory.home.id,
                reachability: .online,
                lastSeen: referenceDate
            ),
            DeviceNode(
                id: "sub-lamp",
                siteID: "site-primary",
                parentID: "gw-hallway",
                name: "Reading Lamp",
                hardware: "Smart Bulb · Opt-in Dry Run",
                kind: .light,
                autoCategory: DeviceCategory.home.id,
                reachability: .online,
                lastSeen: referenceDate,
                capabilities: [.controllable],
                control: .described(actions: [.toggle, .powerOn, .powerOff])
            ),
            DeviceNode(
                id: "sub-airfryer",
                siteID: "site-primary",
                parentID: "gw-hallway",
                name: "Kitchen Air Fryer",
                hardware: "Smart Appliance",
                kind: .appliance,
                autoCategory: DeviceCategory.home.id,
                reachability: .offline,
                lastSeen: referenceDate.addingTimeInterval(-3_600 * 5),
                isTrackWhenOffline: true
            ),
            DeviceNode(
                id: "dev-fridge",
                siteID: "site-primary",
                name: "Kitchen Fridge",
                hardware: "Smart Appliance",
                kind: .appliance,
                autoCategory: DeviceCategory.home.id,
                reachability: .sleeping,
                lastSeen: referenceDate.addingTimeInterval(-600),
                isTrackWhenOffline: true
            ),
            // Primary Home — Media
            DeviceNode(
                id: "dev-atv",
                siteID: "site-primary",
                name: "Living Room TV",
                hardware: "Apple TV 4K",
                kind: .appleTV,
                autoCategory: DeviceCategory.media.id,
                reachability: .online,
                lastSeen: referenceDate
            ),
            DeviceNode(
                id: "dev-homepod",
                siteID: "site-primary",
                name: "Kitchen Speaker",
                hardware: "HomePod mini",
                kind: .homePod,
                autoCategory: DeviceCategory.media.id,
                reachability: .online,
                lastSeen: referenceDate
            ),
            // Apartment A — Dormant last-known devices
            DeviceNode(
                id: "apt-router",
                siteID: "site-apt-a",
                name: "Apartment Router",
                hardware: "Compact Router",
                kind: .router,
                autoCategory: DeviceCategory.network.id,
                reachability: .offline,
                lastSeen: referenceDate.addingTimeInterval(-86_400 * 12),
                isTrackWhenOffline: true
            ),
            DeviceNode(
                id: "apt-sensor",
                siteID: "site-apt-a",
                name: "Entry Sensor",
                hardware: "Door & Temp Sensor",
                kind: .sensor,
                autoCategory: DeviceCategory.home.id,
                reachability: .offline,
                lastSeen: referenceDate.addingTimeInterval(-86_400 * 12),
                isTrackWhenOffline: true
            ),
            // Remote VPS — Direct node without collector
            DeviceNode(
                id: "vps-edge",
                siteID: "site-vps",
                name: "Cloud Relay",
                hardware: "Linux VPS · Exit Node",
                kind: .server,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                lastSeen: referenceDate,
                isTrackWhenOffline: true,
                capabilities: [.readOnlyTelemetry, .tailscalePeer]
            )
        ]
    }

    public static func tailscalePeers() -> [TailscalePeer] {
        [
            TailscalePeer(id: "node-desk", hostName: "desk-mini", os: "macOS", isOnline: true, isActive: true, currentAddress: "198.51.100.10:41641", relay: "lax", rxBytes: 84_500_000, txBytes: 42_100_000),
            TailscalePeer(id: "node-spark", hostName: "compute-node", os: "linux", isOnline: true, isActive: true, currentAddress: "198.51.100.12:41641", relay: "lax", rxBytes: 215_000_000, txBytes: 128_000_000, isExitNodeOption: true),
            TailscalePeer(id: "node-vps", hostName: "cloud-relay", os: "linux", isOnline: true, isActive: true, currentAddress: nil, relay: "sin", rxBytes: 63_200_000, txBytes: 51_900_000, isExitNode: true, isExitNodeOption: true),
            TailscalePeer(id: "node-air", hostName: "travel-air", os: "macOS", isOnline: false, isActive: false, currentAddress: nil, relay: nil, rxBytes: 9_100_000, txBytes: 4_800_000)
        ]
    }

    public static func trafficSeries() -> [TrafficSample] {
        (0..<60).map { idx in
            let t = Double(idx)
            let wave = sin(t * 0.24) * 0.45 + 0.5
            let secondary = sin(t * 0.62 + 0.7) * 0.14
            let pulse = exp(-pow((t - 22.0) / 3.0, 2)) * 0.42 + exp(-pow((t - 44.0) / 2.6, 2)) * 0.35
            let rx = 180_000.0 + (wave + secondary + pulse) * 520_000.0
            let tx = 90_000.0 + (cos(t * 0.20 + 1.1) * 0.35 + 0.5) * 140_000.0
            return TrafficSample(
                timestamp: referenceDate.addingTimeInterval(Double((idx - 59) * 90)),
                rxBytesPerSecond: max(0, rx),
                txBytesPerSecond: max(0, tx)
            )
        }
    }

    public static func telemetryByDevice() -> [String: StatV2Snapshot] {
        [
            "dev-desk-mini": StatV2Snapshot(version: .v2, cpuPercent: 18, gpuPercent: 12, memUsedMB: 11_420, memTotalMB: 24_576, temperatureC: 44, powerDeciwatts: 185, host: "desk-mini", gpuMHz: 920, gpuStuck: false, sampledAt: referenceDate),
            "dev-spark": StatV2Snapshot(version: .v2, cpuPercent: 6, gpuPercent: 91, memUsedMB: 46_328, memTotalMB: 130_661, temperatureC: 60, powerDeciwatts: 410, host: "spark-1a2b", gpuMHz: 2405, gpuStuck: false, sampledAt: referenceDate),
            "vps-edge": StatV2Snapshot(version: .v2, cpuPercent: 9, gpuPercent: nil, memUsedMB: 1_120, memTotalMB: 4_096, temperatureC: nil, powerDeciwatts: nil, host: "cloud-relay", gpuMHz: nil, gpuStuck: nil, sampledAt: referenceDate)
        ]
    }

    public static func localAIStatuses() -> [LocalAIStatus] {
        [
            LocalAIStatus(
                endpointID: "mlx-local",
                name: "LLMServerPlus (MLX)",
                kind: .openAICompatibleMLX,
                health: .healthy,
                loadedModels: [
                    LocalAIModelInfo(id: "mlx-community/Qwen3-27B-4bit", contextLength: 32_768, memoryBytes: 15_800_000_000),
                    LocalAIModelInfo(id: "mlx-community/Inkling-2-Mini-4bit", contextLength: 16_384, memoryBytes: 4_200_000_000)
                ],
                availableModelCount: 5,
                checkedAt: referenceDate
            ),
            LocalAIStatus(
                endpointID: "spark-vllm",
                name: "Compute Node (vLLM)",
                kind: .vLLM,
                health: .healthy,
                loadedModels: [
                    LocalAIModelInfo(id: "spark/Qwen3-Flash-Next", contextLength: 65_536)
                ],
                availableModelCount: 1,
                checkedAt: referenceDate
            ),
            LocalAIStatus(
                endpointID: "llama-cpp",
                name: "Desk llama.cpp",
                kind: .llamaCpp,
                health: .degraded,
                loadedModels: [],
                availableModelCount: nil,
                checkedAt: referenceDate
            ),
            LocalAIStatus(
                endpointID: "ollama-lab",
                name: "Lab Ollama",
                kind: .ollama,
                health: .unreachable,
                loadedModels: [],
                availableModelCount: nil,
                checkedAt: referenceDate
            )
        ]
    }

    public static func activityEvents() -> [ActivityEvent] {
        [
            ActivityEvent(timestamp: referenceDate.addingTimeInterval(-600), siteID: "site-primary", deviceID: "dev-fridge", deviceName: "Kitchen Fridge", previousReachability: .online, newReachability: .sleeping),
            ActivityEvent(timestamp: referenceDate.addingTimeInterval(-3_600 * 5), siteID: "site-primary", deviceID: "sub-airfryer", deviceName: "Kitchen Air Fryer", previousReachability: .sleeping, newReachability: .offline),
            ActivityEvent(timestamp: referenceDate.addingTimeInterval(-3_600 * 14), siteID: "site-primary", deviceID: "dev-spark", deviceName: "Compute Node", previousReachability: .sleeping, newReachability: .online),
            ActivityEvent(timestamp: referenceDate.addingTimeInterval(-86_400 * 12), siteID: "site-apt-a", deviceID: "apt-router", deviceName: "Apartment Router", previousReachability: .online, newReachability: .offline)
        ]
    }
}
