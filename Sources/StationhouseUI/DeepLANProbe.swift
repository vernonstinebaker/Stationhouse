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
    public var hostname: String?

    public init(ipAddress: String, macAddress: String, hostname: String? = nil) {
        self.ipAddress = ipAddress
        self.macAddress = macAddress
        self.hostname = hostname
    }

    /// First 6 hex characters (OUI prefix) for vendor classification hints.
    public var ouiPrefix: String {
        String(macAddress.replacingOccurrences(of: ":", with: "").prefix(6).uppercased())
    }
}

public struct MiIODeviceRecord: Sendable, Equatable, Hashable {
    public var ipAddress: String
    public var deviceIDHex: String
    public var uptimeSeconds: UInt32

    public init(ipAddress: String, deviceIDHex: String, uptimeSeconds: UInt32) {
        self.ipAddress = ipAddress
        self.deviceIDHex = deviceIDHex
        self.uptimeSeconds = uptimeSeconds
    }
}

public struct LocalHostAddresses: Sendable, Equatable {
    public var ipAddresses: Set<String>
    public var macAddresses: Set<String>

    public init(ipAddresses: Set<String> = [], macAddresses: Set<String> = []) {
        self.ipAddresses = ipAddresses
        self.macAddresses = macAddresses
    }
}

/// Deep agentless local LAN prober combining the proven techniques from
/// `ARPListing`, `BonjourScanner`, and `SimplePingKit` — without installing
/// any new node agent or requiring root privileges.
public enum DeepLANProbe {
    /// Reads this host's own active non-loopback IPv4 and link-layer MAC
    /// addresses via `getifaddrs` so dual-homed interfaces (for example Ethernet
    /// plus Wi-Fi with Private Wi-Fi Address enabled) merge into `This device`.
    public static func readLocalInterfaceAddresses() -> LocalHostAddresses {
        var ips: Set<String> = []
        var macs: Set<String> = []
        #if canImport(Darwin)
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            return LocalHostAddresses()
        }
        defer { freeifaddrs(ifaddr) }

        #if os(macOS)
        let sdlDataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) ?? 8
        #endif

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            let flags = current.pointee.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0,
                  (flags & UInt32(IFF_LOOPBACK)) == 0,
                  let addrPtr = current.pointee.ifa_addr else {
                continue
            }
            let family = addrPtr.pointee.sa_family
            if family == UInt8(AF_INET) {
                var addr = addrPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                if inet_ntop(AF_INET, &addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                    let ip = String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    if !ip.isEmpty, !ip.hasPrefix("127."), !ip.hasPrefix("169.254."), ip != "0.0.0.0" {
                        ips.insert(ip)
                    }
                }
            }
            #if os(macOS)
            if family == UInt8(AF_LINK) {
                let rawPtr = UnsafeRawPointer(addrPtr)
                let sdl = rawPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
                if Int(sdl.sdl_alen) == 6 {
                    let offset = sdlDataOffset + Int(sdl.sdl_nlen) + Int(sdl.sdl_slen)
                    let bytes = rawPtr.advanced(by: offset).assumingMemoryBound(to: UInt8.self)
                    let formatted = String(format: "%02x:%02x:%02x:%02x:%02x:%02x", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5])
                    if let canonical = DeviceDeduplicator.canonicalMAC(formatted) {
                        macs.insert(canonical)
                    }
                }
            }
            #endif
        }
        #endif
        return LocalHostAddresses(ipAddresses: ips, macAddresses: macs)
    }

    /// Reads the live macOS kernel ARP / neighbor table via `sysctl(NET_RT_DUMP)`
    /// (adapted from `ARPListing/ARPModel.swift`), with strict bounds checks.
    public static func readARPTable() -> [ARPEntry] {
        #if os(macOS)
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

        let headerSize = MemoryLayout<rt_msghdr>.size
        let saMinSize = MemoryLayout<sockaddr>.size
        let sdlDataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) ?? 8

        var ptr = buf
        let end = buf.advanced(by: bufSize)
        while ptr.advanced(by: headerSize) <= end {
            let msg = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee
            let msgLen = Int(msg.rtm_msglen)
            guard msgLen >= headerSize else { break }
            let msgEnd = min(end, ptr.advanced(by: msgLen))

            if (msg.rtm_flags & RTF_LLINFO) != 0 {
                var dstIP: String?
                var gwMAC: String?
                var saPtr = UnsafeRawPointer(ptr).advanced(by: headerSize)

                for bit in 0..<RTAX_MAX where (msg.rtm_addrs & (1 << bit)) != 0 {
                    guard saPtr.advanced(by: saMinSize) <= msgEnd else { break }
                    let sa = saPtr.assumingMemoryBound(to: sockaddr.self).pointee
                    if sa.sa_family == UInt8(AF_INET) && bit == RTAX_DST &&
                        saPtr.advanced(by: MemoryLayout<sockaddr_in>.size) <= msgEnd {
                        let sin = saPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                        var addr = sin.sin_addr.s_addr
                        #if _endian(little)
                        addr = addr.byteSwapped
                        #endif
                        let a = UInt8((addr >> 24) & 0xff)
                        let b = UInt8((addr >> 16) & 0xff)
                        let c = UInt8((addr >> 8) & 0xff)
                        let d = UInt8(addr & 0xff)
                        if a != 127 && a < 224 && d != 255 {
                            dstIP = "\(a).\(b).\(c).\(d)"
                        }
                    }
                    if sa.sa_family == UInt8(AF_LINK) && bit == RTAX_GATEWAY &&
                        saPtr.advanced(by: MemoryLayout<sockaddr_dl>.size) <= msgEnd {
                        let sdl = saPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
                        let offset = sdlDataOffset + Int(sdl.sdl_nlen) + Int(sdl.sdl_slen)
                        if Int(sdl.sdl_alen) == 6 && saPtr.advanced(by: offset + 6) <= msgEnd {
                            let bytes = saPtr.advanced(by: offset).assumingMemoryBound(to: UInt8.self)
                            gwMAC = String(format: "%02x:%02x:%02x:%02x:%02x:%02x", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5])
                        }
                    }
                    let nextPtr = advancePast(sockaddr: sa, from: saPtr)
                    guard nextPtr > saPtr, nextPtr <= msgEnd else { break }
                    saPtr = nextPtr
                }

                if let ip = dstIP, let mac = gwMAC, mac != "ff:ff:ff:ff:ff:ff", !seen.contains(mac) {
                    seen.insert(mac)
                    result.append(ARPEntry(ipAddress: ip, macAddress: mac))
                }
            }
            ptr = ptr.advanced(by: msgLen)
        }
        return result
        #else
        return []
        #endif
    }

    /// Best-effort reverse DNS lookup (`NI_NAMEREQD`) for correlating ARP hosts
    /// with Bonjour and Tailscale names during cross-protocol deduplication.
    public static func reverseDNS(ip: String) -> String? {
        #if canImport(Darwin)
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        guard inet_pton(AF_INET, ip, &sin.sin_addr) == 1 else { return nil }

        var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let res = withUnsafePointer(to: &sin) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                getnameinfo(
                    sa,
                    socklen_t(MemoryLayout<sockaddr_in>.size),
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NAMEREQD
                )
            }
        }
        guard res == 0 else { return nil }
        let bytes = hostBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let name = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
        #else
        return nil
        #endif
    }

    /// Looks up the hardware vendor for a MAC address using the full bundled
    /// IEEE `oui.csv` database first, falling back to a compact built-in table
    /// and marking locally administered addresses as `"Private MAC"`.
    public static func vendorHint(forMAC mac: String) -> String? {
        if let fromDB = OUIDatabase.shared.vendor(forMAC: mac) {
            return fromDB
        }
        let prefix = String(mac.replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .prefix(6)
            .uppercased())
        let known: [String: String] = [
            // Single-board computers
            "DCA632": "Raspberry Pi",
            "B827EB": "Raspberry Pi",
            "E45F01": "Raspberry Pi",
            "28CDC1": "Raspberry Pi",
            "D83ADD": "Raspberry Pi",
            // Networking
            "F09FC2": "Ubiquiti",
            "788A20": "Ubiquiti",
            "FCECDA": "Ubiquiti",
            "245A4C": "Ubiquiti",
            "68D79A": "Ubiquiti",
            "40B076": "ASUS",
            "049226": "ASUS",
            "50C7BF": "TP-Link",
            "AC84C6": "TP-Link",
            "B09575": "TP-Link",
            "A040A0": "Netgear",
            "28C68E": "Netgear",
            // Smart home & IoT
            "640980": "Xiaomi",
            "7C49EB": "Xiaomi",
            "50EC50": "Xiaomi",
            "54EF44": "Aqara",
            "240AC4": "Espressif",
            "30AEA4": "Espressif",
            "18B430": "Nest",
            "B82CA0": "Resideo",
            "001788": "Philips Hue",
            "44070B": "Google",
            "F4F5D8": "Google",
            "74C246": "Amazon",
            "F0272D": "Amazon",
            // Storage / NAS
            "001132": "Synology",
            "00089B": "QNAP",
            "245EBE": "QNAP",
            // Media & consumer
            "000E58": "Sonos",
            "5CAAFD": "Sonos",
            "949F3E": "Sonos",
            "34AF2C": "Samsung",
            "8CC84B": "Samsung",
            "A823FE": "LG",
            // Apple
            "A483E7": "Apple",
            "F01898": "Apple",
            "3C22FB": "Apple",
            "149877": "Apple",
            "D0817A": "Apple",
            "F45C89": "Apple"
        ]
        if let direct = known[prefix] { return direct }
        if prefix.count >= 2, let firstByte = UInt8(prefix.prefix(2), radix: 16), (firstByte & 0x02) != 0 {
            return "Private Wi-Fi"
        }
        return nil
    }

    /// Returns true if the MAC address has the IEEE locally administered bit set
    /// (used by randomized Wi-Fi client MACs and virtual container/VM bridges).
    public static func isLocallyAdministeredMAC(_ mac: String) -> Bool {
        let hex = mac.replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .uppercased()
        guard hex.count >= 2, let firstByte = UInt8(hex.prefix(2), radix: 16) else { return false }
        return (firstByte & 0x02) != 0
    }

    /// Returns true for common local VM/container bridge subnets (OrbStack, Docker,
    /// macOS Virtualization.framework / vmnet).
    public static func isVirtualBridgeIP(_ ip: String) -> Bool {
        ip.hasPrefix("192.168.64.") || ip.hasPrefix("192.168.139.") || ip.hasPrefix("192.168.97.")
    }

    /// Infers a coarse `DeviceKind` from Bonjour service types and the cleaned
    /// instance name. Avoids misclassifying macOS AirPlay receivers as Apple TVs
    /// or generic RAOP audio endpoints as HomePods.
    public static func kindFromServices(_ services: [String], instanceName: String = "") -> DeviceKind {
        let lower = instanceName.lowercased()
        if lower.contains("homepod") {
            return lower.contains("sensor") ? .sensor : .homePod
        }
        if lower.contains("apple tv") || lower.contains("appletv") {
            return .appleTV
        }
        if lower.contains("macbook") || lower.contains("imac") || lower.contains("mac mini") || lower.contains("mac studio") || lower.contains("mini") {
            return .computer
        }

        let set = Set(services.map { $0.lowercased() })
        if set.contains("_sparkesp32._tcp") { return .server }
        if set.contains("_smb._tcp") || set.contains("_afpovertcp._tcp") { return .nas }
        if set.contains("_hap._tcp") || set.contains("_matter._tcp") { return .smartHome }
        if set.contains("_miio._udp") { return .bluetoothController }
        if set.contains("_ipp._tcp") || set.contains("_printer._tcp") { return .hub }
        if set.contains("_airplay._tcp") || set.contains("_raop._tcp") { return .mediaPlayer }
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
            "_miio._udp",
            "_googlecast._tcp",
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

    /// Strictly read-only MiIO hello broadcast discovery (`255.255.255.255:54321`).
    /// Sends only the standard 32-byte hello packet (`0x21 0x31 0x00 0x20` + 28× `0xFF`).
    /// Never requests tokens, never sends commands, and ignores errors/echoes gracefully.
    public static func discoverMiIODevices(timeoutSeconds: Double = 0.8) async -> [MiIODeviceRecord] {
        #if canImport(Darwin)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
                guard fd >= 0 else {
                    continuation.resume(returning: [])
                    return
                }
                defer { close(fd) }

                var broadcast: Int32 = 1
                guard setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
                    continuation.resume(returning: [])
                    return
                }

                let clampedTimeout = max(0.1, min(timeoutSeconds, 2.0))
                let sec = Int(clampedTimeout)
                let usec = Int32((clampedTimeout - Double(sec)) * 1_000_000)
                var tv = timeval(tv_sec: sec, tv_usec: usec)
                setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

                var hello = [UInt8](repeating: 0xFF, count: 32)
                hello[0] = 0x21
                hello[1] = 0x31
                hello[2] = 0x00
                hello[3] = 0x20

                var dest = sockaddr_in()
                dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                dest.sin_family = sa_family_t(AF_INET)
                dest.sin_port = UInt16(54321).bigEndian
                dest.sin_addr = in_addr(s_addr: INADDR_BROADCAST.bigEndian)

                let sent = withUnsafePointer(to: &dest) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        hello.withUnsafeBytes { raw in
                            sendto(fd, raw.baseAddress, raw.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                guard sent == 32 else {
                    continuation.resume(returning: [])
                    return
                }

                let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(clampedTimeout * 1_000_000_000)
                var found: [String: MiIODeviceRecord] = [:]
                var buf = [UInt8](repeating: 0, count: 64)

                while DispatchTime.now().uptimeNanoseconds < deadline && found.count < 32 {
                    var src = sockaddr_in()
                    var srcLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let n = withUnsafeMutablePointer(to: &src) { ptr in
                        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                            recvfrom(fd, &buf, buf.count, 0, sa, &srcLen)
                        }
                    }
                    guard n >= 32 else { break }
                    // Ignore self-echoed hello packets (all 0xFF in bytes 4..<32)
                    guard buf[0] == 0x21, buf[1] == 0x31 else { continue }
                    let isEcho = (4..<32).allSatisfy { buf[$0] == 0xFF }
                    guard !isEcho else { continue }

                    var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    var addr = src.sin_addr
                    guard inet_ntop(AF_INET, &addr, &ipBuf, socklen_t(ipBuf.count)) != nil else { continue }
                    let ipBytes = ipBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    let ip = String(decoding: ipBytes, as: UTF8.self)
                    guard !ip.isEmpty else { continue }

                    let deviceID = String(format: "%02x%02x%02x%02x", buf[8], buf[9], buf[10], buf[11])
                    let uptime = (UInt32(buf[12]) << 24) | (UInt32(buf[13]) << 16) | (UInt32(buf[14]) << 8) | UInt32(buf[15])
                    found[deviceID] = MiIODeviceRecord(ipAddress: ip, deviceIDHex: deviceID, uptimeSeconds: uptime)
                }

                continuation.resume(returning: Array(found.values).sorted { $0.ipAddress < $1.ipAddress })
            }
        }
        #else
        return []
        #endif
    }

    /// Lazy, read-only TCP port scan over `ports` using bounded concurrent
    /// connection probes. For open HTTP ports, attempts a fast `GET /` banner
    /// read (extracting `<title>` or `Server:` header).
    public static func scanPorts(
        host: String,
        ports: [UInt16] = PortCatalog.defaultPorts,
        timeoutSeconds: Double = 0.35
    ) async -> [ScannedPort] {
        guard !host.isEmpty else { return [] }
        let openPorts: [UInt16] = await withTaskGroup(of: UInt16?.self) { group in
            for port in ports {
                group.addTask {
                    if await measureTCPLatencyMS(host: host, port: port, timeoutSeconds: timeoutSeconds) != nil {
                        return port
                    }
                    return nil
                }
            }
            var found: [UInt16] = []
            for await maybePort in group {
                if let p = maybePort { found.append(p) }
            }
            return found.sorted()
        }

        var results: [ScannedPort] = []
        results.reserveCapacity(openPorts.count)
        for port in openPorts {
            var banner: String? = nil
            if PortCatalog.httpPorts.contains(port) {
                banner = await fetchHTTPBanner(host: host, port: port, timeoutSeconds: 0.6)
            }
            results.append(ScannedPort(
                port: port,
                serviceName: PortCatalog.serviceName(for: port),
                banner: banner
            ))
        }
        return results
    }

    /// Best-effort read-only HTTP banner check (`GET /`) extracting `<title>` or
    /// the `Server:` header without following writes or sending payloads.
    public static func fetchHTTPBanner(host: String, port: UInt16, timeoutSeconds: Double = 0.6) async -> String? {
        guard let url = URL(string: "http://\(host):\(port)/") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        req.httpMethod = "GET"
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeoutSeconds
        config.timeoutIntervalForResource = timeoutSeconds
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        guard let (bytes, response) = try? await session.bytes(for: req) else { return nil }
        var prefixData = Data()
        prefixData.reserveCapacity(4096)
        do {
            for try await byte in bytes {
                prefixData.append(byte)
                if prefixData.count >= 4096 { break }
            }
        } catch {
            if prefixData.isEmpty { return nil }
        }
        let body = String(decoding: prefixData, as: UTF8.self)
        if let title = extractHTMLTitle(from: body) {
            return title
        }
        if let http = response as? HTTPURLResponse,
           let server = http.value(forHTTPHeaderField: "Server")?.trimmingCharacters(in: .whitespacesAndNewlines),
           !server.isEmpty {
            return server
        }
        return nil
    }

    static func extractHTMLTitle(from html: String) -> String? {
        guard let startRange = html.range(of: "<title>", options: .caseInsensitive),
              let endRange = html.range(of: "</title>", options: .caseInsensitive, range: startRange.upperBound..<html.endIndex) else {
            return nil
        }
        let raw = html[startRange.upperBound..<endRange.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw.lowercased() != "opening..." else { return nil }
        return String(raw.prefix(64))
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
