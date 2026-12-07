import Foundation
import NetworkExtension

/// The dadi VPN profile: how the app describes the tunnel to the system, and how it reads the tunnel's state.
public enum TunnelProfile {
    /// Fills `manager` with the dadi VPN: the extension, its configuration, and Connect On Demand when `enabled`. On demand
    /// connects for any domain and interface, so the system brings the tunnel back by itself; powering off saves it disabled,
    /// which keeps the tunnel off until the app turns it on.
    public static func apply(_ configuration: TunnelConfiguration, enabled: Bool, to manager: NETunnelProviderManager) throws {
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = TunnelConfiguration.providerBundleIdentifier
        proto.serverAddress = try configuration.controlHost
        proto.providerConfiguration = configuration.providerConfiguration
        manager.protocolConfiguration = proto
        manager.localizedDescription = TunnelConfiguration.displayName
        manager.onDemandRules = onDemandRules
        manager.isOnDemandEnabled = enabled
        manager.isEnabled = true
    }

    /// One rule: connect, whatever the domain or interface.
    public static var onDemandRules: [NEOnDemandRule] {
        [NEOnDemandRuleConnect()]
    }
}

/// Where the tunnel is, as the connection model needs it.
public enum TunnelPhase: Equatable, Sendable {
    /// No tunnel is running or configured.
    case off
    /// The tunnel is starting, or re-establishing after a network change.
    case starting
    /// The extension is up; whether dadi answers through it is for the connection to check.
    case running
    /// The tunnel is stopping.
    case stopping

    /// The phase of a VPN status.
    public init(_ status: NEVPNStatus) {
        switch status {
        case .invalid, .disconnected: self = .off
        case .connecting, .reasserting: self = .starting
        case .connected: self = .running
        case .disconnecting: self = .stopping
        @unknown default: self = .off
        }
    }
}
