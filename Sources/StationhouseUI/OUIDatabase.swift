import Foundation

/// Lazy, thread-safe lookup table backed by the bundled public IEEE OUI registry
/// (`Resources/oui.csv`, ~38,000 MA-L assignments). Maps 6-hex-character MAC
/// prefixes to short human-readable vendor names for LAN device classification.
public final class OUIDatabase: @unchecked Sendable {
    public static let shared = OUIDatabase()

    private let lock = NSLock()
    private var loaded = false
    private var table: [String: String] = [:]

    public init() {}

    /// Initializes an instance from raw CSV text (useful for unit tests).
    public init(csvText: String) {
        self.table = Self.parse(csvText: csvText)
        self.loaded = true
    }

    public var count: Int {
        ensureLoaded()
        return lock.withLock { table.count }
    }

    public func rawVendor(forMAC mac: String) -> String? {
        guard let prefix = Self.normalizedPrefix(forMAC: mac) else { return nil }
        ensureLoaded()
        return lock.withLock { table[prefix] }
    }

    public func vendor(forMAC mac: String) -> String? {
        guard let raw = rawVendor(forMAC: mac) else { return nil }
        return Self.shortenVendorName(raw)
    }

    public static func normalizedPrefix(forMAC mac: String) -> String? {
        let hex = mac.uppercased().filter { $0.isHexDigit }
        guard hex.count >= 6 else { return nil }
        return String(hex.prefix(6))
    }

    /// Parses IEEE `oui.csv` lines (`Registry,Assignment,Organization Name,...`),
    /// handling quoted organization names with embedded commas.
    public static func parse(csvText: String) -> [String: String] {
        var result: [String: String] = [:]
        result.reserveCapacity(40_000)

        var firstLine = true
        csvText.enumerateLines { line, _ in
            if firstLine {
                firstLine = false
                if line.lowercased().hasPrefix("registry,") { return }
            }
            guard !line.isEmpty else { return }
            let fields = parseCSVFields(line, maxFields: 3)
            guard fields.count >= 3 else { return }
            let assignment = fields[1].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let org = fields[2].trimmingCharacters(in: .whitespacesAndNewlines)
            guard assignment.count == 6, !org.isEmpty else { return }
            result[assignment] = org
        }
        return result
    }

    /// Converts verbose IEEE organization strings into concise display labels
    /// while preserving tokens matched by `ClassificationRule` and `DeviceArtworkMatcher`.
    public static func shortenVendorName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("imilab") { return "Xiaomi / Imilab" }
        if lower.contains("lumi united") || lower.contains("aqara") { return "Aqara" }
        if lower.contains("xiaomi") { return "Xiaomi" }
        if lower.contains("roborock") { return "Roborock" }
        if lower.contains("dreame") { return "Dreame" }
        if lower.contains("zhimi") { return "Xiaomi / Zhimi" }
        if lower.contains("viomi") { return "Xiaomi / Viomi" }
        if lower.contains("yeelight") { return "Yeelight" }
        if lower.contains("mijia") { return "Xiaomi / Mijia" }
        if lower.contains("xunlong") { return "OrangePi (Xunlong)" }
        if lower.contains("radxa") { return "Radxa" }
        if lower.contains("raspberry pi") { return "Raspberry Pi" }
        if lower.contains("lierda") { return "Lierda IoT" }
        if lower.contains("espressif") { return "Espressif" }
        if lower.contains("tp-link") || lower.contains("tplink") { return "TP-Link" }
        if lower.contains("ubiquiti") { return "Ubiquiti" }
        if lower.contains("asustek") || lower.contains("asus") { return "ASUS" }
        if lower.contains("netgear") { return "Netgear" }
        if lower.contains("cisco") { return "Cisco" }
        if lower.contains("synology") { return "Synology" }
        if lower.contains("qnap") { return "QNAP" }
        if lower.contains("terramaster") || lower.contains("terra master") { return "TerraMaster" }
        if lower.contains("apple") { return "Apple" }
        if lower.contains("sonos") { return "Sonos" }
        if lower.contains("samsung") { return "Samsung" }
        if lower.contains("lg electronics") { return "LG" }
        if lower.contains("philips") || lower.contains("signify") { return "Philips Hue" }
        if lower.contains("google") || lower.contains("nest labs") { return "Google" }
        if lower.contains("amazon") { return "Amazon" }
        if lower.contains("intel ") || lower == "intel" || lower.hasPrefix("intel corporate") { return "Intel" }
        if lower.contains("realtek") { return "Realtek" }
        if lower.contains("azurewave") { return "AzureWave" }
        if lower.contains("ampak") { return "AMPAK" }
        if lower.contains("broadcom") { return "Broadcom" }
        if lower.contains("nvidia") { return "NVIDIA" }
        if lower.contains("brother industries") { return "Brother" }
        if lower.contains("canon") { return "Canon" }
        if lower.contains("bambu lab") { return "Bambu Lab" }

        // Generic cleanup for other IEEE legal suffixes
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [
            ", Inc.", " Inc.", ", Inc", " Inc",
            ", Ltd.", " Ltd.", ", Ltd", " Ltd",
            ", LLC", " LLC", " Co.,Ltd.", " Co., Ltd.", " Co.,Ltd", " Co., Ltd",
            " Corporation", " Corp.", " Corp", " Limited", " GmbH", " B.V.", " S.A."
        ]
        for suffix in suffixes {
            if cleaned.lowercased().hasSuffix(suffix.lowercased()) {
                cleaned = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return cleaned.isEmpty ? raw : cleaned
    }

    private func ensureLoaded() {
        let needsLoad = lock.withLock { !loaded }
        guard needsLoad else { return }

        let parsed = Self.loadFromBundledResources()
        lock.withLock {
            if !loaded {
                table = parsed
                loaded = true
            }
        }
    }

    private static func loadFromBundledResources() -> [String: String] {
        var candidates: [URL] = []
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: "oui", withExtension: "csv") {
            candidates.append(url)
        }
        #endif
        if let url = Bundle.main.url(forResource: "oui", withExtension: "csv") {
            candidates.append(url)
        }
        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("oui.csv"))
        }
        // Development fallback when running directly from build output
        let thisFile = URL(fileURLWithPath: #filePath)
        let devCSV = thisFile.deletingLastPathComponent().appendingPathComponent("Resources/oui.csv")
        candidates.append(devCSV)

        for url in candidates {
            if FileManager.default.isReadableFile(atPath: url.path),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                return parse(csvText: text)
            }
        }
        return [:]
    }

    private static func parseCSVFields(_ line: String, maxFields: Int) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        let chars = line[...]
        var idx = chars.startIndex

        while idx < chars.endIndex && fields.count < maxFields {
            let ch = chars[idx]
            if ch == "\"" {
                let next = chars.index(after: idx)
                if inQuotes && next < chars.endIndex && chars[next] == "\"" {
                    current.append("\"")
                    idx = chars.index(after: next)
                    continue
                }
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            idx = chars.index(after: idx)
        }
        if fields.count < maxFields {
            fields.append(current)
        }
        return fields
    }
}
