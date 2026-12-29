import Foundation

/// Parent/child relationships between devices for drill-down views.
public struct DeviceTree: Sendable, Equatable {
    public private(set) var nodes: [DeviceNode]

    public init(nodes: [DeviceNode]) {
        self.nodes = nodes
    }

    public func node(id: String) -> DeviceNode? {
        nodes.first { $0.id == id }
    }

    /// Top-level devices: no parent, or a parent that is not in this tree.
    public var roots: [DeviceNode] {
        let ids = Set(nodes.map(\.id))
        return nodes.filter { node in
            guard let parent = node.parentID else { return true }
            return !ids.contains(parent)
        }
    }

    public func children(of parentID: String) -> [DeviceNode] {
        nodes.filter { $0.parentID == parentID && $0.id != parentID }
    }

    /// All descendants, breadth-first, cycle-safe.
    public func descendants(of parentID: String) -> [DeviceNode] {
        var result: [DeviceNode] = []
        var visited: Set<String> = [parentID]
        var queue = children(of: parentID)
        while !queue.isEmpty {
            let next = queue.removeFirst()
            guard !visited.contains(next.id) else { continue }
            visited.insert(next.id)
            result.append(next)
            queue.append(contentsOf: children(of: next.id))
        }
        return result
    }

    /// Number of ancestors above a device (0 for roots).
    public func depth(of id: String) -> Int {
        var depth = 0
        var visited: Set<String> = [id]
        var current = node(id: id)?.parentID
        while let parent = current, let parentNode = node(id: parent), !visited.contains(parent) {
            visited.insert(parent)
            depth += 1
            current = parentNode.parentID
        }
        return depth
    }

    /// Devices that should be displayed, keeping tracked offline devices.
    public var visibleNodes: [DeviceNode] {
        nodes.filter(\.isVisible)
    }
}
