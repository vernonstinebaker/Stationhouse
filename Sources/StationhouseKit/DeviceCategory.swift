import Foundation

/// A dashboard category such as Computers, Network, Home or Media, or a
/// user-defined category.
public struct DeviceCategory: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var displayName: String
    /// SF Symbol name used on category tabs and cards.
    public var symbolName: String
    public var sortOrder: Int
    public var isBuiltIn: Bool

    public init(id: String, displayName: String, symbolName: String, sortOrder: Int, isBuiltIn: Bool) {
        self.id = id
        self.displayName = displayName
        self.symbolName = symbolName
        self.sortOrder = sortOrder
        self.isBuiltIn = isBuiltIn
    }

    public static let computers = DeviceCategory(id: "computers", displayName: "Computers", symbolName: "desktopcomputer", sortOrder: 0, isBuiltIn: true)
    public static let network = DeviceCategory(id: "network", displayName: "Network", symbolName: "network", sortOrder: 1, isBuiltIn: true)
    public static let home = DeviceCategory(id: "home", displayName: "Smart Home", symbolName: "house", sortOrder: 2, isBuiltIn: true)
    public static let media = DeviceCategory(id: "media", displayName: "Media", symbolName: "play.tv", sortOrder: 3, isBuiltIn: true)

    /// Built-in categories in display order.
    public static let builtInDefaults: [DeviceCategory] = [.computers, .network, .home, .media]

    public static let builtInIDs: Set<String> = Set(builtInDefaults.map(\.id))

    /// Builds a stable identifier for a user-defined category from its name.
    public static func customID(forName name: String) -> String {
        let lowered = name.lowercased()
        var slug = ""
        var lastWasDash = false
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash && !slug.isEmpty {
                slug.append("-")
                lastWasDash = true
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        return "custom-" + (slug.isEmpty ? "category" : slug)
    }
}

public enum CategoryError: Error, Equatable, Sendable {
    case emptyName
    case duplicateID(String)
    case unknownCategory(String)
    case cannotRemoveBuiltIn(String)
}
