import Foundation
import Testing
@testable import StationhouseKit

@Suite("Stat v2 parser adversarial & boundary tests")
struct StatV2AdversarialTests {
    private let parser = StatV2Parser()
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test(arguments: ["", "\n", "\r\n"])
    func emptyLinesRejected(line: String) {
        #expect(throws: StatV2ParseError.emptyLine) {
            _ = try parser.parse(line, sampledAt: t0)
        }
    }

    @Test func oversizedLineRejected() {
        let line = "stat " + String(repeating: "1", count: 260)
        #expect(throws: StatV2ParseError.oversizedLine) {
            _ = try parser.parse(line, sampledAt: t0)
        }
    }

    @Test(arguments: [
        "stat",
        "stat 1 2 3 4",
        "stat 1 2 3 4 5 6 7",
        "stat 1 2 3 4 5 6 7 8 9",
        "stat 1 2 3 4 5 6 7 8 9 10 11",
        "stats 1 2 3 4 5 6 7 host"
    ])
    func wrongTokenCountOrPrefixRejected(line: String) {
        #expect(throws: StatV2ParseError.wrongTokenCount) {
            _ = try parser.parse(line, sampledAt: t0)
        }
    }

    @Test func validV1LineDecodesAsV1() throws {
        let snap = try parser.parse("stat 12 34 1000 4000 55 120 10,20,30 my-mac", sampledAt: t0)
        #expect(snap.version == .v1)
        #expect(snap.cpuPercent == 12)
        #expect(snap.gpuPercent == 34)
        #expect(snap.gpuMHz == nil)
        #expect(snap.gpuStuck == nil)
        #expect(snap.cores == [10, 20, 30])
    }

    @Test(arguments: [
        ("-50", Int16(-50)),
        ("0", Int16(0)),
        ("150", Int16(150))
    ])
    func temperatureBoundariesAccepted(tempToken: String, expected: Int16) throws {
        let snap = try parser.parse("stat 0 0 0 0 \(tempToken) 0 - host 0 0", sampledAt: t0)
        #expect(snap.temperatureC == expected)
    }

    @Test(arguments: ["-51", "151"])
    func temperatureOutOfRangeRejected(tempToken: String) {
        #expect(throws: StatV2ParseError.outOfRange(field: "temp_c")) {
            _ = try parser.parse("stat 0 0 0 0 \(tempToken) 0 - host 0 0", sampledAt: t0)
        }
    }

    @Test(arguments: ["--5", "abc", "+10", "5.5"])
    func temperatureMalformedRejected(tempToken: String) {
        #expect(throws: StatV2ParseError.invalidNumber(field: "temp_c")) {
            _ = try parser.parse("stat 0 0 0 0 \(tempToken) 0 - host 0 0", sampledAt: t0)
        }
    }

    @Test func percentOutOfRangeAndInvalidRejected() {
        #expect(throws: StatV2ParseError.outOfRange(field: "cpu")) {
            _ = try parser.parse("stat 101 0 0 0 40 0 - host 0 0", sampledAt: t0)
        }
        #expect(throws: StatV2ParseError.invalidNumber(field: "gpu")) {
            _ = try parser.parse("stat 0 -1 0 0 40 0 - host 0 0", sampledAt: t0)
        }
        #expect(throws: StatV2ParseError.invalidNumber(field: "cpu")) {
            _ = try parser.parse("stat nan 0 0 0 40 0 - host 0 0", sampledAt: t0)
        }
    }

    @Test func coresTruncatedAt32AndMalformedRejected() throws {
        let manyCores = Array(repeating: "5", count: 40).joined(separator: ",")
        let snap = try parser.parse("stat 1 2 3 4 40 10 \(manyCores) host 100 1", sampledAt: t0)
        #expect(snap.cores.count == 32)
        #expect(snap.gpuStuck == true)

        #expect(throws: StatV2ParseError.invalidCoreList) {
            _ = try parser.parse("stat 1 2 3 4 40 10 1,-,2 host 100 0", sampledAt: t0)
        }
    }

    @Test func hostNameBoundariesAndInvalidChars() throws {
        let maxHost = String(repeating: "a", count: 63)
        let ok = try parser.parse("stat 1 2 3 4 40 10 - \(maxHost) 100 0", sampledAt: t0)
        #expect(ok.host == maxHost)

        let tooLong = String(repeating: "a", count: 64)
        #expect(throws: StatV2ParseError.invalidHost) {
            _ = try parser.parse("stat 1 2 3 4 40 10 - \(tooLong) 100 0", sampledAt: t0)
        }
        #expect(throws: StatV2ParseError.invalidHost) {
            _ = try parser.parse("stat 1 2 3 4 40 10 - bad/host 100 0", sampledAt: t0)
        }
    }

    @Test func invalidStuckFlagRejected() {
        #expect(throws: StatV2ParseError.invalidStuckFlag) {
            _ = try parser.parse("stat 1 2 3 4 40 10 - host 100 2", sampledAt: t0)
        }
    }

    @Test func truncatedPrefixesOfGoldenLineFailSafely() {
        let tokens = ["stat", "6", "91", "46328", "130661", "60", "410", "1,2", "spark-1a2b", "2405", "0"]
        for count in 1..<tokens.count where count != 9 {
            let prefix = tokens.prefix(count).joined(separator: " ")
            #expect(throws: (any Error).self) {
                _ = try parser.parse(prefix, sampledAt: t0)
            }
        }
    }
}
