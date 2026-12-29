import Foundation
import StationhouseKit

#if canImport(Darwin)
import Darwin
#endif

#if canImport(Network)
import Network
#endif

public struct ARPEntry: Sendable, Equatable, Hashable {
    public var ipAddress: String
    public var macAddress: String

    public init(ipAddress: String, macAddress: String) {
        self.ipAddress = ipAddress
        self.macAddress = macAddress
    }

    /// First 6 hex characters (OUI prefix) for vendor classification hints.
    public var ouiPrefix: String {
        String(macAddress.replacingOccurrences(of: ":", with: "").prefix(6).uppercased())
    }
}

/// Deep agentless local LAN prober combining the proven techniques from
/// `ARPListing`, `BonjourScanner`, and `SimplePingKit` — without installing
/// any new node agent or requiring root privileges.
public enum DeepLANProbe {
    /// Reads the live macOS kernel ARP / neighbor table via `sysctl(NET_RT_DUMP)`
    /// (adapted from `ARPListing/ARPModel.swift`).
    public static func readARPTable() -> [ARPEntry] {
        #if canImport(Darwin)
        var result: [ARPEntry] = []
        var seen: Set<String> = []

        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
        var bufSize: size_t = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &bufSize, nil, 0) >= 0, bufSize > 0 else {
            return []
        }
        let buf = UnsafeMutableRawPointer.allocate(byteCount: bufSize, alignment: 8)
        defer { buf.deallocate() }
        guard sysctl(&mib, UInt32(mib.count), buf, &bufSize, nil, 0) >= 0 else {
            return []
        }

        func advancePast(sockaddr sa: sockaddr, from p: UnsafeRawPointer) -> UnsafeRawPointer {
            var len = Int(sa.sa_len)
            if len & 3 != 0 { len += 4 - (len & 3) }
            return p.advanced(by: max(len, 4))
        }

        var ptr = buf
        let end = buf.advanced(by: bufSize)
        while ptr < end {
            let msg = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee
            guard msg.rtm_msglen > 0 else { break }

            if (msg.rtm_flags & RTF_LLINFO) != 0 {
                var dstIP: String?
                var gwMAC: String?
                var saPtr = UnsafeRawPointer(ptr).advanced(by: MemoryLayout<rt_msghdr>.size)

                for bit in 0..<RTAX_MAX where (msg.rtm_addrs & (1 << bit)) != 0 {
                    let sa = saPtr.assumingMemoryBound(to: sockaddr.self).pointee
                    if sa.sa_family == UInt8(AF_INET) && bit == RTAX_DST {
                        let sin = saPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                        var addr = sin.sin_addr.s_addr
                        #if _endian(little)
                        addr = addr.byteSwapped
                        #endif
                        let a = UInt8((addr >> 24) & 0xff)
                        let b = UInt8((addr >> 16) & 0xff)
                        let c = UInt8((addr >> 8) & 0xff)
                        let d = UInt8(addr & 0xff)
                        // Skip multicast / broadcast / loopback entries
                        if a != 127 && a < 224 && d != 255 {
                            dstIP = "\(a).\(b).\(c).\(d)"
                        }
                    }
                    if sa.sa_family == UInt8(AF_LINK) && bit == RTAX_GATEWAY {
                        let sdl = saPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
                        if Int(sdl.sdl_alen) == 6 {
                            let base = saPtr.advanced(by: MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data)! + Int(sdl.sdl_nlen) + Int(sdl.sdl_slen))
                            let bytes = base.assumingMemoryBound(to: UInt8.self)
                            gwMAC = String(format: "%02x:%02x:%02x:%02x:%02x:%02x", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5])
                        }
                    }
                    saPtr = advancePast(sockaddr: sa, from: saPtr)
                }

                if let ip = dstIP, let mac = gwMAC, mac != "ff:ff:ff:ff:ff:ff", !seen.contains(mac) {
                    seen.insert(mac)
                    result.append(ARPEntry(ipAddress: ip, macAddress: mac))
                }
            }
            ptr = ptr.advanced(by: Int(msg.rtm_msglen))
        }
        return result
        #else
        return []
        #endif
    }

    /// Lightweight built-in OUI prefix hints for common home-lab / smart-home vendors
    /// (zero external CSV required; falls back to `nil` for unknown prefixes).
    public static func vendorHint(forMAC mac: String) -> String? {
        let prefix = String(mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased())
        let known: [String: String] = [
            "DCA632": "Raspberry Pi",
            "B827EB": "Raspberry Pi",
            "E45F01": "Raspberry Pi",
            "28CDC1": "Raspberry Pi",
            "F09FC2": "Ubiquiti",
            "788A20": "Ubiquiti",
            "FC ECDA": "Ubiquiti",
            "640980": "Xiaomi",
            "7C49EB": "Xiaomi",
            "54EF44": "Aqara",
            "001132": "Synology",
            "00089B": "QNAP",
            "40B076": "ASUS",
            "A483E7": "Apple",
            "F01898": "Apple",
            "3C22FB": "Apple",
            "18B430": "Nest",
            "B82CA0": "Resideo"
        ]
        if let direct = known[prefix] { return direct }
        // Check locally-administered bit (common for randomized iOS/macOS MACs)
        if prefix.count >= 2, let firstByte = UInt8(prefix.prefix(2), radix: 16), (firstByte & 0x02) != 0 {
            return "Private MAC"
        }
        return nil
    }

    /// Infers a coarse `DeviceKind` from Bonjour service types.
    public static func kindFromServices(_ services: [String]) -> DeviceKind {
        let set = Set(services.map { $0.lowercased() })
        if set.contains("_sparkesp32._tcp") { return .server }
        if set.contains("_airplay._tcp") { return .appleTV }
        if set.contains("_raop._tcp") { return .homePod }
        if set.contains("_hap._tcp") || set.contains("_matter._tcp") { return .smartHome }
        if set.contains("_miio._udp") { return .bluetoothController }
        if set.contains("_smb._tcp") || set.contains("_afpovertcp._tcp") { return .nas }
        if set.contains("_ipp._tcp") || set.contains("_printer._tcp") { return .networkPrinterFallback }
        return .unknown
    }

    /// Fast bounded Bonjour/mDNS browse across key home-lab & smart-home service types.
    public static func browseBonjour(timeoutSeconds: Double = 1.6) async -> [MDNSServiceRecord] {
        #if canImport(Network)
        let types = [
            "_airplay._tcp",
            "_raop._tcp",
            "_hap._tcp",
            "_matter._tcp",
            "_smb._tcp",
            "_ipp._tcp",
            "_sparkesp32._tcp",
            "_http._tcp"
        ]
        final class Collector: @unchecked Sendable {
            let lock = NSLock()
            var records: [String: MDNSServiceRecord] = [:]
            func add(_ rec: MDNSServiceRecord) {
                lock.withLock {
                    records["\(rec.name)::\(rec.serviceType)"] = rec
                }
            }
            func all() -> [MDNSServiceRecord] {
                lock.withLock { Array(records.values) }
            }
        }
        let collector = Collector()
        var browsers: [NWBrowser] = []
        let queue = DispatchQueue(label: "stationhouse.mdns")

        for serviceType in types {
            let params = NWParameters()
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: params)
            browser.browseResultsChangedHandler = { results, _ in
                for result in results {
                    if case let .service(name, type, _, _) = result.endpoint {
                        collector.add(MDNSServiceRecord(stableID: "mdns-\(name.lowercased())", name: name, serviceType: type))
                    }
                }
            }
            browser.start(queue: queue)
            browsers.append(browser)
        }

        try? await Task.sleep(for: .milliseconds(Int(timeoutSeconds * 1000)))
        for browser in browsers { browser.cancel() }
        return collector.all()
        #else
        return []
        #endif
    }

    /// Non-privileged TCP RTT probe (milliseconds) for measuring real host latency
    /// without needing root/raw ICMP entitlements.
    public static func measureTCPLatencyMS(host: String, port: UInt16 = 443, timeoutSeconds: Double = 0.6) async -> Double? {
        #if canImport(Network)
        return await withCheckedContinuation { continuation in
            let start = DispatchTime.now()
            let endpoint = NWEndpoint.hostPort(host: .init(host), port: .init(rawValue: port) ?? 443)
            let conn = NWConnection(to: endpoint, using: .tcp)
            let queue = DispatchQueue(label: "stationhouse.tcpprobe")
            final class Once: @unchecked Sendable {
                let lock = NSLock()
                var done = false
                func finish(_ cont: CheckedContinuation<Double?, Never>, _ val: Double?) {
                    let fire = lock.withLock { () -> Bool in
                        if done { return false }
                        done = true
                        return true
                    }
                    if fire { cont.resume(returning: val) }
                }
            }
            let once = Once()
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000.0
                    conn.cancel()
                    once.finish(continuation, elapsed)
                case .failed, .cancelled:
                    once.finish(continuation, nil)
                default:
                    break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                conn.cancel()
                once.finish(continuation, nil)
            }
        }
        #else
        return nil
        #endif
    }
}

private extension DeviceKind {
    static let networkPrinterFallback: DeviceKind = .hub
}
