import Foundation

public enum TailscaleError: Error, Equatable, Sendable {
    case binaryUnavailable
    case commandFailed(Int32)
    case invalidJSON
}

public protocol TailscaleStatusProviding: Sendable {
    func fetchStatusJSON() async throws -> Data
}

public enum TailscalePollState: Sendable, Equatable {
    case available(TailscaleStatus)
    case unavailable(reason: String)
}

public actor TailscaleService {
    private let provider: any TailscaleStatusProviding
    public private(set) var sampler: TrafficSampler

    public init(provider: any TailscaleStatusProviding, sampleCapacity: Int = 540) {
        self.provider = provider
        self.sampler = TrafficSampler(capacity: sampleCapacity)
    }

    public func poll(at now: Date = Date()) async -> TailscalePollState {
        do {
            let data = try await provider.fetchStatusJSON()
            let status = try TailscaleStatus.decode(from: data)
            for peer in [status.selfPeer] + status.peers {
                _ = sampler.record(peerID: peer.id, rxBytes: peer.rxBytes, txBytes: peer.txBytes, at: now)
            }
            return .available(status)
        } catch TailscaleError.binaryUnavailable {
            return .unavailable(reason: "Tailscale CLI is not available on this host")
        } catch {
            return .unavailable(reason: "Unable to read Tailscale status")
        }
    }
}
