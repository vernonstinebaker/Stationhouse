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
    /// Priority-ordered automatic classification rules.
    public private(set) var rules: [ClassificationRule]

    public init(
        customCategories: [DeviceCategory] = [],
        manualOverrides: [String: String] = [:],
        rules: [ClassificationRule] = ClassificationRule.defaultRules
    ) {
        self.categories = DeviceCategory.builtInDefaults + customCategories.filter { !$0.isBuiltIn }
        self.manualOverrides = manualOverrides
        self.rules = rules.sorted { ($0.priority, $0.id) < ($1.priority, $1.id) }
    }

    enum CodingKeys: String, CodingKey {
        case categories
        case manualOverrides
        case rules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedCategories = try c.decodeIfPresent([DeviceCategory].self, forKey: .categories) ?? DeviceCategory.builtInDefaults
        self.categories = decodedCategories.isEmpty ? DeviceCategory.builtInDefaults : decodedCategories
        self.manualOverrides = try c.decodeIfPresent([String: String].self, forKey: .manualOverrides) ?? [:]
        let decodedRules = try c.decodeIfPresent([ClassificationRule].self, forKey: .rules) ?? ClassificationRule.defaultRules
        self.rules = decodedRules.sorted { ($0.priority, $0.id) < ($1.priority, $1.id) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(categories, forKey: .categories)
        try c.encode(manualOverrides, forKey: .manualOverrides)
        if rules != ClassificationRule.defaultRules.sorted(by: { ($0.priority, $0.id) < ($1.priority, $1.id) }) {
            try c.encode(rules, forKey: .rules)
        }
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

    public mutating func updateCategory(id: String, name: String, symbolName: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CategoryError.emptyName }
        guard let index = categories.firstIndex(where: { $0.id == id }) else { throw CategoryError.unknownCategory(id) }
        categories[index].displayName = trimmed
        let trimmedSymbol = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSymbol.isEmpty {
            categories[index].symbolName = trimmedSymbol
        }
    }

    /// Updates `sortOrder` across categories to match `ids`. Any category ID not
    /// listed keeps its relative order after the listed IDs.
    public mutating func reorderCategories(ids: [String]) throws {
        var orderMap: [String: Int] = [:]
        var next = 0
        for id in ids {
            guard category(id: id) != nil else { throw CategoryError.unknownCategory(id) }
            if orderMap[id] == nil {
                orderMap[id] = next
                next += 1
            }
        }
        for existing in sortedCategories where orderMap[existing.id] == nil {
            orderMap[existing.id] = next
            next += 1
        }
        for index in categories.indices {
            if let assigned = orderMap[categories[index].id] {
                categories[index].sortOrder = assigned
            }
        }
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

    /// Automatic category from hints using priority-ordered rules.
    /// Never consults manual overrides.
    public func automaticCategoryID(for hints: ClassificationHints) -> String {
        for rule in rules where rule.matches(hints) {
            return rule.categoryID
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
}
