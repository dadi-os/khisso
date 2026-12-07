import Foundation
import NetworkExtension
import Testing
@testable import DadiTunnelCore

@Suite struct TunnelConfigurationTests {
    let config = TunnelConfiguration(controlURL: "https://relay.example.com", hostname: "phone", authKey: "tskey-1")

    @Test func theHandoffRoundTrips() throws {
        let back = try TunnelConfiguration(providerConfiguration: config.providerConfiguration)
        #expect(back == config)
    }

    @Test func aRegisteredDeviceCarriesNoKey() throws {
        let registered = TunnelConfiguration(controlURL: config.controlURL, hostname: config.hostname, authKey: nil)
        #expect(registered.providerConfiguration[TunnelConfiguration.Key.authKey] == nil)
        #expect(try TunnelConfiguration(providerConfiguration: registered.providerConfiguration).authKey == nil)
        #expect(registered.nodeConfig(stateDirectory: URL(filePath: "/s"))["auth_key"] == "")
    }

    @Test func theKeyIsHandedOverOnlyUntilTheNodeHasRegistered() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(TunnelConfiguration.handoffKey("k", stateDirectory: dir) == "k")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: dir.appendingPathComponent("tailscaled.state").path, contents: Data("{}".utf8))
        #expect(TunnelConfiguration.handoffKey("k", stateDirectory: dir) == nil)
    }

    @Test func aMissingValueFailsByName() {
        #expect(throws: TunnelError.self) { try TunnelConfiguration(providerConfiguration: nil) }
        for key in [TunnelConfiguration.Key.controlURL, TunnelConfiguration.Key.hostname] {
            var dict = config.providerConfiguration
            dict[key] = nil
            #expect {
                try TunnelConfiguration(providerConfiguration: dict)
            } throws: { ($0 as? TunnelError)?.errorDescription?.contains(key) == true }
        }
        var noHost = config.providerConfiguration
        noHost[TunnelConfiguration.Key.controlURL] = "not a url"
        #expect(throws: TunnelError.self) { try TunnelConfiguration(providerConfiguration: noHost) }
    }

    @Test func theNodeConfigNamesItsStateDirectory() throws {
        let node = config.nodeConfig(stateDirectory: URL(filePath: "/group/tailscale"))
        #expect(node == ["control_url": "https://relay.example.com", "hostname": "phone", "auth_key": "tskey-1", "state_dir": "/group/tailscale"])
        #expect(try config.controlHost == "relay.example.com")
    }

    @Test func theFailureKeepsItsMessageAcrossTheProcessBoundary() {
        let error = TunnelError.node("boom") as NSError
        #expect(error.domain == "com.dadi.tunnel")
        #expect(error.localizedDescription == "dadi could not start: boom")
    }
}

@Suite struct TunnelProfileTests {
    let config = TunnelConfiguration(controlURL: "https://relay.example.com", hostname: "phone", authKey: nil)

    @Test func theProfileIsNamedDadiAndConnectsOnDemandForAnything() throws {
        let manager = NETunnelProviderManager()
        try TunnelProfile.apply(config, enabled: true, to: manager)
        let proto = try #require(manager.protocolConfiguration as? NETunnelProviderProtocol)
        #expect(manager.localizedDescription == "dadi")
        #expect(proto.providerBundleIdentifier == "com.dadi.khisso.tunnel")
        #expect(proto.serverAddress == "relay.example.com")
        #expect(manager.isEnabled && manager.isOnDemandEnabled)
        let rules = try #require(manager.onDemandRules)
        #expect(rules.count == 1 && rules[0] is NEOnDemandRuleConnect)
        #expect(rules[0].interfaceTypeMatch == .any && rules[0].dnsSearchDomainMatch == nil && rules[0].probeURL == nil)
    }

    @Test func poweringOffSavesOnDemandDisabledButKeepsTheRules() throws {
        let manager = NETunnelProviderManager()
        try TunnelProfile.apply(config, enabled: false, to: manager)
        #expect(!manager.isOnDemandEnabled && manager.isEnabled)
        #expect(manager.onDemandRules?.count == 1)
    }

    @Test func statusesMapToPhases() {
        #expect(TunnelPhase(.invalid) == .off && TunnelPhase(.disconnected) == .off)
        #expect(TunnelPhase(.connecting) == .starting && TunnelPhase(.reasserting) == .starting)
        #expect(TunnelPhase(.connected) == .running)
        #expect(TunnelPhase(.disconnecting) == .stopping)
    }
}

@Suite struct TunnelNetworkTests {
    let json = #"{"local_addrs":["100.64.0.7/32","fd7a::7/128"],"routes":["100.64.0.1/32","100.64.0.0/10","fd7a::/48"]}"#

    @Test func onlyTheMeshAndDadiNamesAreRouted() throws {
        let settings = try #require(try TunnelNetwork.settings(routesJSON: json, remoteAddress: "relay.example.com"))
        let ipv4 = try #require(settings.ipv4Settings)
        #expect(ipv4.addresses == ["100.64.0.7"] && ipv4.subnetMasks == ["255.255.255.255"])
        let routes = (ipv4.includedRoutes ?? []).map { "\($0.destinationAddress)/\($0.destinationSubnetMask)" }
        #expect(routes == ["100.64.0.0/255.192.0.0", "100.64.0.1/255.255.255.255"])
        #expect(ipv4.excludedRoutes == nil || ipv4.excludedRoutes?.isEmpty == true)
        #expect(settings.dnsSettings?.servers == ["100.100.100.100"] && settings.dnsSettings?.matchDomains == ["dadi"])
        #expect(settings.mtu == 1280 && settings.ipv6Settings == nil)
    }

    @Test func theMeshRangeIsRoutedEvenWhenTheNodeReportsNoRoutes() throws {
        let settings = try #require(try TunnelNetwork.settings(routesJSON: #"{"local_addrs":["100.64.0.7/32"],"routes":[]}"#, remoteAddress: "r"))
        #expect(settings.ipv4Settings?.includedRoutes?.count == 1)
    }

    @Test func noAddressMeansNoSettingsYet() throws {
        #expect(try TunnelNetwork.settings(routesJSON: #"{"local_addrs":[],"routes":[]}"#, remoteAddress: "r") == nil)
    }

    @Test func unreadableJSONThrows() {
        #expect(throws: (any Error).self) { try TunnelNetwork.settings(routesJSON: "nope", remoteAddress: "r") }
    }

    @Test func prefixesParseAndMask() {
        #expect(IPv4Prefix("100.64.0.0/10")?.mask == "255.192.0.0")
        #expect(IPv4Prefix("0.0.0.0/0")?.mask == "0.0.0.0")
        #expect(IPv4Prefix("1.2.3.4/32")?.mask == "255.255.255.255")
        #expect(IPv4Prefix("fd7a::/48") == nil && IPv4Prefix("1.2.3.4") == nil && IPv4Prefix("1.2.3.4/33") == nil && IPv4Prefix("1.2.3/8") == nil)
    }
}
