import Foundation
import Network

/// Finds the Infinix gateway on the local Wi-Fi/hotspot subnet so Saif
/// never types an IP. Probes every /24 address on UDP 5062 with a SIP
/// OPTIONS request; the gateway registrar answers SIP/2.0 (200/401/405),
/// other hosts stay silent. Requires iOS Local Network permission
/// (NSLocalNetworkUsageDescription + the system prompt on first scan).
enum GatewayDiscovery {

    /// iPhone Wi-Fi IPv4 address (en0), nil when not on Wi-Fi.
    static func wifiIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let interface = current.pointee
            if interface.ifa_addr.pointee.sa_family == UInt8(AF_INET),
               String(cString: interface.ifa_name) == "en0" {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                            &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                address = String(cString: hostname)
            }
            ptr = interface.ifa_next
        }
        return address
    }

    /// Scan the /24 around the iPhone's Wi-Fi IP. Calls completion on the
    /// main queue with the first host that answers like a SIP registrar.
    static func discover(port: Int = 5062, completion: @escaping (String?) -> Void) {
        guard let local = wifiIPAddress() else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let parts = local.split(separator: ".")
        guard parts.count == 4 else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let prefix = parts[0...2].joined(separator: ".")
        let queue = DispatchQueue(label: "saifphone.discovery", attributes: .concurrent)
        let group = DispatchGroup()
        let lock = NSLock()
        var found: String?
        var finished = false

        func finish(_ host: String?) {
            lock.lock()
            if finished { lock.unlock(); return }
            finished = true
            lock.unlock()
            DispatchQueue.main.async { completion(host) }
        }

        for last in 1...254 {
            let host = "\(prefix).\(last)"
            if host == local { continue }
            group.enter()
            queue.async {
                probe(host: host, port: port) { ok in
                    if ok {
                        lock.lock(); if found == nil { found = host }; lock.unlock()
                        finish(host)
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { finish(found) }
        // Hard timeout: whole scan gives up after 6 seconds.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { finish(found) }
    }

    private static func probe(host: String, port: Int, done: @escaping (Bool) -> Void) {
        let connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: UInt16(port))!,
            using: .udp)
        var completed = false
        let complete: (Bool) -> Void = { ok in
            if completed { return }
            completed = true
            connection.cancel()
            done(ok)
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let request = "OPTIONS sip:gateway@\(host):\(port) SIP/2.0\r\n" +
                    "Via: SIP/2.0/UDP 0.0.0.0:0;branch=z9hG4bK\(Int.random(in: 100000...999999))\r\n" +
                    "From: <sip:101@\(host)>;tag=\(Int.random(in: 100000...999999))\r\n" +
                    "To: <sip:gateway@\(host)>\r\n" +
                    "Call-ID: \(UUID().uuidString)@saifphone\r\n" +
                    "CSeq: 1 OPTIONS\r\nMax-Forwards: 5\r\nContent-Length: 0\r\n\r\n"
                connection.send(content: Data(request.utf8), completion: .contentProcessed { _ in })
                connection.receiveMessage { data, _, _, _ in
                    guard let data = data,
                          let text = String(data: data, encoding: .utf8) else {
                        complete(false); return
                    }
                    complete(text.hasPrefix("SIP/2.0"))
                }
            case .failed, .cancelled:
                complete(false)
            default:
                break
            }
        }
        connection.start(queue: .global(qos: .utility))
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) { complete(false) }
    }
}
