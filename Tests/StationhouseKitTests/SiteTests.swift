import Foundation
import Testing
@testable import StationhouseKit

@Suite("Multi-site and dormant sites")
struct SiteTests {
    static let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    static func sites() -> [Site] {
        [
            Site(id: "site-primary", name: "Primary Home", kind: .home, connectivity: .online, lastSeen: t0),
            Site(id: "site-apt-a", name: "Apartment A", kind: .home, connectivity: .dormant, lastSeen: t0.addingTimeInterval(-86_400 * 30)),
            Site(id: "site-apt-b", name: "Apartment B", kind: .home, connectivity: .offline),
            Site(id: "site-vps", name: "Remote VPS", kind: .remoteCloud, connectivity: .online, lastSeen: t0)
        ]
    }

    @Test func dormantAndOfflineSitesStayListed() {
        let sites = Self.sites()
        #expect(sites.allSatisfy { $0.isListedWhenUnreachable })
        let dormant = sites.first { $0.id == "site-apt-a" }!
        #expect(dormant.connectivity == .dormant)
        #expect(dormant.showsLastKnownData)
        #expect(!dormant.expectsLiveData)
        #expect(dormant.lastSeen != nil)
    }

    @Test func failedProbeKeepsDormantSiteDormant() {
        let dormant = Self.sites()[1]
        #expect(SiteReachability.afterFailedProbe(dormant).connectivity == .dormant)
        let online = Self.sites()[0]
        #expect(SiteReachability.afterFailedProbe(online).connectivity == .offline)
    }

    @Test func dormantSiteResumesWhenVisited() {
        let dormant = Self.sites()[1]
        let later = Self.t0.addingTimeInterval(3_600)
        let resumed = SiteReachability.afterSuccessfulProbe(dormant, at: later)
        #expect(resumed.connectivity == .online)
        #expect(resumed.lastSeen == later)
        #expect(resumed.id == dormant.id)
    }

    @Test func siteRoundTripsThroughJSON() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for site in Self.sites() {
            let data = try encoder.encode(site)
            #expect(try decoder.decode(Site.self, from: data) == site)
        }
    }

    @Test func siteKindsCoverHomesCloudAndTailnet() {
        #expect(Set(SiteKind.allCases.map(\.rawValue)) == ["home", "remoteCloud", "tailnet"])
        #expect(Set(SiteConnectivity.allCases.map(\.rawValue)) == ["online", "offline", "dormant"])
    }
}
