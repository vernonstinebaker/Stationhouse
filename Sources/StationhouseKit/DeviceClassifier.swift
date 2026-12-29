import Foundation

/// Rule-based automatic classification plus persistent manual overrides and
/// user-defined categories.
///
/// Invariant: automatic discovery never changes a manual override. Overrides
/// are only removed by an explicit user action (`clearManualOverride`).
public struct DeviceClassifier: Codable, Sendable, Equatable {
    public private(set) var categories: [DeviceCategory]
    /// deviceID -> categoryID chosen by the user.
    public private(set) var manualOverrides: [String: String]

    public init(customCategories: [DeviceCategory] = [], manualOverrides: [String: String] = [:]) {
        self.categories = DeviceCategory.builtInDefaults + customCategories.filter { !$0.isBuiltIn }
        self.manualOverrides = manualOverrides
    }

    public var sortedCategories: [DeviceCategory] {
        categories.sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    public func category(id: String) -> DeviceCategory? {
        categories.first { $0.id == id }
    }

    // MARK: Category management

    @discardableResult
    public mutating func addCustomCategory(named name: String, symbolName: String = "square.grid.2x2") throws -> DeviceCategory {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CategoryError.emptyName }
        let id = DeviceCategory.customID(forName: trimmed)
        guard category(id: id) == nil else { throw CategoryError.duplicateID(id) }
        let nextOrder = (categories.map(\.sortOrder).max() ?? -1) + 1
        let created = DeviceCategory(id: id, displayName: trimmed, symbolName: symbolName, sortOrder: nextOrder, isBuiltIn: false)
        categories.append(created)
        return created
    }

    public mutating func renameCategory(id: String, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CategoryError.emptyName }
        guard let index = categories.firstIndex(where: { $0.id == id }) else { throw CategoryError.unknownCategory(id) }
        categories[index].displayName = trimmed
    }

    /// Removes a custom category. Devices assigned to it fall back to their
    /// automatic category. Built-in categories cannot be removed.
    public mutating func removeCustomCategory(id: String) throws {
        guard let existing = category(id: id) else { throw CategoryError.unknownCategory(id) }
        guard !existing.isBuiltIn else { throw CategoryError.cannotRemoveBuiltIn(id) }
        categories.removeAll { $0.id == id }
        manualOverrides = manualOverrides.filter { $0.value != id }
    }

    // MARK: Manual overrides

    public mutating func setManualOverride(deviceID: String, categoryID: String) throws {
        guard category(id: categoryID) != nil else { throw CategoryError.unknownCategory(categoryID) }
        manualOverrides[deviceID] = categoryID
    }

    public mutating func clearManualOverride(deviceID: String) {
        manualOverrides[deviceID] = nil
    }

    // MARK: Classification

    /// Automatic category from hints. Never consults manual overrides.
    public func automaticCategoryID(for hints: ClassificationHints) -> String {
        if let kind = hints.deviceKind, kind != .unknown, let id = Self.categoryForKind[kind] {
            return id
        }

        let services = Set(hints.mdnsServices.map { $0.lowercased() })
        if !services.isDisjoint(with: Self.mediaServices) { return DeviceCategory.media.id }
        if !services.isDisjoint(with: Self.homeServices) { return DeviceCategory.home.id }
        if !services.isDisjoint(with: Self.networkServices) { return DeviceCategory.network.id }

        if let os = hints.operatingSystem?.lowercased() {
            if Self.computerOS.contains(where: { os.contains($0) }) { return DeviceCategory.computers.id }
            if os.contains("router") || os.contains("openwrt") { return DeviceCategory.network.id }
        }

        if let vendor = hints.vendor?.lowercased() {
            if vendor.contains("xiaomi") || vendor.contains("aqara") { return DeviceCategory.home.id }
            if vendor.contains("terramaster") || vendor.contains("synology") || vendor.contains("qnap") { return DeviceCategory.computers.id }
        }

        if let source = hints.probeSource?.lowercased() {
            if source == "telemetry" || source == "localai" { return DeviceCategory.computers.id }
            if source == "router" || source == "unifi" { return DeviceCategory.network.id }
        }

        return DeviceCategory.computers.id
    }

    /// Resolves the category for a device: a valid manual override wins,
    /// otherwise the automatic classification.
    public func assignment(deviceID: String, hints: ClassificationHints) -> CategoryAssignment {
        if let manual = manualOverrides[deviceID], category(id: manual) != nil {
            return CategoryAssignment(deviceID: deviceID, categoryID: manual, source: .manual)
        }
        return CategoryAssignment(deviceID: deviceID, categoryID: automaticCategoryID(for: hints), source: .automatic)
    }

    /// Applies classification to a node. Rediscovery refreshes the automatic
    /// category but keeps any manual override.
    public func classify(_ node: DeviceNode, hints: ClassificationHints) -> DeviceNode {
        var updated = node
        updated.autoCategory = automaticCategoryID(for: hints)
        if let manual = manualOverrides[node.id], category(id: manual) != nil {
            updated.manualCategoryOverride = manual
        } else if let existing = node.manualCategoryOverride, category(id: existing) != nil {
            updated.manualCategoryOverride = existing
        } else {
            updated.manualCategoryOverride = nil
        }
        return updated
    }

    static let categoryForKind: [DeviceKind: String] = [
        .computer: "computers",
        .server: "computers",
        .singleBoardComputer: "computers",
        .phone: "computers",
        .tablet: "computers",
        .nas: "computers",
        .router: "network",
        .hub: "network",
        .accessPoint: "network",
        .bluetoothController: "home",
        .appleTV: "media",
        .homePod: "media",
        .smartSpeaker: "media",
        .mediaPlayer: "media",
        .smartHome: "home",
        .light: "home",
        .sensor: "home",
        .appliance: "home"
    ]

    static let mediaServices: Set<String> = ["_airplay._tcp", "_raop._tcp", "_googlecast._tcp", "_spotify-connect._tcp"]
    static let homeServices: Set<String> = ["_hap._tcp", "_matter._tcp", "_miio._udp"]
    static let networkServices: Set<String> = ["_printer._tcp", "_ipp._tcp", "_pdl-datastream._tcp"]
    static let computerOS: [String] = ["macos", "ios", "ipados", "linux", "windows", "ubuntu", "debian"]
}
