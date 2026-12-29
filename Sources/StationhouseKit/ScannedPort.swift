import Foundation

/// A single TCP port discovered by an explicit read-only lazy scan on a device.
public struct ScannedPort: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: UInt16 { port }
    public var port: UInt16
    public var serviceName: String
    public var banner: String?

    public init(port: UInt16, serviceName: String, banner: String? = nil) {
        self.port = port
        self.serviceName = serviceName
        self.banner = banner
    }
}

/// Curated set of common homelab, network, smart-home, telemetry, and local-AI
/// ports used for lazy read-only TCP port scanning.
public enum PortCatalog {
    /// Common TCP ports scanned lazily on demand. UDP-only services such as
    /// Xiaomi MiIO (UDP 54321) are discovered via dedicated read-only broadcasts.
    public static let defaultPorts: [UInt16] = [
        22, 53, 80, 443, 445, 548, 631, 1883,
        3000, 5000, 5280, 5801, 5812, 6379, 7000,
        7840, 8000, 8080, 8090, 8443, 8888, 8889,
        9000, 11434, 62078
    ]

    public static let udpDiscoveryNote = "Xiaomi MiIO uses UDP 54321 (probed separately during refresh)."

    public static let httpPorts: Set<UInt16> = [
        80, 3000, 5000, 8000, 8080, 8090, 9000
    ]

    public static func serviceName(for port: UInt16) -> String {
        switch port {
        case 22: "SSH"
        case 53: "DNS"
        case 80: "HTTP"
        case 443: "HTTPS"
        case 445: "SMB"
        case 548: "AFP"
        case 631: "IPP Printer"
        case 1883: "MQTT"
        case 3000: "Web App"
        case 5000: "AirPlay / NAS"
        case 5280: "Telemetry Agent"
        case 5801: "LLMServerPlus"
        case 5812: "Decision Model"
        case 6379: "Redis"
        case 7000: "AirPlay"
        case 7840: "Collector"
        case 8000: "HTTP / AI"
        case 8080: "llama.cpp / HTTP"
        case 8090: "Dashboard"
        case 8443: "HTTPS Alt"
        case 8888: "TensorFold / vLLM"
        case 8889: "TensorFold"
        case 9000: "Web Admin"
        case 11434: "Ollama"
        case 54321: "Xiaomi MiIO"
        case 62078: "Apple Mobile (lockdownd)"
        default: "TCP \(port)"
        }
    }
}
