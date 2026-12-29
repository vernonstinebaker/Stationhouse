import Foundation

public struct SiteSwitcherItem: Identifiable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var kind: SiteKind
    public var connectivity: SiteConnectivity
    public var badgeText: String

    public init(id: String, name: String, kind: SiteKind, connectivity: SiteConnectivity, badgeText: String) {
        self.id = id
        self.name = name
        self.kind = kind
        self.connectivity = connectivity
        self.badgeText = badgeText
    }
}

public enum SiteValidationError: Error, Sendable, Equatable {
    case emptyName
    case invalidCollectorURL(String)
}

public struct SiteEditorDraft: Sendable, Equatable {
    public var isEditing: Bool
    public var id: String
    public var name: String
    public var kind: SiteKind
    public var connectivity: SiteConnectivity
    public var collectorURLText: String

    public init(
        isEditing: Bool,
        id: String,
        name: String,
        kind: SiteKind,
        connectivity: SiteConnectivity,
        collectorURLText: String = ""
    ) {
        self.isEditing = isEditing
        self.id = id
        self.name = name
        self.kind = kind
        self.connectivity = connectivity
        self.collectorURLText = collectorURLText
    }

    public static func forAdd() -> SiteEditorDraft {
        SiteEditorDraft(
            isEditing: false,
            id: "site-\(UUID().uuidString.prefix(8).lowercased())",
            name: "",
            kind: .home,
            connectivity: .online,
            collectorURLText: ""
        )
    }

    public static func forEdit(_ site: Site) -> SiteEditorDraft {
        SiteEditorDraft(
            isEditing: true,
            id: site.id,
            name: site.name,
            kind: site.kind,
            connectivity: site.connectivity,
            collectorURLText: site.collectorEndpoint?.absoluteString ?? ""
        )
    }

    /// Validates `collectorURLText`: empty is allowed (direct/no-collector site),
    /// non-empty must be an `http` or `https` URL with a non-empty host.
    public func validateCollectorURL() -> Result<URL?, SiteValidationError> {
        let trimmed = collectorURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .success(nil) }
        guard !trimmed.contains(where: \.isWhitespace),
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty,
              let url = components.url else {
            return .failure(.invalidCollectorURL(trimmed))
        }
        return .success(url)
    }

    public func makeSite(sortOrder: Int, preservingLastSeen: Date? = nil) -> Site {
        let endpoint = (try? validateCollectorURL().get()) ?? nil
        return Site(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: kind,
            connectivity: connectivity,
            lastSeen: preservingLastSeen,
            collectorEndpoint: endpoint,
            sortOrder: sortOrder
        )
    }
}

public struct CategoryEditorDraft: Sendable, Equatable {
    public var isEditing: Bool
    public var id: String?
    public var name: String
    public var symbolName: String

    public init(isEditing: Bool, id: String? = nil, name: String = "", symbolName: String = "square.grid.2x2") {
        self.isEditing = isEditing
        self.id = id
        self.name = name
        self.symbolName = symbolName
    }

    public static func forAdd() -> CategoryEditorDraft {
        CategoryEditorDraft(isEditing: false, id: nil, name: "", symbolName: "square.grid.2x2")
    }

    public static func forEdit(_ category: DeviceCategory) -> CategoryEditorDraft {
        CategoryEditorDraft(isEditing: true, id: category.id, name: category.displayName, symbolName: category.symbolName)
    }
}

public enum DashboardGrouping {
    public static func groupedByEffectiveCategory(
        devices: [DeviceNode],
        classifier: DeviceClassifier
    ) -> [String: [DeviceNode]] {
        var result: [String: [DeviceNode]] = [:]
        let validIDs = Set(classifier.categories.map(\.id))
        for device in devices {
            let effective = validIDs.contains(device.effectiveCategory) ? device.effectiveCategory : DeviceCategory.computers.id
            result[effective, default: []].append(device)
        }
        return result
    }
}

public enum DashboardFormatting {
    public static func siteSwitcherItems(sites: [Site]) -> [SiteSwitcherItem] {
        sites.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }.map { site in
            let badge: String
            switch site.connectivity {
            case .online: badge = "Online"
            case .offline: badge = "Offline"
            case .dormant: badge = "Dormant"
            }
            return SiteSwitcherItem(
                id: site.id,
                name: site.name,
                kind: site.kind,
                connectivity: site.connectivity,
                badgeText: badge
            )
        }
    }

    public static func lastSeenText(for device: DeviceNode, relativeTo now: Date) -> String? {
        guard device.showsLastSeenBadge, let lastSeen = device.lastSeen else { return nil }
        let seconds = max(0, Int(now.timeIntervalSince(lastSeen)))
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        let days = hours / 24
        return "\(days)d ago"
    }

    public static func formatPercent(_ value: UInt8?) -> String {
        guard let value else { return "--" }
        return "\(value)%"
    }

    public static func formatContextLength(_ tokens: Int?) -> String {
        guard let tokens else { return "--" }
        if tokens >= 1024 {
            return "\(tokens / 1024)K"
        }
        return "\(tokens)"
    }

    public static func formatByteRate(_ bytesPerSecond: Double?) -> String {
        guard let rate = bytesPerSecond else { return "--" }
        if rate >= 1_048_576 {
            return String(format: "%.1f MB/s", rate / 1_048_576)
        }
        if rate >= 1024 {
            return String(format: "%.1f KB/s", rate / 1024)
        }
        return String(format: "%.0f B/s", rate)
    }

    public static func formatByteCount(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        if d >= 1_073_741_824 { return String(format: "%.1f GB", d / 1_073_741_824) }
        if d >= 1_048_576 { return String(format: "%.1f MB", d / 1_048_576) }
        if d >= 1024 { return String(format: "%.0f KB", d / 1024) }
        return "\(bytes) B"
    }

    public static func formatMemoryMB(_ mb: UInt32?) -> String {
        guard let mb else { return "--" }
        if mb >= 1024 {
            return String(format: "%.1fG", Double(mb) / 1024.0)
        }
        return "\(mb)M"
    }
}
