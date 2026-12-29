import Foundation

public enum StatProtocolVersion: String, Codable, Sendable, Equatable {
    case v1
    case v2
}

public enum StatV2ParseError: Error, Equatable, Sendable {
    case emptyLine
    case oversizedLine
    case wrongTokenCount
    case invalidNumber(field: String)
    case outOfRange(field: String)
    case invalidCoreList
    case invalidHost
    case invalidStuckFlag
}

/// Decoded telemetry snapshot from the frozen `GET /stat?v=2` line contract.
/// Missing values (`-`) remain `nil` and are never coerced to zero.
public struct StatV2Snapshot: Codable, Sendable, Equatable, Hashable {
    public var version: StatProtocolVersion
    public var cpuPercent: UInt8?
    public var gpuPercent: UInt8?
    public var memUsedMB: UInt32?
    public var memTotalMB: UInt32?
    public var temperatureC: Int16?
    public var powerDeciwatts: UInt32?
    public var cores: [UInt8]
    public var host: String?
    public var gpuMHz: UInt16?
    public var gpuStuck: Bool?
    public var sampledAt: Date

    public init(
        version: StatProtocolVersion,
        cpuPercent: UInt8? = nil,
        gpuPercent: UInt8? = nil,
        memUsedMB: UInt32? = nil,
        memTotalMB: UInt32? = nil,
        temperatureC: Int16? = nil,
        powerDeciwatts: UInt32? = nil,
        cores: [UInt8] = [],
        host: String? = nil,
        gpuMHz: UInt16? = nil,
        gpuStuck: Bool? = nil,
        sampledAt: Date = Date()
    ) {
        self.version = version
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.memUsedMB = memUsedMB
        self.memTotalMB = memTotalMB
        self.temperatureC = temperatureC
        self.powerDeciwatts = powerDeciwatts
        self.cores = cores
        self.host = host
        self.gpuMHz = gpuMHz
        self.gpuStuck = gpuStuck
        self.sampledAt = sampledAt
    }

    public func isStale(at now: Date, threshold: TimeInterval = 30) -> Bool {
        now.timeIntervalSince(sampledAt) > threshold
    }
}

/// Strict parser for the frozen Spark / macOS `GET /stat?v=2` line format.
public struct StatV2Parser: Sendable {
    public init() {}

    public func parse(_ line: String, sampledAt: Date = Date()) throws -> StatV2Snapshot {
        let trimmed = line.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { throw StatV2ParseError.emptyLine }
        guard trimmed.utf8.count <= 255 else { throw StatV2ParseError.oversizedLine }

        let tokens = trimmed.split(separator: " ", omittingEmptySubsequences: false)
        guard tokens.count == 9 || tokens.count == 11, tokens[0] == "stat" else {
            throw StatV2ParseError.wrongTokenCount
        }

        let cpu = try percent(tokens[1], field: "cpu")
        let gpu = try percent(tokens[2], field: "gpu")
        let used = try unsigned(tokens[3], field: "mem_used_mb", max: 2_147_483_647)
        let total = try unsigned(tokens[4], field: "mem_total_mb", max: 2_147_483_647)
        let temp = try temperature(tokens[5])
        let power = try unsigned(tokens[6], field: "power_dw", max: 100_000)
        let cores = try coreList(tokens[7])
        let host = try hostName(tokens[8])

        if tokens.count == 9 {
            return StatV2Snapshot(
                version: .v1,
                cpuPercent: cpu,
                gpuPercent: gpu,
                memUsedMB: used,
                memTotalMB: total,
                temperatureC: temp,
                powerDeciwatts: power,
                cores: cores,
                host: host,
                sampledAt: sampledAt
            )
        }

        let mhz = try unsigned(tokens[9], field: "gpu_mhz", max: 10_000).map { UInt16($0) }
        let stuck = try stuckFlag(tokens[10])
        return StatV2Snapshot(
            version: .v2,
            cpuPercent: cpu,
            gpuPercent: gpu,
            memUsedMB: used,
            memTotalMB: total,
            temperatureC: temp,
            powerDeciwatts: power,
            cores: cores,
            host: host,
            gpuMHz: mhz,
            gpuStuck: stuck,
            sampledAt: sampledAt
        )
    }

    private func isDigits(_ token: Substring) -> Bool {
        !token.isEmpty && token.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }

    private func unsigned(_ token: Substring, field: String, max: UInt64) throws -> UInt32? {
        if token == "-" { return nil }
        guard isDigits(token), let value = UInt64(String(token)) else {
            throw StatV2ParseError.invalidNumber(field: field)
        }
        guard value <= max else { throw StatV2ParseError.outOfRange(field: field) }
        return UInt32(value)
    }

    private func percent(_ token: Substring, field: String) throws -> UInt8? {
        guard let value = try unsigned(token, field: field, max: 100) else { return nil }
        return UInt8(value)
    }

    private func temperature(_ token: Substring) throws -> Int16? {
        if token == "-" { return nil }
        var digits = token
        var negative = false
        if token.first == "-" {
            negative = true
            digits = token.dropFirst()
        }
        guard isDigits(digits) else {
            throw StatV2ParseError.invalidNumber(field: "temp_c")
        }
        guard let magnitude = UInt64(String(digits)), magnitude <= 150 else {
            throw StatV2ParseError.outOfRange(field: "temp_c")
        }
        let value = negative ? -Int64(magnitude) : Int64(magnitude)
        guard value >= -50, value <= 150 else {
            throw StatV2ParseError.outOfRange(field: "temp_c")
        }
        return Int16(value)
    }

    private func coreList(_ token: Substring) throws -> [UInt8] {
        if token == "-" { return [] }
        let parts = token.split(separator: ",", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { throw StatV2ParseError.invalidCoreList }
        var cores: [UInt8] = []
        cores.reserveCapacity(min(parts.count, 32))
        for part in parts {
            guard let value = try percent(part, field: "cores") else {
                throw StatV2ParseError.invalidCoreList
            }
            cores.append(value)
        }
        return Array(cores.prefix(32))
    }

    private func hostName(_ token: Substring) throws -> String? {
        if token == "-" { return nil }
        guard token.utf8.count >= 1, token.utf8.count <= 63 else {
            throw StatV2ParseError.invalidHost
        }
        let allowed = Set(UInt8(ascii: "a")...UInt8(ascii: "z"))
            .union(UInt8(ascii: "A")...UInt8(ascii: "Z"))
            .union(UInt8(ascii: "0")...UInt8(ascii: "9"))
            .union([UInt8(ascii: "-"), UInt8(ascii: "_"), UInt8(ascii: ".")])
        guard token.utf8.allSatisfy({ allowed.contains($0) }) else {
            throw StatV2ParseError.invalidHost
        }
        return String(token)
    }

    private func stuckFlag(_ token: Substring) throws -> Bool? {
        switch token {
        case "-": return nil
        case "0": return false
        case "1": return true
        default: throw StatV2ParseError.invalidStuckFlag
        }
    }
}
