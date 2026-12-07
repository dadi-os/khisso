import Foundation
import NetworkExtension

/// The tunnel's addresses and routes as the node reports them, turned into what NetworkExtension applies.
public enum TunnelNetwork {
    /// The mesh range, always routed so every dadi address and MagicDNS (100.100.100.100) reaches the tunnel.
    public static let meshRange = "100.64.0.0/10"
    /// MagicDNS, which answers `*.dadi`.
    public static let magicDNS = "100.100.100.100"
    /// The domain MagicDNS answers; no other name goes to it.
    public static let domain = "dadi"
    /// The tunnel's MTU, the same the Go node opens its device with.
    public static let mtu = 1280

    /// The JSON the node sends to `on_routes` (`node.RouteSettings`).
    struct RouteSettings: Decodable {
        let localAddrs: [String]
        let routes: [String]

        enum CodingKeys: String, CodingKey {
            case localAddrs = "local_addrs"
            case routes
        }
    }

    /// The settings for the node's `routesJSON`: its own IPv4 addresses, the mesh range plus any peer route the node asks for,
    /// and `*.dadi` resolved by MagicDNS. Nil while the node has no IPv4 address (it is stopping or not logged in yet).
    public static func settings(routesJSON: String, remoteAddress: String) throws -> NEPacketTunnelNetworkSettings? {
        let decoded = try JSONDecoder().decode(RouteSettings.self, from: Data(routesJSON.utf8))
        let addresses = decoded.localAddrs.compactMap(IPv4Prefix.init).filter { $0.bits == 32 }
        guard !addresses.isEmpty else { return nil }
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: remoteAddress)
        let ipv4 = NEIPv4Settings(addresses: addresses.map(\.address), subnetMasks: addresses.map(\.mask))
        var seen = Set<String>()
        let routes = ([meshRange] + decoded.routes).compactMap(IPv4Prefix.init).filter { seen.insert("\($0.address)/\($0.bits)").inserted }
        ipv4.includedRoutes = routes.map { NEIPv4Route(destinationAddress: $0.address, subnetMask: $0.mask) }
        settings.ipv4Settings = ipv4
        let dns = NEDNSSettings(servers: [magicDNS])
        dns.matchDomains = [domain]
        settings.dnsSettings = dns
        settings.mtu = NSNumber(value: mtu)
        return settings
    }
}

/// An IPv4 CIDR as NetworkExtension wants it: address and dotted mask.
struct IPv4Prefix: Equatable {
    let address: String
    let bits: Int

    /// Parses `a.b.c.d/n`; anything else (IPv6, a bare address) is nil.
    init?(_ cidr: String) {
        let parts = cidr.split(separator: "/")
        guard parts.count == 2, let bits = Int(parts[1]), (0...32).contains(bits) else { return nil }
        let octets = parts[0].split(separator: ".")
        guard octets.count == 4, octets.allSatisfy({ UInt8($0) != nil }) else { return nil }
        self.address = String(parts[0])
        self.bits = bits
    }

    /// The dotted subnet mask.
    var mask: String {
        let value: UInt32 = bits == 0 ? 0 : UInt32.max << (32 - UInt32(bits))
        return [24, 16, 8, 0].map { String((value >> UInt32($0)) & 0xff) }.joined(separator: ".")
    }
}
